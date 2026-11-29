// 웹 미리보기 전용: 폰 잠금화면에 알림이 어떻게 뜨는지 실제 목록으로 보여 준다.
// 폰 앱에서는 이 화면을 쓰지 않는다 (진짜 알림이 뜬다).
import { CalendarDays, GraduationCap, LockKeyhole, X } from "lucide-react"
import { REMINDER_DAYS, ddayLabel, type Entry } from "../core"

const WEEK = ["일", "월", "화", "수", "목", "금", "토"]

export function LockScreen({
  entries,
  onOpen,
  onClose,
}: {
  entries: Entry[]
  onOpen: (postId: string | null) => void
  onClose: () => void
}) {
  const now = new Date()
  const open = entries.filter((e) => !e.applied)
  const fresh = open[0]
  const due = open.find((e) => e !== fresh && e.days != null && e.days >= 1) ?? null
  // 실제 리마인더는 D-7·D-3·D-1 오전 9시에만 온다 → 다음에 올 리마인더를 보여 준다
  const nextN = due ? REMINDER_DAYS.find((n) => n <= (due.days as number)) ?? 1 : 1
  const nextDate = due ? new Date(now.getTime() + ((due.days as number) - nextN) * 86_400_000) : now

  return (
    <main className="screen lock-screen">
      <div className="lock-glow lock-glow-one" />
      <div className="lock-glow lock-glow-two" />
      <button className="lock-close" onClick={onClose} aria-label="알림 화면 닫기">
        <X size={18} />
      </button>
      <div className="lock-date">
        {now.getMonth() + 1}월 {now.getDate()}일 {WEEK[now.getDay()]}요일
      </div>
      <div className="lock-time">
        {now.getHours()}:{String(now.getMinutes()).padStart(2, "0")}
      </div>
      <div className="lock-status">
        <LockKeyhole size={15} />
      </div>

      <section className="notifications">
        {fresh && (
          <button className="notification-card" onClick={() => onOpen(fresh.post.id)}>
            <div className="notification-head">
              <span className="notification-app-icon">
                <GraduationCap size={16} />
              </span>
              <strong>장학알림</strong>
              <span>지금</span>
            </div>
            <h2>새 장학금: {fresh.post.name}</h2>
            <p>
              {fresh.match.verdict} · {fresh.days == null ? "마감일 확인 필요" : `마감 ${ddayLabel(fresh.days)}`}
            </p>
          </button>
        )}
        {due && (
          <button className="notification-card" onClick={() => onOpen(due.post.id)}>
            <div className="notification-head">
              <span className="notification-app-icon warm">
                <CalendarDays size={16} />
              </span>
              <strong>장학알림</strong>
              <span>
                {nextDate.getMonth() + 1}월 {nextDate.getDate()}일 오전 9:00
              </span>
            </div>
            <h2>
              마감 D-{nextN}: {due.post.name}
            </h2>
            <p>아직 신청 완료로 표시되지 않았어요.</p>
          </button>
        )}
        {!fresh && (
          <button className="notification-card" onClick={() => onOpen(null)}>
            <div className="notification-head">
              <span className="notification-app-icon">
                <GraduationCap size={16} />
              </span>
              <strong>장학알림</strong>
            </div>
            <h2>지금은 알릴 장학금이 없어요</h2>
            <p>새 공고가 올라오면 이렇게 알려드려요.</p>
          </button>
        )}
      </section>
      <div className="home-indicator" />
    </main>
  )
}
