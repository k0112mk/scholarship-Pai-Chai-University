// 앱과 백그라운드 러너가 함께 쓰는 순수 함수들 (플러그인·DOM에 의존하지 않음).
// 날짜는 모두 한국 시간(Asia/Seoul, UTC+9, 서머타임 없음) 기준으로 계산한다.

import { evaluate } from "./match"
import type { MatchResult, Post, PostsFile, Profile } from "./types"

const DAY = 86_400_000
const KST_OFFSET = 9 * 3_600_000
export const REMINDER_DAYS = [7, 3, 1] as const

/** 한국 날짜 "YYYY-MM-DD" */
export function kstToday(now: Date): string {
  return new Date(now.getTime() + KST_OFFSET).toISOString().slice(0, 10)
}

function dayUtc(day: string): number | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(day ?? "")
  return m ? Date.UTC(+m[1], +m[2] - 1, +m[3]) : null
}

/** 마감까지 남은 날 (오늘 마감 = 0, 지남 = 음수, 마감일 없음 = null) */
export function daysUntil(day: string | null, now: Date): number | null {
  const end = day ? dayUtc(day) : null
  if (end == null) return null
  return Math.round((end - (dayUtc(kstToday(now)) as number)) / DAY)
}

/** 마감 n일 전 오전 9시(한국) = 그날 00:00 UTC */
export function reminderAt(day: string, n: number): Date | null {
  const end = dayUtc(day)
  return end == null ? null : new Date(end - n * DAY)
}

export function ddayLabel(days: number | null): string {
  if (days == null) return "마감 미정"
  if (days === 0) return "D-DAY"
  return days > 0 ? `D-${days}` : "마감"
}

/**
 * 알림 id: "장학금 id + 종류"를 32비트 정수로 바꾼 값 (FNV-1a).
 * 같은 장학금·같은 D-n이면 항상 같은 숫자가 나오므로 정확히 찾아 취소·덮어쓰기할 수 있다.
 * 안드로이드 알림 id는 int라 양수 31비트로 줄인다.
 */
export function notificationId(postId: string, tag: string): number {
  let h = 0x811c9dc5
  const s = `${postId}:${tag}`
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i)
    h = Math.imul(h, 0x01000193)
  }
  return (h >>> 1) || 1
}

export function isPostsFile(x: unknown): x is PostsFile {
  const f = x as PostsFile
  return !!f && typeof f === "object" && f.version === 1 && Array.isArray(f.posts)
}

export type Entry = { post: Post; match: MatchResult; days: number | null; applied: boolean }

/**
 * 목록에 보일 항목: 삭제·미달·마감 지난 항목은 숨긴다.
 * 정렬: 신청 완료는 아래로, 나머지는 마감 임박 순(마감일 모름은 그 뒤).
 */
export function visibleEntries(posts: Post[], profile: Profile, applied: Set<string>, now: Date): Entry[] {
  const out: Entry[] = []
  for (const post of posts) {
    if (post.deleted) continue
    const days = daysUntil(post.apply_end, now)
    if (days != null && days < 0) continue
    const match = evaluate(post, profile)
    if (match.verdict === "미달") continue
    out.push({ post, match, days, applied: applied.has(post.id) })
  }
  return out.sort(
    (a, b) =>
      Number(a.applied) - Number(b.applied) ||
      (a.days ?? 99_999) - (b.days ?? 99_999) ||
      a.post.name.localeCompare(b.post.name, "ko"),
  )
}

export type Notice = { id: number; postId: string; title: string; body: string; at?: Date }

/** 마감 리마인더(D-7·D-3·D-1 오전 9시) 계획. 신청 완료·미달·지난 시각은 뺀다. */
export function planReminders(posts: Post[], profile: Profile, applied: Set<string>, now: Date): Notice[] {
  const out: Notice[] = []
  for (const e of visibleEntries(posts, profile, applied, now)) {
    if (e.applied || !e.post.apply_end) continue
    for (const n of REMINDER_DAYS) {
      const at = reminderAt(e.post.apply_end, n)
      if (!at || at.getTime() <= now.getTime()) continue // 지난 시각은 건너뜀
      out.push({
        id: notificationId(e.post.id, `D-${n}`),
        postId: e.post.id,
        title: `마감 D-${n}: ${e.post.name}`,
        body:
          e.match.verdict === "확인 필요"
            ? "자격 확인이 필요해요 · 아직 신청 완료로 표시되지 않았어요."
            : "아직 신청 완료로 표시되지 않았어요.",
        at,
      })
    }
  }
  return out
}

/**
 * 동기화 때 "새로 보이는" 장학금 알림.
 * seen = 지금까지 본 장학금 id 목록. null이면 첫 동기화이므로 알리지 않고 전부 본 것으로 기록한다
 * (설치 직후 기존 공고 수십 건이 한꺼번에 울리지 않게). 미달 항목도 본 것으로 기록해,
 * 나중에 프로필을 고쳐 보이게 되더라도 앱 안에서 이미 확인하므로 다시 울리지 않는다.
 */
export function newPostNotices(
  posts: Post[],
  profile: Profile,
  seen: string[] | null,
  now: Date,
): { notices: Notice[]; seen: string[] } {
  const live = posts.filter((p) => !p.deleted)
  if (seen == null) return { notices: [], seen: live.map((p) => p.id) }
  const known = new Set(seen)
  const visible = new Map(visibleEntries(live, profile, new Set(), now).map((e) => [e.post.id, e]))
  const notices: Notice[] = []
  for (const p of live) {
    if (known.has(p.id)) continue
    known.add(p.id)
    const e = visible.get(p.id)
    if (!e) continue
    const due = e.days == null ? "마감일 확인 필요" : `마감 ${ddayLabel(e.days)}`
    notices.push({
      id: notificationId(p.id, "new"),
      postId: p.id,
      title: `새 장학금: ${p.name}`,
      body: `${e.match.verdict} · ${due}`,
    })
  }
  return { notices, seen: [...known] }
}

/**
 * 백그라운드 러너용 대체 리마인더.
 * 앱이 열리지 않은 사이 새로 들어온(또는 마감일이 바뀐) 장학금은 앱이 예약해 두지 못했으므로,
 * 러너가 D-n 오전 9시 이후 처음 돌 때 바로 알린다. scheduled = 앱이 예약해 둔 {id: 마감일}.
 */
export function dueFallbackReminders(
  posts: Post[],
  profile: Profile,
  applied: Set<string>,
  scheduled: Record<string, string>,
  sent: string[],
  now: Date,
): { notices: Notice[]; sent: string[] } {
  const done = new Set(sent)
  const notices: Notice[] = []
  for (const e of visibleEntries(posts, profile, applied, now)) {
    const end = e.post.apply_end
    if (e.applied || !end || scheduled[e.post.id] === end) continue
    for (const n of REMINDER_DAYS) {
      const at = reminderAt(end, n)
      const key = `${e.post.id}:${end}:D-${n}`
      if (!at || done.has(key)) continue
      if (now.getTime() >= at.getTime() && now.getTime() < at.getTime() + DAY) {
        done.add(key)
        notices.push({
          id: notificationId(e.post.id, `D-${n}`),
          postId: e.post.id,
          title: `마감 D-${n}: ${e.post.name}`,
          body: "아직 신청 완료로 표시되지 않았어요.",
        })
      }
    }
  }
  return { notices, sent: [...done].slice(-500) }
}
