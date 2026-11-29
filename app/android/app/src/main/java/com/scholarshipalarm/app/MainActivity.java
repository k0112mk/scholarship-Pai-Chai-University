package com.scholarshipalarm.app;

import android.content.Context;
import android.content.Intent;
import android.os.Bundle;

import com.getcapacitor.BridgeActivity;

import org.json.JSONObject;

public class MainActivity extends BridgeActivity {

    /** src/keys.ts의 STORE_GROUP, capacitor.config.ts의 BackgroundRunner label과 같은 이름 */
    private static final String STORE_GROUP = "com.scholarshipalarm.app.sync";
    private static final String RUNNER_TAP_ACTION = ".NOTIFICATION_CLICKED";

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        rememberRunnerNotificationTap(getIntent());
        rememberReminderTapOnColdStart(getIntent());
    }

    @Override
    protected void onNewIntent(Intent intent) {
        rememberRunnerNotificationTap(intent);
        super.onNewIntent(intent);
    }

    /**
     * 백그라운드 러너가 띄운 알림을 누르면 actionTypeId("post:장학금id")가 실려 온다.
     * 앱이 꺼져 있다가 켜질 때는 웹 쪽 리스너가 아직 없으므로, 기기 저장소에 남겨 두고
     * 웹 앱이 시작·복귀할 때 읽어 해당 장학금 상세를 연다 (App.tsx consumePendingOpen).
     */
    private void rememberRunnerNotificationTap(Intent intent) {
        if (intent == null || !RUNNER_TAP_ACTION.equals(intent.getAction())) return;
        String type = intent.getStringExtra("actionTypeId");
        if (type == null || !type.startsWith("post:")) return;
        savePendingOpen(type.substring("post:".length()));
    }

    /**
     * 마감 리마인더(@capacitor/local-notifications)를 눌러 앱이 "꺼진 상태에서" 켜질 때.
     * 이 플러그인은 새 인텐트(onNewIntent)만 웹으로 넘기고, 앱을 처음 띄운 인텐트는 넘기지 않는다
     * (에뮬레이터에서 확인). 그래서 알림에 실어 둔 extra.postId를 꺼내 같은 방식으로 남겨 둔다.
     * 앱이 이미 떠 있을 때는 플러그인 리스너가 처리하므로 여기서는 건드리지 않는다.
     */
    private void rememberReminderTapOnColdStart(Intent intent) {
        if (intent == null || !intent.hasExtra("LocalNotificationId")) return;
        String json = intent.getStringExtra("LocalNotficationObject"); // 플러그인 원문 철자 그대로
        if (json == null) return;
        try {
            JSONObject extra = new JSONObject(json).optJSONObject("extra");
            String postId = extra == null ? null : extra.optString("postId", null);
            if (postId != null && !postId.isEmpty()) savePendingOpen(postId);
        } catch (Exception ignored) {
            // 알림 내용이 예상과 다르면 그냥 목록으로 연다
        }
    }

    private void savePendingOpen(String postId) {
        getSharedPreferences(STORE_GROUP, Context.MODE_PRIVATE)
            .edit()
            .putString("pendingOpen", JSONObject.quote(postId))
            .apply();
    }
}
