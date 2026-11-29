// 기기 저장소 키. 앱(@capacitor/preferences)과 백그라운드 러너(CapacitorKV)가 같은 저장소를 쓴다.
// 안드로이드에서 둘 다 SharedPreferences이고, 러너 저장소 이름 = 러너 label이므로
// 앱의 Preferences group을 러너 label과 같게 맞춰 둔다. (MainActivity.java도 같은 이름을 쓴다)
export const STORE_GROUP = "com.scholarshipalarm.app.sync"

export const K = {
  profile: "profile", // Profile
  posts: "posts", // PostsFile (오프라인용 마지막 목록)
  lastSync: "lastSync", // 기기에서 마지막으로 받아 온 시각 (ISO)
  postsUrl: "postsUrl", // 러너가 받을 절대 주소
  applied: "applied", // string[] 신청 완료한 장학금 id
  seen: "seen", // string[] "새 장학금" 판단에 쓰는 이미 본 id
  scheduled: "scheduled", // Record<id, 마감일> 앱이 리마인더를 예약해 둔 항목
  runnerSent: "runnerSent", // string[] 러너가 대신 보낸 리마인더 키
  pendingOpen: "pendingOpen", // string 러너 알림을 눌러 열어야 할 장학금 id (MainActivity가 씀)
} as const
