import { Bell, ChevronRight, GraduationCap, RefreshCw, Sparkles, UserRound } from "lucide-react"
import type { Entry } from "../core"
import { DdayBadge, StatusBadge, formatWhen } from "./components"

export type SyncState = "idle" | "syncing" | "error"

function greeting(now = new Date()): string {
  const h = now.getHours()
  if (h < 5) return "늦은 밤이에요"
  if (h < 11) return "좋은 아침이에요"
  if (h < 17) return "좋은 오후예요"
  return "좋은 저녁이에요"
}

export function ListScreen({
  entries,
  hiddenCount,
  generatedAt,
  syncState,
  hasData,
  onSelect,
  onEditProfile,
  onRefresh,
  onNotifications,
}: {
  entries: Entry[]
  hiddenCount: number
  generatedAt: string | null
  syncState: SyncState
  hasData: boolean
  onSelect: (id: string) => void
  onEditProfile: () => void
  onRefresh: () => void
  /** 웹 미리보기에서만: 잠금화면 알림 미리보기 */
  onNotifications?: () => void
}) {
  const open = entries.filter((e) => !e.applied).length
  const updated = formatWhen(generatedAt)
  const meta =
    syncState === "syncing"
      ? "불러오는 중…"
      : syncState === "error"
        ? updated
          ? `오프라인 · ${updated} 갱신`
          : "불러오지 못했어요"
        : updated
          ? `${updated} 갱신`
          : ""

  return (
    <main className="screen list-screen">
      <header className="app-header">
        <div>
          <p className="welcome">{greeting()}</p>
          <h1>맞춤 장학금</h1>
        </div>
        <div className="header-actions">
          <button className="icon-button" onClick={onEditProfile} aria-label="내 정보 수정">
            <UserRound size={21} />
          </button>
          {onNotifications && (
            <button className="icon-button" onClick={onNotifications} aria-label="알림 화면 미리보기">
              <Bell size={21} />
              <span className="notification-dot" />
            </button>
          )}
        </div>
      </header>

      <section className="summary-card">
        <div className="summary-icon">
          <Sparkles size={22} />
        </div>
        <div>
          <p>지원 가능한 장학금</p>
          <strong>
            <span>{open}</span>개의 기회를 찾았어요
          </strong>
        </div>
        <div className="summary-orbit" />
      </section>

      <div className="list-meta">
        <h2>마감 임박 순</h2>
        <button className="meta-refresh" onClick={onRefresh} disabled={syncState === "syncing"} aria-label="새로 고침">
          <span>{meta}</span>
          <RefreshCw size={11} className={syncState === "syncing" ? "spin" : ""} />
        </button>
      </div>

      <section className="scholarship-list">
        {entries.map(({ post, match, days, applied }) => (
          <button className="scholarship-card" key={post.id} onClick={() => onSelect(post.id)}>
            <div className="card-top">
              <div className="card-icon">
                <GraduationCap size={20} />
              </div>
              <div className="card-copy">
                <h3>{post.name}</h3>
                <p>{post.organizer}</p>
              </div>
              <ChevronRight className="card-chevron" size={18} />
            </div>
            <div className="card-bottom">
              <div className="card-badges">
                <StatusBadge status={match.verdict} />
                {applied && <span className="badge badge-done">신청 완료</span>}
              </div>
              <div className="award-info">
                {post.amount && <span>{post.amount}</span>}
                <DdayBadge days={days} />
              </div>
            </div>
          </button>
        ))}
        {entries.length === 0 && (
          <div className="empty-card">
            <strong>{hasData ? "지금은 조건에 맞는 장학금이 없어요" : "아직 장학금 목록을 받지 못했어요"}</strong>
            <p>{hasData ? "새 공고가 올라오면 알림으로 알려드릴게요." : "인터넷에 연결된 상태에서 새로 고침을 눌러 주세요."}</p>
          </div>
        )}
      </section>
      {hiddenCount > 0 && <p className="list-footnote">자격 조건이 맞지 않는 {hiddenCount}건은 숨겼어요.</p>}
    </main>
  )
}
