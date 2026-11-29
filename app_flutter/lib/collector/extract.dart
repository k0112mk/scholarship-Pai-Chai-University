// 공지 하나를 Gemini로 읽어 장학금 칸을 채우고 검증한다 (crawler/scholarship_crawler/extract.py를 옮긴 것).
// Gemini에는 학교 공지 내용만 보낸다. 학생 프로필은 절대 넣지 않는다.
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'docs.dart';
import 'schema.dart';

const kMinConfidence = 0.7; // 이보다 확신도가 낮으면 "확인 필요"
const kMaxBodyImages = 6; // 본문 이미지를 보낼 때 최대 장수

const _prompt = '''너는 대학 장학 공지에서 정보를 뽑는 추출기다.
아래 공지와 첨부를 읽고 주어진 JSON 스키마대로만 답하라.

규칙
1. 원문에 없는 값은 지어내지 말고 null로 둔다.
2. 날짜는 YYYY-MM-DD. 연도가 빠져 있으면 게시일({posted_at}) 이후 가장 가까운 날짜로 본다.
3. apply_end는 학생이 신청하거나 서류를 내야 하는 마지막 날이다. 학과·학교 내부 마감, 결과 발표일이 아니다.
4. 한 공지에 장학금이 여러 개면 각각 따로 적는다. 신청 기간이 같아도 이름이 다르면 따로 적는다.
5. 신청 공고가 아니면(근로장학 출근부 제출, 선발 결과, 일반 안내 등) is_application_notice=false, scholarships=[].
6. 소득 조건은 학자금 지원구간(분위) 숫자로 적는다. 예: "8구간 이하" → 8.
7. 학점 조건은 만점 기준(4.5 또는 4.3)도 gpa_scale에 적는다.
8. evidence에는 마감일이 적힌 원문 문장을 한 글자도 바꾸지 말고 그대로 옮긴다.

공지 제목: {title}
게시일: {posted_at}
작성 부서: {author}
''';

String buildPrompt(String title, String? postedAt, String? author) => _prompt
    .replaceAll('{title}', title)
    .replaceAll('{posted_at}', postedAt ?? 'None')
    .replaceAll('{author}', author ?? 'None');

/// 고쳐야 하는 오류(키·모델 이름). 다른 글로 넘어가도 똑같이 실패하므로 수집을 멈춘다.
class FatalGeminiError implements Exception {
  final String message;
  FatalGeminiError(this.message);
  @override
  String toString() => message;
}

class Gemini {
  final String apiKey;
  final String model;
  final http.Client client;
  Gemini(this.apiKey, this.model, [http.Client? client]) : client = client ?? http.Client();

  /// 공지·첨부를 보내 양식대로 채운 JSON을 받는다. 한 번 실패하면 5초 쉬고 한 번 더.
  Future<Map<String, dynamic>> extract(String prompt, List<PreparedDoc> docs) async {
    final parts = <Map<String, dynamic>>[];
    for (final d in docs) {
      if (d.text != null && d.text!.isNotEmpty) {
        final t = d.text!.length > 60000 ? d.text!.substring(0, 60000) : d.text!;
        parts.add({'text': '[첨부: ${d.name}]\n$t'});
      } else if (d.data != null) {
        parts.add({'text': '[첨부: ${d.name}]'});
        parts.add({
          'inlineData': {'mimeType': d.mime, 'data': base64Encode(d.data!)}
        });
      }
    }
    parts.add({'text': prompt}); // 지시문은 맨 끝 (자료를 먼저 보여 주는 편이 잘 따름)
    final body = jsonEncode({
      'contents': [
        {'role': 'user', 'parts': parts}
      ],
      'generationConfig': {
        'responseMimeType': 'application/json',
        'responseJsonSchema': jsonDecode(kExtractionSchema),
        'temperature': 0,
      },
    });
    final uri = Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent');
    Object? last;
    for (var attempt = 1; attempt <= 2; attempt++) {
      try {
        final res = await client
            .post(uri, headers: {'content-type': 'application/json', 'x-goog-api-key': apiKey}, body: body)
            .timeout(const Duration(seconds: 120));
        final text = utf8.decode(res.bodyBytes);
        if (res.statusCode == 400 && text.contains('API_KEY') ||
            res.statusCode == 401 ||
            res.statusCode == 403 ||
            res.statusCode == 404) {
          throw FatalGeminiError('Gemini ${res.statusCode}: ${_short(text)}');
        }
        if (res.statusCode != 200) throw Exception('Gemini ${res.statusCode}: ${_short(text)}');
        final j = jsonDecode(text) as Map<String, dynamic>;
        final cand = (j['candidates'] as List?)?.firstOrNull as Map<String, dynamic>?;
        final out = ((cand?['content'] as Map?)?['parts'] as List? ?? const [])
            .map((p) => (p as Map)['text'] ?? '')
            .join();
        final parsed = jsonDecode(out);
        if (parsed is! Map<String, dynamic>) throw const FormatException('응답이 JSON 객체가 아님');
        return parsed;
      } on FatalGeminiError {
        rethrow;
      } catch (e) {
        last = e;
        if (attempt < 2) await Future<void>.delayed(const Duration(seconds: 5));
      }
    }
    throw Exception('Gemini 실패: $last');
  }

  static String _short(String s) => s.length > 300 ? s.substring(0, 300) : s;
}

// ---------- 검증 (값을 지우지 않고 "확인 필요"로 표시만 한다) ----------

DateTime? parseDay(String? v) {
  if (v == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(v);
  if (m == null) return null;
  final d = DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  return d.month == int.parse(m[2]!) ? d : null; // 2월 30일 같은 날짜는 버림
}

/// 장학금 하나를 검사해 문제 목록을 돌려준다 (비었으면 정상).
List<String> validate(Map<String, dynamic> s, String? postedAt) {
  final issues = <String>[];
  final end = parseDay(s['apply_end'] as String?), start = parseDay(s['apply_start'] as String?);
  final posted = parseDay(postedAt);
  if ('${s['name'] ?? ''}'.trim().isEmpty || '${s['organizer'] ?? ''}'.trim().isEmpty) issues.add('이름 또는 주최 없음');
  if (end == null) issues.add('마감일 없음'); // 알림을 걸 수 없음
  if (end != null && posted != null && end.isBefore(posted)) issues.add('마감일이 게시일보다 앞섬'); // 연도 오류 가능성
  if (end != null && posted != null && end.isAfter(posted.add(const Duration(days: 400)))) issues.add('마감일이 너무 멂');
  if (start != null && end != null && start.isAfter(end)) issues.add('시작일이 마감일보다 늦음');
  if (end != null && !dateInText(end, '${s['evidence'] ?? ''}')) issues.add('근거 문장에 마감일이 없음'); // 지어낸 날짜일 가능성
  final conf = (s['confidence'] as num?)?.toDouble() ?? 0;
  if (conf < kMinConfidence) issues.add('확신도 낮음 ${conf.toStringAsFixed(2)}');
  return issues;
}

/// 글 안에 그 날짜의 월·일이 적혀 있는지 (12.28 / 12/28 / 12월 28 / 12-28)
bool dateInText(DateTime d, String text) =>
    RegExp('(?<!\\d)0?${d.month}\\s*[./월\\-]\\s*0?${d.day}(?!\\d)').hasMatch(text);
