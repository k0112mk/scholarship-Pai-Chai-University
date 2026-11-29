import { useCallback, useEffect, useMemo, useRef, useState } from "react"
import type { ReactNode } from "react"
import { App as CapApp } from "@capacitor/app"
import { GraduationCap } from "lucide-react"
import { daysUntil, visibleEntries, type Entry } from "./core"
import { K } from "./keys"
import { evaluate } from "./match"
import { notifyNewPosts, onNotificationTap, reconcileReminders, requestPermission } from "./notify"
import { isNative, openExternal } from "./platform"
import { load, remove, save } from "./storage"
import { fetchPosts, loadCached } from "./sync"
import type { PostsFile, Profile } from "./types"
import { DetailScreen } from "./screens/DetailScreen"
import { ListScreen, type SyncState } from "./screens/ListScreen"
import { LockScreen } from "./screens/LockScreen"
import { ProfileScreen } from "./screens/ProfileScreen"

type Screen = "profile" | "list" | "detail" | "lock"

const screenTitles: Record<Screen, string> = {
  profile: "프로필 입력",
  list: "맞춤 장학금",
  detail: "장학금 상세",
  lock: "알림 화면",
}

export default function App() {
  const [booted, setBooted] = useState(false)
  const [profile, setProfile] = useState<Profile | null>(null)
  const [file, setFile] = useState<PostsFile | null>(null)
  const [applied, setApplied] = useState<Set<string>>(new Set())
  const [syncState, setSyncState] = useState<SyncState>("idle")
  const [screen, setScreen] = useState<Screen>("profile")
  const [selectedId, setSelectedId] = useState<string | null>(null)

  // 한 번만 등록하는 리스너(뒤로 가기·알림 탭·앱 복귀)가 최신 값을 보도록
  const latest = useRef({ screen, profile })
  latest.current = { screen, profile }

  const openPost = useCallback((id: string) => {
    setSelectedId(id)
    setScreen("detail")
  }, [])

  /** 서버에서 새 목록을 받는다. 실패해도 보관본은 그대로 보인다. */
  const sync = useCallback(async () => {
    setSyncState("syncing")
    try {
      const { file: fresh } = await fetchPosts()
      setFile(fresh)
      setSyncState("idle")
      const p = latest.current.profile
      if (fresh && p) await notifyNewPosts(fresh.posts, p)
    } catch (e) {
      console.warn("동기화 실패", e)
      setSyncState("error")
    }
  }, [])

  /** 러너 알림을 눌러 앱이 열린 경우 MainActivity가 남긴 장학금 id */
  const consumePendingOpen = useCallback(async () => {
    const id = await load<string | null>(K.pendingOpen, null)
    if (id) {
      await remove(K.pendingOpen)
      openPost(id)
    }
  }, [openPost])

  // 시작: 기기 저장소 → 화면 → 동기화 (앱을 열 때마다)
  useEffect(() => {
    let alive = true
    ;(async () => {
      const [p, a, cached] = await Promise.all([
        load<Profile | null>(K.profile, null),
        load<string[]>(K.applied, []),
        loadCached(),
      ])
      if (!alive) return
      setProfile(p)
      setApplied(new Set(a))
      setFile(cached.file)
      setScreen(p ? "list" : "profile")
      latest.current.profile = p
      setBooted(true)
      await consumePendingOpen()
      await sync()
    })()
    return () => {
      alive = false
    }
  }, [consumePendingOpen, sync])

  // 폰 전용 리스너: 알림 탭, 뒤로 가기, 앱 복귀
  useEffect(() => {
    if (!isNative) return
    onNotificationTap(openPost)
    const handles = [
      CapApp.addListener("backButton", () => {
        const { screen: s, profile: p } = latest.current
        if (s === "detail" || s === "lock" || (s === "profile" && p)) setScreen("list")
        else CapApp.minimizeApp()
      }),
      CapApp.addListener("resume", () => {
        consumePendingOpen()
        sync()
      }),
    ]
    return () => {
      handles.forEach((h) => h.then((x) => x.remove()))
    }
  }, [consumePendingOpen, openPost, sync])

  // 목록·프로필·신청 기록이 바뀔 때마다 마감 리마인더를 맞춘다
  // (신청 완료·삭제·마감일 변경·프로필 수정으로 미달이 된 경우 모두 여기서 취소·재예약)
  useEffect(() => {
    if (booted && profile && file) reconcileReminders(file.posts, profile, applied)
  }, [booted, profile, file, applied])

  const entries = useMemo(
    () => (file && profile ? visibleEntries(file.posts, profile, applied, new Date()) : []),
    [file, profile, applied],
  )
  const hiddenCount = useMemo(() => {
    if (!file || !profile) return 0
    const now = new Date()
    return file.posts.filter((p) => {
      if (p.deleted) return false
      const d = daysUntil(p.apply_end, now)
      return (d == null || d >= 0) && evaluate(p, profile).verdict === "미달"
    }).length
  }, [file, profile])

  // 상세는 목록에 없는 항목(예: 알림을 누른 뒤 미달이 된 항목)도 열 수 있게 직접 계산한다
  const selected: Entry | null = useMemo(() => {
    const post = file?.posts.find((p) => p.id === selectedId)
    if (!post || !profile) return null
    return { post, match: evaluate(post, profile), days: daysUntil(post.apply_end, new Date()), applied: applied.has(post.id) }
  }, [file, profile, applied, selectedId])

  const handleSaveProfile = async (p: Profile) => {
    const first = profile == null
    await save(K.profile, p)
    setProfile(p)
    latest.current.profile = p
    setScreen("list")
    if (first) {
      await requestPermission() // 안드로이드 13 이상 알림 권한은 프로필 저장 직후에 요청
      if (file) await notifyNewPosts(file.posts, p) // 첫 기록: 지금 보이는 공고는 알리지 않고 본 것으로 둔다
    }
  }

  const toggleDone = async (id: string) => {
    const next = new Set(applied)
    if (next.has(id)) next.delete(id)
    else next.add(id)
    setApplied(next)
    await save(K.applied, [...next]) // 리마인더 취소·재예약은 위 effect가 한다
  }

  const preview = !isNative // 웹 미리보기에서만 프로토타입 메뉴·잠금화면 미리보기

  let content: ReactNode
  if (!booted) content = <main className="screen" />
  else if (screen === "profile" || !profile)
    content = (
      <ProfileScreen
        key={profile ? "edit" : "new"}
        initial={profile}
        onSave={handleSaveProfile}
        onBack={profile ? () => setScreen("list") : undefined}
        onNotifications={preview ? () => setScreen("lock") : undefined}
      />
    )
  else if (screen === "detail" && selected)
    content = (
      <DetailScreen
        entry={selected}
        onBack={() => setScreen("list")}
        onApply={() => openExternal(selected.post.apply_url || selected.post.source_url)}
        onOpenSource={() => openExternal(selected.post.source_url)}
        onToggleDone={() => toggleDone(selected.post.id)}
      />
    )
  else if (screen === "lock" && preview)
    content = (
      <LockScreen
        entries={entries}
        onClose={() => setScreen("list")}
        onOpen={(id) => (id ? openPost(id) : setScreen("list"))}
      />
    )
  else
    content = (
      <ListScreen
        entries={entries}
        hiddenCount={hiddenCount}
        generatedAt={file?.generated_at ?? null}
        syncState={syncState}
        hasData={!!file}
        onSelect={openPost}
        onEditProfile={() => setScreen("profile")}
        onRefresh={sync}
        onNotifications={preview ? () => setScreen("lock") : undefined}
      />
    )

  return (
    <div className={`app-canvas ${isNative ? "is-native" : ""}`}>
      {preview && (
        <aside className="prototype-nav" aria-label="미리보기 화면 바로가기">
          <div className="nav-brand">
            <GraduationCap size={19} />
            <span>장학알림</span>
          </div>
          <p>WEB PREVIEW</p>
          {(Object.keys(screenTitles) as Screen[]).map((item, index) => (
            <button
              className={screen === item ? "active" : ""}
              key={item}
              onClick={() => {
                if (item !== "profile" && !profile) return
                if (item === "detail") {
                  const id = selectedId ?? entries[0]?.post.id
                  if (!id) return
                  setSelectedId(id)
                }
                setScreen(item)
              }}
            >
              <span>{String(index + 1).padStart(2, "0")}</span>
              {screenTitles[item]}
            </button>
          ))}
          <small>실제 posts.json으로 동작해요. 폰 앱에서는 이 메뉴 없이 전체 화면으로 보여요.</small>
        </aside>
      )}
      <div className={`phone-shell ${screen === "lock" && preview ? "is-lock" : ""}`}>{content}</div>
    </div>
  )
}
