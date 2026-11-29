import { describe, expect, it } from "vitest"
import {
  daysUntil,
  dueFallbackReminders,
  kstToday,
  newPostNotices,
  notificationId,
  planReminders,
  reminderAt,
  visibleEntries,
} from "./core"
import { me, post } from "./test-fixtures"

// 2026-11-28 18:05 KST
const NOW = new Date("2026-11-28T09:05:00Z")

describe("날짜 (한국 시간)", () => {
  it("한국 날짜와 D-day", () => {
    expect(kstToday(new Date("2026-11-28T15:30:00Z"))).toBe("2026-11-29") // 한국은 이미 다음 날 00:30
    expect(daysUntil("2026-12-05", NOW)).toBe(7)
    expect(daysUntil("2026-11-28", NOW)).toBe(0)
    expect(daysUntil("2026-11-27", NOW)).toBe(-1)
    expect(daysUntil(null, NOW)).toBeNull()
  })

  it("리마인더는 D-n 오전 9시 한국 시간", () => {
    expect(reminderAt("2026-12-28", 7)?.toISOString()).toBe("2026-12-21T00:00:00.000Z") // = 12/21 09:00 KST
  })
})

describe("알림 id", () => {
  it("같은 장학금·같은 D-n이면 같은 양의 정수, 다르면 다름", () => {
    const a = notificationId("a1b2c3d4e5", "D-7")
    expect(a).toBe(notificationId("a1b2c3d4e5", "D-7"))
    expect(Number.isInteger(a) && a > 0 && a <= 0x7fffffff).toBe(true)
    const all = new Set(["D-7", "D-3", "D-1", "new"].map((t) => notificationId("a1b2c3d4e5", t)))
    expect(all.size).toBe(4)
  })
})

describe("목록", () => {
  it("미달·마감 지남·삭제는 숨기고, 신청 완료는 아래, 나머지는 마감 임박 순", () => {
    const posts = [
      post({}, { id: "late", apply_end: "2027-01-10" }),
      post({}, { id: "soon", apply_end: "2026-12-01" }),
      post({}, { id: "past", apply_end: "2026-11-27" }),
      post({ grades: [1] }, { id: "fail" }),
      post({}, { id: "gone", deleted: true }),
      post({}, { id: "done", apply_end: "2026-11-30" }),
      post({}, { id: "nodate", apply_end: null }),
    ]
    const ids = visibleEntries(posts, me, new Set(["done"]), NOW).map((e) => e.post.id)
    expect(ids).toEqual(["soon", "late", "nodate", "done"])
  })
})

describe("마감 리마인더 계획", () => {
  it("D-7·D-3·D-1, 지난 시각·신청 완료·미달은 뺀다", () => {
    const posts = [
      post({}, { id: "x", apply_end: "2026-12-28" }),
      post({}, { id: "near", apply_end: "2026-12-01" }), // D-7(11/24)은 지남, D-3 11/28 09:00도 지남
      post({}, { id: "done", apply_end: "2026-12-28" }),
      post({ grades: [1] }, { id: "fail", apply_end: "2026-12-28" }),
    ]
    const plan = planReminders(posts, me, new Set(["done"]), NOW)
    expect(plan.map((n) => [n.postId, n.title.slice(0, 6)])).toEqual([
      ["near", "마감 D-1"],
      ["x", "마감 D-7"],
      ["x", "마감 D-3"],
      ["x", "마감 D-1"],
    ])
    expect(plan.find((n) => n.postId === "x" && n.title.startsWith("마감 D-1"))?.id).toBe(notificationId("x", "D-1"))
  })
})

describe("새 장학금 알림", () => {
  it("첫 동기화는 알리지 않고 전부 본 것으로 기록", () => {
    const r = newPostNotices([post({}, { id: "a" }), post({}, { id: "b" })], me, null, NOW)
    expect(r.notices).toEqual([])
    expect(r.seen.sort()).toEqual(["a", "b"])
  })

  it("처음 보는 충족/확인 필요만 알리고, 이미 알린 id는 다시 안 알림", () => {
    const posts = [
      post({}, { id: "old" }),
      post({}, { id: "new1", name: "희망장학금", apply_end: "2026-12-05" }),
      post({ free_text: "기타" }, { id: "new2", apply_end: null }),
      post({ grades: [1] }, { id: "fail" }),
    ]
    const r = newPostNotices(posts, me, ["old"], NOW)
    expect(r.notices.map((n) => [n.title, n.body])).toEqual([
      ["새 장학금: 희망장학금", "충족 · 마감 D-7"],
      ["새 장학금: 교내장학금", "확인 필요 · 마감일 확인 필요"],
    ])
    expect(r.seen).toContain("fail") // 미달도 본 것으로 기록
    expect(newPostNotices(posts, me, r.seen, NOW).notices).toEqual([])
  })
})

describe("러너 대체 리마인더", () => {
  const p = post({}, { id: "x", apply_end: "2026-12-05" }) // D-7 = 11/28 09:00 KST
  it("앱이 예약하지 않은 항목만, D-n 당일에 한 번", () => {
    const r = dueFallbackReminders([p], me, new Set(), {}, [], NOW)
    expect(r.notices.map((n) => n.title)).toEqual(["마감 D-7: 교내장학금"])
    expect(dueFallbackReminders([p], me, new Set(), {}, r.sent, NOW).notices).toEqual([])
    expect(dueFallbackReminders([p], me, new Set(), { x: "2026-12-05" }, [], NOW).notices).toEqual([]) // 앱이 예약함
    expect(dueFallbackReminders([p], me, new Set(), { x: "2026-12-01" }, [], NOW).notices).toHaveLength(1) // 마감일이 바뀜
    expect(dueFallbackReminders([p], me, new Set(["x"]), {}, [], NOW).notices).toEqual([]) // 신청 완료
  })
})
