// 알림 — 폰 안에서만 판정하고 예약한다 (푸시 서버 없음).
//
// 예약은 "바라는 상태로 맞추기" 방식이다: 매번 지금 프로필·신청 기록·목록으로 있어야 할 리마인더를
// 계산하고, 예약돼 있는데 더는 필요 없는 것은 취소, 필요한 것은 (같은 id로 덮어써) 예약한다.
// 그래서 신청 완료, 삭제(deleted), 마감일 변경, 프로필 수정으로 미달이 된 경우가 모두 한 길로 처리된다.

import { LocalNotifications } from "@capacitor/local-notifications"
import { newPostNotices, planReminders, type Notice } from "./core"
import { K } from "./keys"
import { isNative } from "./platform"
import { load, save } from "./storage"
import type { Post, Profile } from "./types"

const CHANNEL = "scholarship"
const ICON = "ic_stat_notify"

let channelReady: Promise<void> | null = null
function ensureChannel() {
  channelReady ??= LocalNotifications.createChannel({
    id: CHANNEL,
    name: "장학금 알림",
    description: "새 장학금과 마감 리마인더",
    importance: 4,
    visibility: 1,
  }).catch(() => undefined)
  return channelReady
}

function toNative(n: Notice) {
  return {
    id: n.id,
    title: n.title,
    body: n.body,
    channelId: CHANNEL,
    smallIcon: ICON,
    extra: { postId: n.postId },
    // 정확한 시각 권한(SCHEDULE_EXACT_ALARM)은 요청하지 않는다: 부정확 예약으로 충분하고,
    // 이 값을 빼면 플러그인이 "알람 및 리마인더" 설정 화면을 띄운다.
    isExactNotification: false,
    ...(n.at ? { schedule: { at: n.at, allowWhileIdle: true } } : {}),
  }
}

/** 안드로이드 13 이상 알림 권한 (프로필 저장 직후에 부른다) */
export async function requestPermission(): Promise<boolean> {
  if (!isNative) return false
  try {
    const cur = await LocalNotifications.checkPermissions()
    if (cur.display === "granted") return true
    const res = await LocalNotifications.requestPermissions()
    return res.display === "granted"
  } catch {
    return false
  }
}

/** 마감 리마인더를 지금 상태에 맞춘다. */
export async function reconcileReminders(posts: Post[], profile: Profile, applied: Set<string>): Promise<void> {
  if (!isNative) return
  const plan = planReminders(posts, profile, applied, new Date())
  const wanted = new Set(plan.map((n) => n.id))
  try {
    await ensureChannel()
    const { notifications: pending } = await LocalNotifications.getPending()
    const stale = pending.filter((p) => !wanted.has(p.id)).map((p) => ({ id: p.id }))
    if (stale.length) await LocalNotifications.cancel({ notifications: stale })
    if (plan.length) await LocalNotifications.schedule({ notifications: plan.map(toNative) })
  } catch (e) {
    console.warn("리마인더 예약 실패", e)
  }
  // 러너에게 "이 항목들은 앱이 이 마감일로 예약해 두었다"고 알려 중복 알림을 막는다
  const scheduled: Record<string, string> = {}
  for (const n of plan) {
    const p = posts.find((x) => x.id === n.postId)
    if (p?.apply_end) scheduled[p.id] = p.apply_end
  }
  await save(K.scheduled, scheduled)
}

/** 동기화 직후: 처음 보는 장학금 중 충족/확인 필요인 것을 바로 알린다 (이미 알린 id는 다시 안 알림). */
export async function notifyNewPosts(posts: Post[], profile: Profile): Promise<void> {
  const seen = await load<string[] | null>(K.seen, null)
  const { notices, seen: next } = newPostNotices(posts, profile, seen, new Date())
  if (isNative && notices.length) {
    try {
      await ensureChannel()
      await LocalNotifications.schedule({ notifications: notices.map(toNative) })
    } catch (e) {
      console.warn("새 장학금 알림 실패", e)
    }
  }
  await save(K.seen, next)
}

/** 알림을 누르면 해당 장학금 상세로 간다. */
export function onNotificationTap(open: (postId: string) => void): void {
  if (!isNative) return
  LocalNotifications.addListener("localNotificationActionPerformed", (ev) => {
    const id = ev.notification?.extra?.postId
    if (typeof id === "string") open(id)
  }).catch(() => undefined)
}
