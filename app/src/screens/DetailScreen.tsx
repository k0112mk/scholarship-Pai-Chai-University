import { ArrowLeft, Bell, BellOff, Check, ExternalLink, GraduationCap, Info } from "lucide-react"
import type { Entry } from "../core"
import { formatGrades } from "../match"
import type { Post } from "../types"
import { DdayBadge, StatusBadge, formatDay } from "./components"

function period(p: Post): string {
  const s = formatDay(p.apply_start)
  const e = formatDay(p.apply_end)
  if (s && e) return `${s} ~ ${s.slice(0, 4) === e.slice(0, 4) ? e.slice(5) : e}`
  if (e) return `~ ${e}`
  return "공고에서 확인해 주세요"
}

function rows(p: Post): [string, string][] {
  const r = p.requirements
  const out: [string, string][] = [
    ["신청 기간", period(p)],
    ["대상 학년", r.grades?.length ? formatGrades(r.grades) : "제한 없음"],
    ["최소 학점", r.min_gpa != null ? `${r.min_gpa} 이상${r.gpa_scale ? ` (${r.gpa_scale} 만점)` : ""}` : "제한 없음"],
    ["소득 기준", r.max_income_level != null ? `학자금 지원구간 ${r.max_income_level}구간 이하` : "제한 없음"],
  ]
  if (r.departments?.length) out.push(["대상 학과", r.departments.join(", ")])
  if (r.enrollment) out.push(["재학 상태", r.enrollment])
  out.push(["지역 조건", r.residence || "제한 없음"])
  if (r.free_text) out.push(["기타 조건", r.free_text])
  out.push(["지원 금액", p.amount || "공고에서 확인해 주세요"])
  out.push(["제출 서류", p.documents.length ? p.documents.join(", ") : "공고에서 확인해 주세요"])
  return out
}

export function DetailScreen({
  entry,
  onBack,
  onApply,
  onOpenSource,
  onToggleDone,
}: {
  entry: Entry
  onBack: () => void
  onApply: () => void
  onOpenSource: () => void
  onToggleDone: () => void
}) {
  const { post, match, days, applied } = entry
  const ok = match.verdict === "충족"
  const reminding = !applied && !!post.apply_end && days != null && days >= 1

  return (
    <main className="screen detail-screen">
      <header className="center-header">
        <button className="icon-button plain" onClick={onBack} aria-label="목록으로 돌아가기">
          <ArrowLeft size={22} />
        </button>
        <strong>장학금 상세</strong>
        <span className="icon-button plain" aria-label={reminding ? "마감 알림 예약됨" : "마감 알림 없음"}>
          {reminding ? <Bell size={20} /> : <BellOff size={20} color="#b8bdc6" />}
        </span>
      </header>

      <section className="detail-hero">
        <div className="detail-logo">
          <GraduationCap size={26} />
        </div>
        <p>{post.organizer}</p>
        <h1>{post.name}</h1>
        <div className="detail-badges">
          <StatusBadge status={match.verdict} />
          <DdayBadge days={days} />
          {applied && <span className="badge badge-done">신청 완료</span>}
        </div>
      </section>

      <section className={`eligibility-card ${ok ? "" : "is-check"}`}>
        <div className="eligibility-check">{ok ? <Check size={19} strokeWidth={3} /> : <Info size={19} strokeWidth={2.5} />}</div>
        <div>
          <strong>{ok ? "지원 자격을 모두 충족해요" : "몇 가지 조건은 직접 확인해 주세요"}</strong>
          {ok ? (
            <p>입력한 내 정보와 공고 조건을 비교했어요.</p>
          ) : (
            <ul>
              {match.reasons.map((r) => (
                <li key={r}>{r}</li>
              ))}
            </ul>
          )}
        </div>
      </section>

      <section className="info-section">
        <h2>공고 정보</h2>
        <div className="info-card">
          {rows(post).map(([label, value]) => (
            <div className="info-row" key={label}>
              <span>{label}</span>
              <strong>{value}</strong>
            </div>
          ))}
          <div className="info-row">
            <span>원문 공지</span>
            <button className="link-button" onClick={onOpenSource}>
              {post.post_title || "공지 열기"}
              <ExternalLink size={12} />
            </button>
          </div>
        </div>
        <p className="source-note">자동으로 정리한 내용이라 틀릴 수 있어요. 신청 전에 원문 공지를 꼭 확인해 주세요.</p>
      </section>

      <div className="detail-actions">
        <button className="primary-button" onClick={onApply}>
          {post.apply_url ? "신청 사이트로 이동" : "원문 공지에서 신청하기"}
          <ExternalLink size={18} />
        </button>
        <button className={`secondary-button ${applied ? "completed" : ""}`} onClick={onToggleDone}>
          {applied ? (
            <>
              <Check size={18} /> 신청 완료 (다시 누르면 해제)
            </>
          ) : (
            "신청 완료로 표시"
          )}
        </button>
      </div>
    </main>
  )
}
