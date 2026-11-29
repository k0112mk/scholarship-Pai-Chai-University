// 백그라운드 러너 (@capacitor/background-runner).
// 앱이 꺼져 있어도 안드로이드 WorkManager가 몇 시간마다 이 파일을 별도 JS 환경에서 실행한다.
// 웹 API는 fetch 정도만 있고, 저장소는 CapacitorKV(앱과 같은 SharedPreferences),
// 알림은 CapacitorNotifications로 즉시 표시만 한다.
//
// 하는 일
//  1. posts.json을 받아 보관 (앱을 열면 바로 최신 목록)
//  2. 처음 보는 장학금 중 충족/확인 필요 → "새 장학금" 알림
//  3. 앱이 아직 리마인더를 예약하지 못한 장학금의 D-7·D-3·D-1 대체 알림
// 프로필은 기기 저장소에서 읽기만 하고, 어디로도 보내지 않는다.

import { dueFallbackReminders, isPostsFile, newPostNotices } from "../core"
import { K } from "../keys"
import type { PostsFile, Profile } from "../types"

declare const CapacitorKV: {
  get(key: string): { value?: string } | string | null | undefined
  set(key: string, value: string): void
}
declare const CapacitorNotifications: { schedule(list: unknown[]): void }
declare function addEventListener(
  name: string,
  handler: (resolve: (v?: unknown) => void, reject: (e?: unknown) => void, args: unknown) => void,
): void

function kvGet<T>(key: string, fallback: T): T {
  try {
    const r = CapacitorKV.get(key)
    const v = r && typeof r === "object" ? r.value : r
    return v ? (JSON.parse(v) as T) : fallback
  } catch {
    return fallback
  }
}

function kvSet(key: string, value: unknown): void {
  CapacitorKV.set(key, JSON.stringify(value))
}

async function backgroundSync(): Promise<void> {
  const profile = kvGet<Profile | null>(K.profile, null)
  const url = kvGet<string | null>(K.postsUrl, null)
  // 프로필이 없거나, 앱에 묶인 파일(localhost)만 있으면 할 일이 없다
  if (!profile || !url || !/^https?:\/\//.test(url) || /\/\/localhost[:/]/.test(url)) return

  const res = await fetch(`${url}${url.includes("?") ? "&" : "?"}t=${Date.now()}`)
  if (!res.ok) return
  const file = JSON.parse(await res.text()) as PostsFile
  if (!isPostsFile(file)) return
  kvSet(K.posts, file)
  kvSet(K.lastSync, new Date().toISOString())

  const now = new Date()
  const applied = new Set(kvGet<string[]>(K.applied, []))
  const fresh = newPostNotices(file.posts, profile, kvGet<string[] | null>(K.seen, null), now)
  const fallback = dueFallbackReminders(
    file.posts,
    profile,
    applied,
    kvGet<Record<string, string>>(K.scheduled, {}),
    kvGet<string[]>(K.runnerSent, []),
    now,
  )
  const list = [...fresh.notices, ...fallback.notices].map((n) => ({
    id: n.id,
    title: n.title,
    body: n.body,
    smallIcon: "ic_stat_notify",
    autoCancel: true,
    // 누르면 MainActivity가 이 값을 읽어 해당 상세를 연다.
    // scheduleAt은 일부러 비운다: 러너가 시각 문자열을 기기 시간대로 잘못 읽어 즉시 표시가 가장 정확하다.
    actionTypeId: `post:${n.postId}`,
  }))
  if (list.length) CapacitorNotifications.schedule(list)
  kvSet(K.seen, fresh.seen)
  kvSet(K.runnerSent, fallback.sent)
}

addEventListener("sync", (resolve) => {
  backgroundSync().then(
    () => resolve(),
    (e) => {
      console.error(`장학알림 백그라운드 동기화 실패: ${String(e)}`)
      resolve() // 실패해도 resolve해야 러너가 정리된다 (다음 주기에 다시 시도)
    },
  )
})
