// 기기 저장소 — 프로필·신청 기록·알림 기록·마지막 목록. 기기 밖으로 보내지 않는다.
//
// SharedPreferencesAsync는 값을 메모리에 붙잡아 두지 않고 매번 저장소에서 읽는다.
// 앱과 백그라운드 작업(별도 isolate)이 같은 값을 함께 쓰므로, 한쪽이 바꾼 값을 다른 쪽이 바로 봐야 한다.
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class K {
  static const profile = 'profile'; // Profile
  static const posts = 'posts'; // posts.json 원문 (오프라인용 마지막 목록)
  static const lastSync = 'lastSync'; // 기기에서 마지막으로 받아 온 시각 (ISO)
  static const applied = 'applied'; // List<String> 신청 완료한 장학금 id
  static const seen = 'seen'; // List<String> "새 장학금" 판단에 쓰는 이미 본 id
  static const scheduled = 'scheduled'; // List<int> 지금 예약해 둔 리마인더 알림 id
}

class Store {
  static final _p = SharedPreferencesAsync();

  static Future<Object?> loadJson(String key) async {
    final s = await _p.getString(key);
    if (s == null) return null;
    try {
      return jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveJson(String key, Object? value) => _p.setString(key, jsonEncode(value));

  static Future<String?> loadString(String key) => _p.getString(key);
  static Future<void> saveString(String key, String value) => _p.setString(key, value);

  static Future<List<String>?> loadList(String key) async {
    final v = await loadJson(key);
    return v is List ? v.map((e) => '$e').toList() : null;
  }
}
