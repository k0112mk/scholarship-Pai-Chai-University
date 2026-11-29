import { useState } from "react"
import { ArrowLeft, Bell, ChevronDown, ChevronRight, GraduationCap, ShieldCheck } from "lucide-react"
import { SIDO, sigunguOf } from "../regions"
import type { Enrollment, Profile } from "../types"

type Form = {
  grade: string
  department: string
  gpa: string
  gpaScale: string
  income: string
  enrollment: Enrollment
  sido: string
  sigungu: string
}

function toForm(p: Profile | null): Form {
  return {
    grade: String(p?.grade ?? 1),
    department: p?.department ?? "",
    gpa: p?.gpa != null ? String(p.gpa) : "",
    gpaScale: String(p?.gpaScale ?? 4.5),
    income: p?.incomeLevel != null ? String(p.incomeLevel) : "",
    enrollment: p?.enrollment ?? "재학",
    sido: p?.sido ?? "",
    sigungu: p?.sigungu ?? "",
  }
}

export function ProfileScreen({
  initial,
  onSave,
  onBack,
  onNotifications,
}: {
  initial: Profile | null
  onSave: (profile: Profile) => void
  onBack?: () => void
  /** 웹 미리보기에서만: 잠금화면 알림 미리보기 */
  onNotifications?: () => void
}) {
  const [form, setForm] = useState<Form>(() => toForm(initial))
  const [error, setError] = useState("")
  const editing = initial != null

  const update = (key: keyof Form, value: string) =>
    setForm((cur) => ({ ...cur, [key]: value, ...(key === "sido" ? { sigungu: "" } : {}) }))

  const handleSave = () => {
    const scale = form.gpaScale === "4.3" ? 4.3 : 4.5
    let gpa: number | null = null
    if (form.gpa.trim()) {
      gpa = Number(form.gpa.trim())
      if (!Number.isFinite(gpa) || gpa < 0 || gpa > scale) {
        setError(`학점은 0 ~ ${scale} 사이 숫자로 입력해 주세요.`)
        return
      }
    }
    setError("")
    onSave({
      grade: Number(form.grade),
      department: form.department.trim(),
      gpa,
      gpaScale: scale,
      incomeLevel: form.income === "" ? null : Number(form.income),
      enrollment: form.enrollment,
      sido: form.sido,
      sigungu: form.sigungu,
    })
  }

  const sigungu = sigunguOf(form.sido)

  return (
    <main className="screen profile-screen">
      <header className="profile-header">
        {editing && onBack ? (
          <button className="icon-button" onClick={onBack} aria-label="목록으로 돌아가기">
            <ArrowLeft size={21} />
          </button>
        ) : (
          <div className="brand-mark">
            <GraduationCap size={22} />
          </div>
        )}
        {onNotifications && (
          <button className="icon-button" onClick={onNotifications} aria-label="알림 화면 미리보기">
            <Bell size={21} />
            <span className="notification-dot" />
          </button>
        )}
      </header>

      <section className="intro">
        <p className="eyebrow">{editing ? "내 정보 수정" : "나만의 장학금 도우미"}</p>
        <h1>
          놓치기 아까운 장학금,
          <br />
          <span>딱 맞는 것만 알려드려요.</span>
        </h1>
        <p>몇 가지 정보만 입력하면 지원 가능한 장학금을 마감 전에 찾아드릴게요.</p>
      </section>

      <section className="form-card" aria-label="학생 정보">
        <div className="split-fields">
          <div className="form-row">
            <label htmlFor="grade">학년</label>
            <div className="select-wrap">
              <select id="grade" value={form.grade} onChange={(e) => update("grade", e.target.value)}>
                <option value="1">1학년</option>
                <option value="2">2학년</option>
                <option value="3">3학년</option>
                <option value="4">4학년</option>
                <option value="5">5학년 이상</option>
              </select>
              <ChevronDown size={17} />
            </div>
          </div>
          <div className="form-row">
            <label htmlFor="major">학과</label>
            <input
              id="major"
              value={form.department}
              placeholder="예: 경영학과"
              onChange={(e) => update("department", e.target.value)}
            />
          </div>
        </div>
        <div className="split-fields">
          <div className="form-row">
            <label htmlFor="score">
              직전 학기 학점 <span>선택</span>
            </label>
            <input
              id="score"
              inputMode="decimal"
              value={form.gpa}
              placeholder="예: 3.6"
              onChange={(e) => update("gpa", e.target.value)}
            />
          </div>
          <div className="form-row">
            <label htmlFor="scale">만점</label>
            <div className="select-wrap">
              <select id="scale" value={form.gpaScale} onChange={(e) => update("gpaScale", e.target.value)}>
                <option value="4.5">4.5 만점</option>
                <option value="4.3">4.3 만점</option>
              </select>
              <ChevronDown size={17} />
            </div>
          </div>
        </div>
        <div className="form-row">
          <label htmlFor="income">
            학자금 지원구간 <span>선택</span>
          </label>
          <div className="select-wrap">
            <select id="income" value={form.income} onChange={(e) => update("income", e.target.value)}>
              <option value="">선택 안 함</option>
              {Array.from({ length: 11 }, (_, i) => (
                <option key={i} value={String(i)}>
                  {i}구간
                </option>
              ))}
            </select>
            <ChevronDown size={17} />
          </div>
        </div>
        <div className="form-row">
          <label htmlFor="enrollment">재학 상태</label>
          <div className="segmented" id="enrollment">
            {(["재학", "휴학", "졸업예정"] as Enrollment[]).map((value) => (
              <button
                key={value}
                type="button"
                className={form.enrollment === value ? "active" : ""}
                onClick={() => update("enrollment", value)}
              >
                {value}
              </button>
            ))}
          </div>
        </div>
        <div className="split-fields">
          <div className="form-row">
            <label htmlFor="sido">
              거주지 <span>선택</span>
            </label>
            <div className="select-wrap">
              <select id="sido" value={form.sido} onChange={(e) => update("sido", e.target.value)}>
                <option value="">시·도</option>
                {SIDO.map((s) => (
                  <option key={s.name} value={s.name}>
                    {s.name}
                  </option>
                ))}
              </select>
              <ChevronDown size={17} />
            </div>
          </div>
          <div className="form-row">
            <label htmlFor="sigungu">
              시·군·구 <span>선택</span>
            </label>
            <div className="select-wrap">
              <select
                id="sigungu"
                value={form.sigungu}
                disabled={sigungu.length === 0}
                onChange={(e) => update("sigungu", e.target.value)}
              >
                <option value="">{sigungu.length ? "시·군·구" : "-"}</option>
                {sigungu.map((g) => (
                  <option key={g} value={g}>
                    {g}
                  </option>
                ))}
              </select>
              <ChevronDown size={17} />
            </div>
          </div>
        </div>
        <p className="form-hint">지역 장학금(시·군·구 장학회 등)을 판정할 때만 써요.</p>
      </section>

      {error && <p className="form-error">{error}</p>}
      <div className="privacy-note">
        <ShieldCheck size={17} />
        입력한 정보는 이 기기에만 안전하게 저장돼요.
      </div>
      <button className="primary-button" onClick={handleSave}>
        {editing ? "저장하기" : "내 장학금 찾아보기"}
        <ChevronRight size={19} />
      </button>
    </main>
  )
}
