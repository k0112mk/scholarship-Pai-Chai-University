// 장학금 목록 받기. 받은 목록은 기기에 보관해 오프라인에서도 보이게 한다.
// 요청에는 개인정보를 전혀 싣지 않는다 (모든 학생이 같은 파일을 받음).
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'collector/collector.dart';
import 'models.dart';
import 'storage.dart';

/// 빌드할 때 `--dart-define=POSTS_URL=https://…/posts.json`으로 정한다.
/// 비워 두면 웹 미리보기는 같은 서버의 posts.json을, 폰 앱은 앱에 묶인 목록(assets/posts.json)만 쓴다.
const _definedUrl = String.fromEnvironment('POSTS_URL');

String? get postsUrl {
  if (_definedUrl.isNotEmpty) return _definedUrl;
  if (kIsWeb) return Uri.base.resolve('posts.json').toString();
  return null;
}

class Cached {
  final PostsFile? file;
  final String? lastSync;
  const Cached(this.file, this.lastSync);
}

/// 기기에 보관한 목록. 없으면 앱에 묶인 목록(빌드 시점 posts.json)을 쓴다.
Future<Cached> loadCached() async {
  final raw = await Store.loadString(K.posts);
  final last = await Store.loadString(K.lastSync);
  PostsFile? file = raw == null ? null : PostsFile.tryParse(_decode(raw));
  if (file == null && !kIsWeb) {
    try {
      file = PostsFile.tryParse(_decode(await rootBundle.loadString('assets/posts.json')));
    } catch (_) {}
  }
  return Cached(file, last);
}

Object? _decode(String s) {
  try {
    return jsonDecode(s);
  } catch (_) {
    return null;
  }
}

/// 서버에서 새 목록을 받아 저장한다. 받을 주소가 없으면 null, 실패하면 예외 (호출한 쪽은 보관본을 계속 쓴다).
Future<Cached?> fetchPosts() async {
  final url = postsUrl;
  if (url == null) return null;
  final uri = Uri.parse(url);
  // CDN·브라우저 캐시를 피하려고 시각을 붙인다
  final busted = uri.replace(queryParameters: {...uri.queryParameters, 't': '${DateTime.now().millisecondsSinceEpoch}'});
  final res = await http.get(busted, headers: {'Cache-Control': 'no-cache'}).timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
  final body = utf8.decode(res.bodyBytes);
  final file = PostsFile.tryParse(_decode(body));
  if (file == null) throw const FormatException('알 수 없는 posts.json 형식');
  final last = DateTime.now().toUtc().toIso8601String();
  await Store.saveString(K.posts, body);
  await Store.saveString(K.lastSync, last);
  return Cached(file, last);
}

/// 새 목록을 받아 올 길이 있는지: 폰이 직접 수집(키를 넣은 개인용 빌드)하거나, 공개 주소에서 받거나.
bool get remoteEnabled => collectorEnabled || postsUrl != null;

/// 새 목록 받기. 폰 수집기가 있으면 학교 사이트를 직접 확인하고(3시간 간격, 직접 새로 고침은 10분),
/// 없으면 공개 주소의 posts.json을 받는다. 새로 받은 것이 없으면 null.
Future<Cached?> refresh({bool manual = false}) async {
  if (collectorEnabled) {
    final r = await Collector.runIfDue(manual: manual);
    return r == null ? null : Cached(r.file, await Store.loadString(K.lastSync));
  }
  return fetchPosts();
}
