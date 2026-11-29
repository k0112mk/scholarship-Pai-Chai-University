import type { CapacitorConfig } from '@capacitor/cli'

// 학교 소유처럼 보이지 않도록 kr.ac.pcu.* 가 아닌 패키지 이름을 쓴다.
const config: CapacitorConfig = {
  appId: 'com.scholarshipalarm.app',
  appName: '장학알림',
  webDir: 'dist',
  plugins: {
    SystemBars: {
      // 상태 바·내비게이션 바 높이를 --safe-area-inset-* CSS 변수로 받아 여백에 쓴다
      insetsHandling: 'css',
      initialViewportFitValueHint: 'cover',
      style: 'LIGHT',
    },
    LocalNotifications: {
      smallIcon: 'ic_stat_notify',
      iconColor: '#3B6FF5',
    },
    BackgroundRunner: {
      // label은 src/keys.ts의 STORE_GROUP과 같아야 한다 (러너 저장소 = 앱 저장소)
      label: 'com.scholarshipalarm.app.sync',
      src: 'runners/background.js',
      event: 'sync',
      repeat: true,
      interval: 120, // 분. 서버 갱신(하루 4번)보다 촘촘하면 충분하다. 실제 주기는 안드로이드가 정한다
      autoStart: true,
    },
  },
}

export default config
