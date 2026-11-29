// 알림 — 폰 안에서만 판정하고 예약한다 (푸시 서버 없음).
//
// 예약은 "바라는 상태로 맞추기" 방식이다: 매번 지금 프로필·신청 기록·목록으로 있어야 할 리마인더를
// 계산하고, 예약돼 있는데 더는 필요 없는 것은 취소, 필요한 것은 (같은 id로 덮어써) 예약한다.
// 그래서 신청 완료, 삭제(deleted), 마감일 변경, 프로필 수정으로 미달이 된 경우가 모두 한 길로 처리된다.
//
// 앱과 백그라운드 작업(background.dart)이 같은 함수를 쓴다. 둘 다 같은 플러그인으로 예약하므로
// 앱이 꺼져 있는 동안 받은 변경(삭제·마감일 변경)도 백그라운드에서 바로 예약을 고친다.
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:workmanager/workmanager.dart';

import 'core.dart';
import 'models.dart';
import 'storage.dart';
import 'sync.dart';

class Notifier {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// 알림은 폰(안드로이드)에서만. 웹 미리보기에서는 아무것도 하지 않는다.
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'scholarship',
      '장학금 알림',
      channelDescription: '새 장학금과 마감 리마인더',
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_stat_notify',
      color: Color(0xFF3B6FF5),
    ),
  );

  /// 플러그인 준비. onTap은 앱이 켜져 있을 때 알림을 누르면 불린다 (백그라운드 작업에서는 null).
  static Future<void> init({void Function(String postId)? onTap}) async {
    if (!supported || _ready) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_notify')),
      onDidReceiveNotificationResponse: (r) {
        final id = r.payload;
        if (id != null && id.isNotEmpty) onTap?.call(id);
      },
    );
    _ready = true;
  }

  /// 앱이 꺼져 있다가 알림을 눌러 켜졌으면 그 장학금 id
  static Future<String?> launchPostId() async {
    if (!supported) return null;
    final d = await _plugin.getNotificationAppLaunchDetails();
    if (d == null || !d.didNotificationLaunchApp) return null;
    final id = d.notificationResponse?.payload;
    return (id == null || id.isEmpty) ? null : id;
  }

  /// 안드로이드 13 이상 알림 권한 (프로필 저장 직후에 부른다)
  static Future<bool> requestPermission() async {
    if (!supported) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? false;
  }

  /// 마감 리마인더를 지금 상태에 맞춘다.
  static Future<void> reconcile(List<Post> posts, Profile profile, Set<String> applied) async {
    if (!supported) return;
    await init();
    final plan = planReminders(posts, profile, applied, DateTime.now());
    final wanted = {for (final n in plan) n.id};
    try {
      // 우리가 예약했던 id 중 더는 필요 없는 것 취소 (신청 완료·삭제·마감일 변경·미달)
      final before = (await Store.loadList(K.scheduled) ?? const []).map(int.tryParse).whereType<int>();
      final pending = (await _plugin.pendingNotificationRequests()).map((p) => p.id);
      for (final id in {...before, ...pending}) {
        if (!wanted.contains(id)) await _plugin.cancel(id: id);
      }
      for (final n in plan) {
        await _plugin.zonedSchedule(
          id: n.id,
          title: n.title,
          body: n.body,
          payload: n.postId,
          // 오전 9시(한국) = 계산해 둔 UTC 시각. 기기 시간대와 상관없이 같은 순간에 울린다.
          scheduledDate: tz.TZDateTime.from(n.at!, tz.UTC),
          notificationDetails: _details,
          // 정확한 시각 권한(SCHEDULE_EXACT_ALARM)은 요청하지 않는다: 몇 분 늦어도 충분하다.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
      await Store.saveJson(K.scheduled, [for (final id in wanted) '$id']);
    } catch (e) {
      debugPrint('리마인더 예약 실패: $e');
    }
  }

  /// 동기화 직후: 처음 보는 장학금 중 충족/확인 필요인 것을 바로 알린다 (이미 알린 id는 다시 안 알림).
  static Future<void> notifyNewPosts(List<Post> posts, Profile profile) async {
    final seen = await Store.loadList(K.seen);
    final r = newPostNotices(posts, profile, seen, DateTime.now());
    if (supported && r.notices.isNotEmpty) {
      await init();
      for (final n in r.notices) {
        try {
          await _plugin.show(id: n.id, title: n.title, body: n.body, notificationDetails: _details, payload: n.postId);
        } catch (e) {
          debugPrint('새 장학금 알림 실패: $e');
        }
      }
    }
    await Store.saveJson(K.seen, r.seen);
  }
}

// ---------- 백그라운드 동기화 (안드로이드 WorkManager) ----------

const _taskName = 'scholarship-sync';

/// 앱이 꺼져 있어도 안드로이드가 몇 시간마다 이 함수를 별도 isolate에서 실행한다.
/// 하는 일: posts.json 받기 → 새 장학금 알림 → 마감 리마인더 다시 맞추기.
/// 프로필은 기기 저장소에서 읽기만 하고, 어디로도 보내지 않는다.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, _) async {
    try {
      final profile = Profile.tryParse(await Store.loadJson(K.profile));
      if (profile == null) return true;
      final fresh = await refresh(); // 폰 수집(3시간 간격) 또는 공개 주소에서 받기
      final file = fresh?.file;
      if (file == null) return true;
      final applied = (await Store.loadList(K.applied) ?? const <String>[]).toSet();
      await Notifier.notifyNewPosts(file.posts, profile);
      await Notifier.reconcile(file.posts, profile, applied);
      return true;
    } catch (e) {
      debugPrint('장학알림 백그라운드 동기화 실패: $e');
      return true; // 실패해도 다음 주기에 다시 시도한다 (재시도 폭주 방지)
    }
  });
}

class Background {
  /// 앱 시작 때 한 번. 새 목록을 받을 길이 없는 빌드면 할 일이 없어 등록하지 않는다.
  static Future<void> init() async {
    if (!Notifier.supported || !remoteEnabled) return;
    await Workmanager().initialize(callbackDispatcher);
  }

  /// 주기 작업 등록. 서버 갱신(하루 4번)보다 촘촘하면 충분하다. 실제 주기는 안드로이드가 정한다.
  static Future<void> register() async {
    if (!Notifier.supported || !remoteEnabled) return;
    await Workmanager().registerPeriodicTask(
      _taskName,
      _taskName,
      frequency: const Duration(hours: 2),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    );
  }
}
