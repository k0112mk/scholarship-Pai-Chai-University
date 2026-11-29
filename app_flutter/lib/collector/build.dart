// 추출 결과를 모아 앱이 쓰는 posts.json 모양으로 만든다 (crawler/scholarship_crawler/build.py를 옮긴 것).
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'extract.dart' show parseDay;

const _expireAfterEndDays = 30; // 마감이 이만큼 지나면 뺀다
const _noEndKeepDays = 60; // 마감일을 모르는 항목은 게시일 기준 이만큼만 남긴다

/// 같은 장학금이면 내용이 바뀌어도 같은 id. 알림 예약·신청 기록이 여기에 걸리므로
/// 바뀔 수 있는 값(마감일·금액)은 넣지 않고 원문 주소와 이름만 쓴다.
String makeId(String sourceUrl, String name) => sha1.convert(utf8.encode('$sourceUrl|$name')).toString().substring(0, 10);

String _norm(String? t) => (t ?? '').replaceAll(RegExp(r'\s+'), '').toLowerCase();

/// 추출 결과(공지별)를 장학금 단위 post 목록으로 펼친다. 신청 공고가 아니면 넣지 않는다.
List<Map<String, dynamic>> flatten(Iterable<Map<String, dynamic>> extracted) {
  final posts = <Map<String, dynamic>>[];
  for (final ext in extracted) {
    if (ext['is_application_notice'] != true) continue;
    for (final s in (ext['scholarships'] as List? ?? const []).whereType<Map>()) {
      final name = '${s['name'] ?? ''}'.trim();
      if (name.isEmpty) continue;
      final sourceUrl = '${ext['source_url'] ?? ''}';
      final req = (s['requirements'] as Map?) ?? const {};
      posts.add({
        'id': makeId(sourceUrl, name),
        'status': s['status'] ?? '확인 필요', // 비어 있으면 안전한 쪽으로
        'issues': [...(s['issues'] as List? ?? const [])],
        'name': name,
        'organizer': '${s['organizer'] ?? ''}'.trim(),
        'apply_start': s['apply_start'],
        'apply_end': s['apply_end'],
        'apply_url': s['apply_url'],
        'source_url': sourceUrl,
        'source': ext['source'] ?? 'pcu',
        'post_title': ext['title'],
        'posted_at': ext['posted_at'],
        'amount': s['amount'],
        'documents': [...(s['documents'] as List? ?? const [])],
        'requirements': {
          for (final k in ['grades', 'min_gpa', 'gpa_scale', 'max_income_level', 'departments', 'enrollment', 'residence', 'free_text'])
            k: req[k],
        },
      });
    }
  }
  return posts;
}

/// 이름·주최·마감일이 같은 항목은 하나로 합친다 (본부·학과 중복 게시 대비).
/// 남길 쪽은 "먼저 게시된 글 → 원문 주소" 순으로 고정해 id가 흔들리지 않게 한다. 서류 목록은 합친다.
List<Map<String, dynamic>> dedupe(List<Map<String, dynamic>> posts) {
  final ordered = [...posts]..sort((a, b) {
      final x = '${a['posted_at'] ?? '9999'}'.compareTo('${b['posted_at'] ?? '9999'}');
      if (x != 0) return x;
      final y = '${a['source_url']}'.compareTo('${b['source_url']}');
      return y != 0 ? y : '${a['name']}'.compareTo('${b['name']}');
    });
  final kept = <String, Map<String, dynamic>>{};
  for (final p in ordered) {
    final key = '${_norm(p['name'])}|${_norm(p['organizer'])}|${p['apply_end'] ?? ''}';
    final first = kept[key];
    if (first == null) {
      kept[key] = p;
      continue;
    }
    final docs = first['documents'] as List;
    for (final d in p['documents'] as List) {
      if (!docs.contains(d)) docs.add(d);
    }
    first['apply_url'] ??= p['apply_url'];
  }
  return kept.values.toList();
}

/// 마감이 30일 넘게 지났거나, 마감일 없이 게시 후 60일이 지난 항목은 뺀다.
bool isExpired(Map<String, dynamic> p, DateTime todayUtc) {
  final end = parseDay(p['apply_end'] as String?);
  if (end != null) return end.isBefore(todayUtc.subtract(const Duration(days: _expireAfterEndDays)));
  final posted = parseDay(p['posted_at'] as String?);
  return posted != null && posted.isBefore(todayUtc.subtract(const Duration(days: _noEndKeepDays)));
}

/// posts.json 내용 (앱의 PostsFile.tryParse가 그대로 읽는 모양)
Map<String, dynamic> buildPostsJson(Iterable<Map<String, dynamic>> extracted, DateTime now) {
  final kst = now.toUtc().add(const Duration(hours: 9));
  final today = DateTime.utc(kst.year, kst.month, kst.day);
  final stamp = '${kst.toIso8601String().substring(0, 19)}+09:00';
  final posts = dedupe(flatten(extracted)).where((p) => !isExpired(p, today)).toList()
    ..sort((a, b) {
      final x = '${a['apply_end'] ?? '9999-12-31'}'.compareTo('${b['apply_end'] ?? '9999-12-31'}');
      return x != 0 ? x : '${a['name']}'.compareTo('${b['name']}');
    });
  for (final p in posts) {
    p['updated_at'] = stamp;
    p['deleted'] = false; // 폰 안에서는 사라진 항목의 알림을 예약 맞추기(reconcile)가 바로 지운다
  }
  return {'version': 1, 'generated_at': stamp, 'posts': posts};
}
