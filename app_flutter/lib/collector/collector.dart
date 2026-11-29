// 폰 안의 수집기: 학교 게시판에서 새 글 찾기 → 첨부 읽기 → Gemini 추출 → posts.json 만들기.
// (개인용 빌드. 서버 대신 폰이 crawler/의 수집→추출→생성을 그대로 한다)
//
// 지키는 것
//  - 학교 사이트 요청은 2초 간격, 목록은 최대 3쪽, 한 번에 새 글 최대 10건
//  - 학교 사이트는 3시간에 한 번까지만 확인 (서버 판의 하루 4번과 비슷하게)
//  - Gemini에는 공지 내용만 보낸다. 프로필은 보내지 않는다.
//  - 추출에 실패한 글은 다음 확인 때 다시 시도하고, 3번 실패하면 포기한다(요금 보호)
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../models.dart';
import '../storage.dart';
import 'build.dart';
import 'docs.dart';
import 'extract.dart';
import 'pcu.dart';

/// 빌드할 때 `--dart-define-from-file=secrets.json`으로 넣는다 (저장소에는 커밋하지 않음).
const kGeminiKey = String.fromEnvironment('GEMINI_API_KEY');
const kGeminiModel = String.fromEnvironment('GEMINI_MODEL', defaultValue: 'gemini-3.1-flash-lite');

/// 폰에서 직접 수집할 수 있는 빌드인지 (웹 미리보기는 브라우저가 학교 사이트 요청을 막아서 안 됨)
bool get collectorEnabled => kGeminiKey.isNotEmpty && !kIsWeb;

const _maxPages = 3;
const _maxNewPerRun = 10;
const _maxAttempts = 3;
const _minInterval = Duration(hours: 3);
const _minManualInterval = Duration(minutes: 10);
const _lockFor = Duration(minutes: 15);
const _userAgent = 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/124.0 Mobile Safari/537.36 ScholarshipAlarmBot/0.1';

class CK {
  static const seen = 'crawlSeen'; // List<String> 처리한 글 ID
  static const retry = 'crawlRetry'; // Map<글 ID, 실패 횟수>
  static const extracted = 'crawlExtracted'; // Map<글 ID, 추출 결과>
  static const lastRun = 'crawlLastRun'; // 마지막으로 학교 사이트를 확인한 시각 (ISO)
  static const lock = 'crawlLock'; // 앱과 백그라운드가 동시에 돌지 않게 (ISO 만료 시각)
  static const lastError = 'crawlLastError';
}

/// 학교 서버에 부담을 주지 않는 HTTP: 요청 사이 2초, 실패하면 5초·10초 쉬고 다시.
class PoliteClient {
  final http.Client _c;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);
  PoliteClient([http.Client? c]) : _c = c ?? http.Client();

  Future<http.Response> get(String url, {String? referer}) async {
    Object? err;
    for (var attempt = 1; attempt <= 3; attempt++) {
      final wait = const Duration(seconds: 2) - DateTime.now().difference(_last);
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      try {
        final res = await _c.get(Uri.parse(url), headers: {
          'User-Agent': _userAgent, // 학교 서버가 브라우저가 아니면 첨부 다운로드를 거부한다
          'Referer': ?referer,
        }).timeout(const Duration(seconds: 30));
        _last = DateTime.now();
        if (res.statusCode >= 400) throw Exception('HTTP ${res.statusCode} $url');
        return res;
      } catch (e) {
        _last = DateTime.now();
        err = e;
        if (attempt < 3) await Future<void>.delayed(Duration(seconds: 5 * attempt));
      }
    }
    throw Exception('요청 실패: $err');
  }
}

class CollectResult {
  final PostsFile file;
  final int newPosts;
  const CollectResult(this.file, this.newPosts);
}

class Collector {
  final PoliteClient web;
  final Gemini gemini;
  Collector({PoliteClient? web, Gemini? gemini})
      : web = web ?? PoliteClient(),
        gemini = gemini ?? Gemini(kGeminiKey, kGeminiModel);

  /// 확인할 때가 됐으면 학교 사이트를 확인하고, 아니면 null (호출한 쪽은 보관본을 쓴다).
  /// manual = 사용자가 직접 새로 고침 (간격을 10분으로 줄인다).
  static Future<CollectResult?> runIfDue({bool manual = false}) async {
    if (!collectorEnabled) return null;
    final now = DateTime.now();
    final last = DateTime.tryParse(await Store.loadString(CK.lastRun) ?? '');
    if (last != null && now.difference(last) < (manual ? _minManualInterval : _minInterval)) return null;
    final lockUntil = DateTime.tryParse(await Store.loadString(CK.lock) ?? '');
    if (lockUntil != null && lockUntil.isAfter(now)) return null; // 다른 쪽(앱/백그라운드)이 수집 중
    await Store.saveString(CK.lock, now.add(_lockFor).toIso8601String());
    try {
      final r = await Collector().run();
      await Store.saveString(CK.lastRun, DateTime.now().toIso8601String());
      await Store.saveString(CK.lastError, '');
      return r;
    } catch (e) {
      await Store.saveString(CK.lastError, '$e');
      rethrow;
    } finally {
      await Store.saveString(CK.lock, '');
    }
  }

  Future<CollectResult> run() async {
    await _seedIfEmpty();
    final seen = (await Store.loadList(CK.seen) ?? const <String>[]).toSet();
    final retry = Map<String, int>.from(((await Store.loadJson(CK.retry)) as Map?)?.cast<String, int>() ?? {});
    final extracted = Map<String, dynamic>.from((await Store.loadJson(CK.extracted)) as Map? ?? {});

    // 1) 새 글 찾기: 일반 글이 전부 이미 본 글인 쪽에서 멈춘다
    final fresh = <String, ListItem>{};
    for (var page = 1; page <= _maxPages; page++) {
      final items = parseList((await web.get(listUrl(page))).body);
      if (items.isEmpty) break;
      for (final i in items) {
        if (!seen.contains(i.postId)) fresh.putIfAbsent(i.postId, () => i);
      }
      final regular = items.where((i) => !i.pinned);
      if (regular.isNotEmpty && regular.every((i) => seen.contains(i.postId))) break;
    }

    // 2) 글마다 상세·첨부를 읽어 추출. 키·모델 오류는 바로 멈춘다.
    var added = 0;
    FatalGeminiError? fatal;
    for (final item in fresh.values.take(_maxNewPerRun)) {
      try {
        extracted[item.postId] = await _extractPost(item);
        seen.add(item.postId);
        retry.remove(item.postId);
        added++;
      } on FatalGeminiError catch (e) {
        fatal = e;
        break;
      } catch (e) {
        debugPrint('추출 실패 ${item.postId}: $e');
        final n = (retry[item.postId] ?? 0) + 1;
        retry[item.postId] = n;
        if (n >= _maxAttempts) seen.add(item.postId); // 3번 실패하면 포기
      }
      // 글 하나 끝날 때마다 저장 (중간에 앱이 꺼져도 다시 하지 않게)
      await Store.saveJson(CK.seen, seen.toList());
      await Store.saveJson(CK.retry, retry);
      await Store.saveJson(CK.extracted, extracted);
    }

    // 3) 목록 만들기 (추출이 실패했어도 기존 결과로 만든다)
    final json = buildPostsJson(extracted.values.whereType<Map<String, dynamic>>(), DateTime.now());
    final body = jsonEncode(json);
    await Store.saveString(K.posts, body);
    await Store.saveString(K.lastSync, DateTime.now().toUtc().toIso8601String());
    if (fatal != null) throw fatal;
    return CollectResult(PostsFile.tryParse(json)!, added);
  }

  Future<Map<String, dynamic>> _extractPost(ListItem item) async {
    final detail = parseDetail((await web.get(item.url)).body, item.url);
    final docs = <PreparedDoc>[];
    for (final a in detail.attachments) {
      final res = await web.get(a.url, referer: item.url); // 첨부는 글 페이지에서 누른 것처럼 Referer 필요
      docs.add(prepare(a.name, Uint8List.fromList(res.bodyBytes)));
    }
    // 첨부로 읽을 게 없고 본문 이미지가 있으면 이미지를 대신 보낸다 (이미지 공지)
    if (!docs.any((d) => d.usable)) {
      for (final url in detail.bodyImages.take(kMaxBodyImages)) {
        final res = await web.get(url, referer: item.url);
        final name = url.split('/').last;
        docs.add(PreparedDoc(name, mime: mimeOf(name) ?? 'image/png', data: Uint8List.fromList(res.bodyBytes)));
      }
    }
    if (detail.bodyText.isNotEmpty) docs.insert(0, PreparedDoc('본문', text: detail.bodyText));
    final usable = docs.where((d) => d.usable).toList();
    final result = <String, dynamic>{
      'source': 'pcu',
      'post_id': item.postId,
      'title': item.title,
      'posted_at': item.postedAt,
      'source_url': item.url,
      'pinned': item.pinned,
      'model': gemini.model,
      'extracted_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (usable.isEmpty) {
      // 읽을 내용이 전혀 없으면 Gemini를 부르지 않는다
      result['is_application_notice'] = false;
      result['scholarships'] = <dynamic>[];
      return result;
    }
    final ext = await gemini.extract(buildPrompt(item.title, item.postedAt, item.author), usable);
    result['is_application_notice'] = ext['is_application_notice'] == true;
    result['scholarships'] = [
      for (final s in (ext['scholarships'] as List? ?? const []).whereType<Map<String, dynamic>>())
        () {
          final issues = validate(s, item.postedAt);
          return {...s, 'status': issues.isEmpty ? '정상' : '확인 필요', 'issues': issues};
        }(),
    ];
    return result;
  }

  /// 처음 설치하면 빌드할 때의 수집 상태(이미 처리한 글·추출 결과)로 시작한다.
  /// 그래야 첫 실행에 예전 글 수십 건을 다시 받아 Gemini에 보내지 않는다.
  Future<void> _seedIfEmpty() async {
    if (await Store.loadList(CK.seen) != null) return;
    try {
      final seed = jsonDecode(await rootBundle.loadString('assets/seed_state.json')) as Map<String, dynamic>;
      await Store.saveJson(CK.seen, seed['seen'] ?? const []);
      await Store.saveJson(CK.extracted, seed['extracted'] ?? const {});
    } catch (e) {
      debugPrint('수집 상태 씨앗 없음: $e');
      await Store.saveJson(CK.seen, const <String>[]);
    }
  }
}
