// 러너 전체 흐름: 가짜 CapacitorKV·CapacitorNotifications·fetch로 실제 러너 코드를 돌린다.
import { beforeEach, describe, expect, it, vi } from "vitest"
import { K } from "../keys"
import { me, post } from "../test-fixtures"

type Handler = (resolve: () => void, reject: () => void, args: unknown) => void

const kv: Record<string, string> = {}
const shown: { id: number; title: string; actionTypeId: string }[][] = []
let handler: Handler | null = null

beforeEach(async () => {
  for (const k of Object.keys(kv)) delete kv[k]
  shown.length = 0
  vi.stubGlobal("CapacitorKV", { get: (k: string) => ({ value: kv[k] }), set: (k: string, v: string) => (kv[k] = v) })
  vi.stubGlobal("CapacitorNotifications", { schedule: (l: never[]) => shown.push(l) })
  vi.stubGlobal("addEventListener", (_: string, h: Handler) => (handler = h))
  vi.useFakeTimers({ now: new Date("2026-11-28T09:05:00Z"), toFake: ["Date"] })
  vi.resetModules()
  await import("./background")
})

const run = () => new Promise<void>((resolve) => handler!(resolve, resolve, {}))

describe("백그라운드 러너", () => {
  it("새 장학금을 알리고 목록·기록을 저장한다", async () => {
    const file = { version: 1, generated_at: "2026-11-28T18:00:00+09:00", posts: [post({}, { id: "old" }), post({}, { id: "new", name: "희망장학금" })] }
    vi.stubGlobal("fetch", async () => ({ ok: true, text: async () => JSON.stringify(file) }))
    kv[K.profile] = JSON.stringify(me)
    kv[K.postsUrl] = JSON.stringify("https://example.github.io/repo/posts.json")
    kv[K.seen] = JSON.stringify(["old"])
    await run()
    expect(shown).toHaveLength(1)
    expect(shown[0].map((n) => [n.title, n.actionTypeId])).toEqual([["새 장학금: 희망장학금", "post:new"]])
    expect(JSON.parse(kv[K.posts]).posts).toHaveLength(2)
    expect(JSON.parse(kv[K.seen]).sort()).toEqual(["new", "old"])
  })

  it("프로필이 없거나 주소가 앱 내부(localhost)면 아무것도 하지 않는다", async () => {
    const fetch = vi.fn()
    vi.stubGlobal("fetch", fetch)
    kv[K.postsUrl] = JSON.stringify("https://localhost/posts.json")
    kv[K.profile] = JSON.stringify(me)
    await run()
    expect(fetch).not.toHaveBeenCalled()
  })
})
