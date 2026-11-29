// 날짜·알림 id·목록·알림 계획 시험 (app/src/core.test.ts와 같은 사례)
import 'package:flutter_test/flutter_test.dart';
import 'package:scholarship_alarm/core.dart';
import 'package:scholarship_alarm/models.dart';

import 'fixtures.dart';

// 2026-11-28 18:05 KST
final now = DateTime.utc(2026, 11, 28, 9, 5);

Post p(String id, {String? end = '2026-12-28', bool deleted = false, String? name, Requirements req = const Requirements()}) =>
    post(req, (x) => Post(
          id: id,
          name: name ?? x.name,
          organizer: x.organizer,
          applyEnd: end,
          deleted: deleted,
          sourceUrl: x.sourceUrl,
          requirements: req,
        ));

void main() {
  group('날짜 (한국 시간)', () {
    test('한국 날짜와 D-day', () {
      expect(kstToday(DateTime.utc(2026, 11, 28, 15, 30)), '2026-11-29'); // 한국은 이미 다음 날 00:30
      expect(daysUntil('2026-12-05', now), 7);
      expect(daysUntil('2026-11-28', now), 0);
      expect(daysUntil('2026-11-27', now), -1);
      expect(daysUntil(null, now), isNull);
    });

    test('리마인더는 D-n 오전 9시 한국 시간', () {
      expect(reminderAt('2026-12-28', 7), DateTime.utc(2026, 12, 21)); // = 12/21 09:00 KST
    });
  });

  test('알림 id: 같은 장학금·같은 D-n이면 같은 양의 정수, 다르면 다름', () {
    final a = notificationId('a1b2c3d4e5', 'D-7');
    expect(a, notificationId('a1b2c3d4e5', 'D-7'));
    expect(a > 0 && a <= 0x7fffffff, isTrue);
    expect({for (final t in ['D-7', 'D-3', 'D-1', 'new']) notificationId('a1b2c3d4e5', t)}.length, 4);
  });

  test('목록: 미달·마감 지남·삭제는 숨기고, 신청 완료는 아래, 나머지는 마감 임박 순', () {
    final posts = [
      p('late', end: '2027-01-10'),
      p('soon', end: '2026-12-01'),
      p('past', end: '2026-11-27'),
      p('fail', req: const Requirements(grades: [1])),
      p('gone', deleted: true),
      p('done', end: '2026-11-30'),
      p('nodate', end: null),
    ];
    final ids = visibleEntries(posts, me, {'done'}, now).map((e) => e.post.id).toList();
    expect(ids, ['soon', 'late', 'nodate', 'done']);
    expect(hiddenFailCount(posts, me, now), 1);
  });

  test('마감 리마인더: D-7·D-3·D-1, 지난 시각·신청 완료·미달은 뺀다', () {
    final posts = [
      p('x'),
      p('near', end: '2026-12-01'), // D-7(11/24)은 지남, D-3 11/28 09:00도 지남
      p('done'),
      p('fail', req: const Requirements(grades: [1])),
    ];
    final plan = planReminders(posts, me, {'done'}, now);
    expect(plan.map((n) => [n.postId, n.title.substring(0, 6)]).toList(), [
      ['near', '마감 D-1'],
      ['x', '마감 D-7'],
      ['x', '마감 D-3'],
      ['x', '마감 D-1'],
    ]);
    expect(plan.firstWhere((n) => n.postId == 'x' && n.title.startsWith('마감 D-1')).id, notificationId('x', 'D-1'));
  });

  group('새 장학금 알림', () {
    test('첫 동기화는 알리지 않고 전부 본 것으로 기록', () {
      final r = newPostNotices([p('a'), p('b')], me, null, now);
      expect(r.notices, isEmpty);
      expect(r.seen..sort(), ['a', 'b']);
    });

    test('처음 보는 충족/확인 필요만 알리고, 이미 알린 id는 다시 안 알림', () {
      final posts = [
        p('old'),
        p('new1', name: '희망장학금', end: '2026-12-05'),
        p('new2', end: null, req: const Requirements(freeText: '기타')),
        p('fail', req: const Requirements(grades: [1])),
      ];
      final r = newPostNotices(posts, me, ['old'], now);
      expect(r.notices.map((n) => [n.title, n.body]).toList(), [
        ['새 장학금: 희망장학금', '충족 · 마감 D-7'],
        ['새 장학금: 교내장학금', '확인 필요 · 마감일 확인 필요'],
      ]);
      expect(r.seen, contains('fail')); // 미달도 본 것으로 기록
      expect(newPostNotices(posts, me, r.seen, now).notices, isEmpty);
    });
  });

  test('posts.json 형식 검사', () {
    expect(PostsFile.tryParse({'version': 2, 'posts': []}), isNull);
    final f = PostsFile.tryParse({
      'version': 1,
      'generated_at': '2026-11-28T18:05:00+09:00',
      'posts': [
        {'id': 'x', 'name': '장학', 'apply_end': '', 'requirements': {'grades': [1, 2], 'min_gpa': 3, 'residence': ' '}}
      ],
    })!;
    expect(f.posts.single.applyEnd, isNull); // 빈 문자열은 없음으로
    expect(f.posts.single.requirements.minGpa, 3.0);
    expect(f.posts.single.requirements.residence, isNull);
  });
}
