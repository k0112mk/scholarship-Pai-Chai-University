// 앱과 백그라운드 작업이 함께 쓰는 순수 함수들 (플러그인·화면에 의존하지 않음).
// 날짜는 모두 한국 시간(Asia/Seoul, UTC+9, 서머타임 없음) 기준으로 계산한다.

import 'match.dart';
import 'models.dart';

const kReminderDays = [7, 3, 1];
const _kst = Duration(hours: 9);

/// 한국 날짜 "YYYY-MM-DD"
String kstToday(DateTime now) => now.toUtc().add(_kst).toIso8601String().substring(0, 10);

DateTime? _dayUtc(String? day) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(day ?? '');
  if (m == null) return null;
  return DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

/// 마감까지 남은 날 (오늘 마감 = 0, 지남 = 음수, 마감일 없음 = null)
int? daysUntil(String? day, DateTime now) {
  final end = _dayUtc(day);
  if (end == null) return null;
  return end.difference(_dayUtc(kstToday(now))!).inDays;
}

/// 마감 n일 전 오전 9시(한국) = 그날 00:00 UTC
DateTime? reminderAt(String day, int n) => _dayUtc(day)?.subtract(Duration(days: n));

String ddayLabel(int? days) {
  if (days == null) return '마감 미정';
  if (days == 0) return 'D-DAY';
  return days > 0 ? 'D-$days' : '마감';
}

/// 32비트 곱셈 (웹에서도 정밀도가 깨지지 않게 16비트씩 나눠 곱한다)
int _imul32(int a, int b) {
  final lo = (a & 0xffff) * b;
  final hi = (((a >> 16) & 0xffff) * b) & 0xffff;
  return (lo + (hi << 16)) & 0xffffffff;
}

/// 알림 id: "장학금 id + 종류"를 32비트 정수로 바꾼 값 (FNV-1a).
/// 같은 장학금·같은 D-n이면 항상 같은 숫자가 나오므로 정확히 찾아 취소·덮어쓰기할 수 있다.
/// 안드로이드 알림 id는 int라 양수 31비트로 줄인다.
int notificationId(String postId, String tag) {
  var h = 0x811c9dc5;
  for (final c in '$postId:$tag'.codeUnits) {
    h = _imul32(h ^ c, 0x01000193);
  }
  final v = h >> 1;
  return v == 0 ? 1 : v;
}

class Entry {
  final Post post;
  final MatchResult match;
  final int? days;
  final bool applied;
  const Entry(this.post, this.match, this.days, this.applied);
}

/// 목록에 보일 항목: 삭제·미달·마감 지난 항목은 숨긴다.
/// 정렬: 신청 완료는 아래로, 나머지는 마감 임박 순(마감일 모름은 그 뒤).
List<Entry> visibleEntries(List<Post> posts, Profile profile, Set<String> applied, DateTime now) {
  final out = <Entry>[];
  for (final post in posts) {
    if (post.deleted) continue;
    final days = daysUntil(post.applyEnd, now);
    if (days != null && days < 0) continue;
    final match = evaluate(post, profile);
    if (match.verdict == Verdict.fail) continue;
    out.add(Entry(post, match, days, applied.contains(post.id)));
  }
  out.sort((a, b) {
    final x = (a.applied ? 1 : 0) - (b.applied ? 1 : 0);
    if (x != 0) return x;
    final y = (a.days ?? 99999) - (b.days ?? 99999);
    if (y != 0) return y;
    return a.post.name.compareTo(b.post.name);
  });
  return out;
}

/// 목록에서 숨긴 미달 항목 수 (목록 아래 안내 문구용)
int hiddenFailCount(List<Post> posts, Profile profile, DateTime now) {
  var n = 0;
  for (final p in posts) {
    if (p.deleted) continue;
    final d = daysUntil(p.applyEnd, now);
    if ((d == null || d >= 0) && evaluate(p, profile).verdict == Verdict.fail) n++;
  }
  return n;
}

class Notice {
  final int id;
  final String postId;
  final String title;
  final String body;

  /// 예약 시각(UTC). null이면 바로 표시.
  final DateTime? at;

  /// 이 알림을 예약할 때 기준이 된 마감일
  final String? applyEnd;
  const Notice({required this.id, required this.postId, required this.title, required this.body, this.at, this.applyEnd});
}

/// 마감 리마인더(D-7·D-3·D-1 오전 9시) 계획. 신청 완료·미달·지난 시각은 뺀다.
List<Notice> planReminders(List<Post> posts, Profile profile, Set<String> applied, DateTime now) {
  final out = <Notice>[];
  for (final e in visibleEntries(posts, profile, applied, now)) {
    final end = e.post.applyEnd;
    if (e.applied || end == null) continue;
    for (final n in kReminderDays) {
      final at = reminderAt(end, n);
      if (at == null || !at.isAfter(now)) continue; // 지난 시각은 건너뜀
      out.add(Notice(
        id: notificationId(e.post.id, 'D-$n'),
        postId: e.post.id,
        title: '마감 D-$n: ${e.post.name}',
        body: e.match.verdict == Verdict.check
            ? '자격 확인이 필요해요 · 아직 신청 완료로 표시되지 않았어요.'
            : '아직 신청 완료로 표시되지 않았어요.',
        at: at,
        applyEnd: end,
      ));
    }
  }
  return out;
}

/// 동기화 때 "새로 보이는" 장학금 알림.
/// seen = 지금까지 본 장학금 id 목록. null이면 첫 동기화이므로 알리지 않고 전부 본 것으로 기록한다
/// (설치 직후 기존 공고 수십 건이 한꺼번에 울리지 않게). 미달 항목도 본 것으로 기록해,
/// 나중에 프로필을 고쳐 보이게 되더라도 앱 안에서 이미 확인하므로 다시 울리지 않는다.
({List<Notice> notices, List<String> seen}) newPostNotices(
    List<Post> posts, Profile profile, List<String>? seen, DateTime now) {
  final live = posts.where((p) => !p.deleted).toList();
  if (seen == null) return (notices: <Notice>[], seen: [for (final p in live) p.id]);
  final known = {...seen};
  final visible = {for (final e in visibleEntries(live, profile, {}, now)) e.post.id: e};
  final notices = <Notice>[];
  for (final p in live) {
    if (!known.add(p.id)) continue;
    final e = visible[p.id];
    if (e == null) continue;
    final due = e.days == null ? '마감일 확인 필요' : '마감 ${ddayLabel(e.days)}';
    notices.add(Notice(
      id: notificationId(p.id, 'new'),
      postId: p.id,
      title: '새 장학금: ${p.name}',
      body: '${e.match.verdict.label} · $due',
    ));
  }
  return (notices: notices, seen: known.toList());
}
