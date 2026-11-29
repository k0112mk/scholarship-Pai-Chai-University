// 폰 수집기 시험 — crawler/tests의 Python 시험과 같은 견본(실제 학교 페이지 HTML)·같은 기대값을 쓴다.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scholarship_alarm/collector/build.dart';
import 'package:scholarship_alarm/collector/collector.dart';
import 'package:scholarship_alarm/collector/docs.dart';
import 'package:scholarship_alarm/collector/extract.dart';
import 'package:scholarship_alarm/collector/pcu.dart';
import 'package:scholarship_alarm/models.dart';
import 'package:scholarship_alarm/storage.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

void main() {
  group('학교 게시판 읽기', () {
    test('실제 목록 1쪽: 고정 공지 3건 + 일반 글 10건', () {
      final items = parseList(fixture('pcu_list_real.html'));
      expect(items.length, 13);
      expect(items.take(4).map((i) => i.pinned), [true, true, true, false]);
      expect(items[0].postId, '1980624953');
      expect(items[0].title, '2027-1학기 교내장학금 신청 안내(12/1~28)');
      expect((items[0].postedAt, items[0].author), ('2026-11-27', '학생처장'));
      expect(items[3].postId, '1972437257');
      expect(items.last.title.startsWith('[한국장학재단] 2026년 2학기 푸른등대'), isTrue);
    });

    test('onclick·data-*·href 세 형태 모두에서 글 ID를 찾는다', () {
      final items = parseList(fixture('pcu_list_p1.html'));
      expect(items.map((i) => i.postId), ['1972430001', '1972437257', '1972430003']);
      expect(items[0].pinned && !items[1].pinned, isTrue);
      expect(items[1].postedAt, '2026-11-26');
      expect(items[1].author, '학생복지팀');
      expect(items[1].url.startsWith('https://www.pcu.ac.kr/kor/article/scholarship/1972437257?mno='), isTrue);
    });

    test('상세: 본문 이미지, 첨부 3개(미리보기 제외), 크기 표시 제거', () {
      final d = parseDetail(fixture('pcu_detail.html'), detailUrl('1972437257'));
      expect(d.bodyImages, ['https://www.pcu.ac.kr/upload/i97c8910e55b74a51a0f18c4220bd90371.png']);
      expect(d.attachments.map((a) => a.url.split('/').last), ['9a9d', '778b', '1305']);
      expect(d.attachments.first.name.endsWith('.hwp'), isTrue);
    });

    test('링크 글자가 "다운로드"면 앞쪽 파일 이름을 쓴다 (href 두 번)', () {
      const html = '<li class="filebox"><ul><li><span>2027 교내장학 안내.pdf</span>'
          '<a title="첨부파일 다운로드" href="/attach/h1/f1" href="#">다운로드</a>'
          '<a href="/attach/preview/h1/f1">미리보기</a></li></ul></li>';
      final d = parseDetail(html, detailUrl('1'));
      expect(d.attachments.map((a) => (a.name, a.url.split('/').last)), [('2027 교내장학 안내.pdf', 'f1')]);
    });
  });

  group('첨부 읽기', () {
    Uint8List record(int tag, List<int> payload) {
      final b = ByteData(4)..setUint32(0, tag | (payload.length << 20), Endian.little);
      return Uint8List.fromList([...b.buffer.asUint8List(), ...payload]);
    }

    List<int> u16(String s) => [for (final c in s.codeUnits) ...[c & 0xff, c >> 8]];

    test('HWP 문단: 탭은 남기고 표 제어 문자는 뺀다', () {
      final tab = [9, 0, ...List.filled(14, 0)];
      final table = [11, 0, ...List.filled(14, 0)];
      final para = [...u16('신청기간:'), ...tab, ...u16('12.28'), ...table, ...u16('\r')];
      final data = Uint8List.fromList([...record(66, List.filled(8, 0)), ...record(67, para), ...record(67, u16('제출서류'))]);
      expect(paraTexts(data), '신청기간:\t12.28\n제출서류');
    });

    test('HWPX: 문단마다 줄바꿈', () {
      const xml = '<hs:sec xmlns:hs="s" xmlns:hp="p"><hp:p><hp:run><hp:t>장학금 안내</hp:t></hp:run></hp:p>'
          '<hp:p><hp:run><hp:t>마감 12월 28일</hp:t></hp:run></hp:p></hs:sec>';
      final zip = Archive()..add(ArchiveFile.bytes('Contents/section0.xml', utf8.encode(xml)));
      expect(hwpxText(Uint8List.fromList(ZipEncoder().encode(zip))), '장학금 안내\n마감 12월 28일');
    });

    test('PDF는 파일째, 모르는 형식은 건너뜀', () {
      expect(prepare('a.pdf', Uint8List(3)).mime, 'application/pdf');
      expect(prepare('a.zip', Uint8List(3)).skipped, contains('지원하지 않는 형식'));
    });
  });

  group('검증', () {
    Map<String, dynamic> sch([Map<String, dynamic> kw = const {}]) => {
          'name': '교내장학금',
          'organizer': '배재대학교',
          'apply_start': '2026-12-01',
          'apply_end': '2026-12-28',
          'evidence': '신청기간: 2026.12.1.(화) ~ 12.28.(월)',
          'confidence': 0.9,
          ...kw,
        };

    test('검증 규칙', () {
      expect(validate(sch(), '2026-11-27'), isEmpty);
      expect(validate(sch({'apply_end': null}), '2026-11-27'), contains('마감일 없음'));
      expect(validate(sch({'apply_end': '2025-12-28', 'evidence': '12.28'}), '2026-11-27'), contains('마감일이 게시일보다 앞섬'));
      expect(validate(sch({'evidence': '자세한 내용은 첨부 참조'}), '2026-11-27'), contains('근거 문장에 마감일이 없음'));
      expect(validate(sch({'confidence': 0.5}), '2026-11-27').any((i) => i.startsWith('확신도 낮음')), isTrue);
    });

    test('여러 날짜 표기', () {
      final d = DateTime.utc(2027, 1, 7);
      for (final t in ['~1.7.', '2027. 1. 7.', '1월 7일', '01-07', '(26.11.24 ~ 27.01.07)']) {
        expect(dateInText(d, t), isTrue, reason: t);
      }
      expect(dateInText(d, '11.17'), isFalse);
    });
  });

  test('목록 만들기: 서버판(build.py)과 같은 id·같은 항목', () {
    // 이 저장소의 실제 추출 결과로 만든 목록이 crawler가 만든 posts.json과 같은 id를 내야 한다
    final seed = jsonDecode(File('assets/seed_state.json').readAsStringSync()) as Map<String, dynamic>;
    final server = jsonDecode(File('assets/posts.json').readAsStringSync()) as Map<String, dynamic>;
    final serverAt = DateTime.parse(server['generated_at'] as String);
    final mine = buildPostsJson((seed['extracted'] as Map).values.cast<Map<String, dynamic>>(), serverAt);
    final want = {for (final p in server['posts'] as List) if (p['deleted'] != true) p['id']};
    expect({for (final p in mine['posts'] as List) p['id']}, want);
    expect(makeId('https://x', '장학'), hasLength(10));
  });

  test('수집 전체 흐름: 새 글만 읽고, 첨부는 Referer와 함께, 결과가 목록에 들어간다', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    await Store.saveJson('crawlSeen', ['1972430001', '1972430003']); // 이미 본 글
    final calls = <String>[];
    final web = MockClient((req) async {
      calls.add('${req.url}${req.headers['Referer'] != null ? ' <ref>' : ''}');
      final u = req.url.toString();
      if (u.contains('pageIndex=1') && !u.contains('/scholarship/')) return http.Response.bytes(utf8.encode(fixture('pcu_list_p1.html')), 200);
      if (u.contains('pageIndex=')  && !u.contains('/scholarship/')) return http.Response('<html></html>', 200);
      if (u.contains('/attach/')) return http.Response.bytes([1, 2, 3], 200);
      return http.Response.bytes(utf8.encode(fixture('pcu_detail.html')), 200);
    });
    String? sentPrompt;
    final gem = MockClient((req) async {
      final body = jsonDecode(req.body) as Map;
      sentPrompt = jsonEncode(body);
      expect(req.headers['x-goog-api-key'], 'k');
      final answer = {
        'is_application_notice': true,
        'scholarships': [
          {
            'name': '희망장학금',
            'organizer': '배재대학교',
            'apply_start': '2026-12-01',
            'apply_end': '2026-12-28',
            'documents': ['신청서'],
            'requirements': {'grades': [2, 3, 4]},
            'evidence': '신청기간: 12.1 ~ 12.28',
            'confidence': 0.9,
          }
        ],
      };
      return http.Response.bytes(
          utf8.encode(jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': jsonEncode(answer)}
                  ]
                }
              }
            ]
          })),
          200);
    });
    final c = Collector(web: PoliteClient(web), gemini: Gemini('k', 'm', gem));
    final r = await c.run();
    expect(r.newPosts, 1);
    final p = r.file.posts.single;
    expect(p.name, '희망장학금');
    expect(p.status, '정상');
    expect(p.requirements.grades, [2, 3, 4]);
    expect(p.sourceUrl, detailUrl('1972437257'));
    expect(calls.where((c) => c.contains('/attach/')).every((c) => c.endsWith('<ref>')), isTrue);
    expect(sentPrompt, contains('공지 제목:'));
    expect(sentPrompt, isNot(contains('컴퓨터공학'))); // 프로필은 보내지 않는다
    // 저장된 목록을 앱이 그대로 읽는다
    expect(PostsFile.tryParse(jsonDecode((await Store.loadString(K.posts))!))?.posts.single.id, p.id);
    // 두 번째 실행: 새 글이 없으면 1쪽만 보고 멈춘다
    calls.clear();
    final r2 = await c.run();
    expect(r2.newPosts, 0);
    expect(calls, ['https://www.pcu.ac.kr/kor/article/scholarship?pageIndex=1']);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
