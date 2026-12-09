// 자격 판정 — 폰 안에서만 돈다. 결과는 "충족" | "확인 필요" | "미달".
//
// 원칙: 놓치는 것이 잘못 알리는 것보다 나쁘다.
// 그래서 조건이 "명백히" 안 맞을 때만 미달로 숨기고, 판단할 근거가 모자라면
// 확인 필요로 두어 목록과 알림에 남긴다.

import { SIDO } from "./regions"
import type { MatchResult, Post, Profile } from "./types"

export function evaluate(post: Post, profile: Profile): MatchResult {
  const req = post.requirements ?? ({} as Post["requirements"])
  const fails: string[] = []
  const checks: string[] = []

  // 1. 학년: 목록에 학생 학년이 없으면 미달.
  //    단 "5학년 이상"은 공고가 4학년까지만 적어도 마지막 학년을 뜻할 수 있어 확인 필요로 둔다.
  if (req.grades && req.grades.length > 0) {
    if (!req.grades.includes(profile.grade)) {
      if (profile.grade >= 5 && Math.max(...req.grades) >= 4) {
        checks.push(`대상 학년(${formatGrades(req.grades)})에 5학년 이상이 포함되는지 확인이 필요해요`)
      } else {
        fails.push(`대상 학년이 ${formatGrades(req.grades)}이에요`)
      }
    }
  }

  // 2. 학과: 꼬리("학과/학부/과/전공")와 공백을 떼고 서로 포함 관계면 같은 학과로 본다.
  //    "공과대학", "이공계열"처럼 묶음 이름은 학과 이름만으로 판단할 수 없어 확인 필요.
  const depts = (req.departments ?? []).filter((d) => d && !isAllDepartments(d))
  if (depts.length > 0) {
    const mine = normDept(profile.department)
    if (!mine) {
      checks.push("대상 학과가 정해져 있어요 — 프로필에 학과를 입력하면 판정할 수 있어요")
    } else if (!depts.some((d) => sameDept(normDept(d), mine))) {
      if (depts.some(isDeptGroup)) checks.push(`대상(${depts.join(", ")})에 내 학과가 포함되는지 확인이 필요해요`)
      else fails.push(`대상 학과가 ${depts.join(", ")}이에요`)
    }
  }

  // 3. 재학 상태
  if (req.enrollment) {
    const r = judgeEnrollment(req.enrollment, profile.enrollment)
    if (r === "fail") fails.push(`재학 상태 조건이 "${req.enrollment}"이에요`)
    else if (r === "check") checks.push(`재학 상태 조건 "${req.enrollment}" 확인이 필요해요`)
  }

  // 4. 학점: 공고 만점(4.5·4.3·100 등 어떤 값이든)과 학생 만점이 다르면
  //    "학생 학점 / 학생 만점 × 공고 만점"으로 바꿔 비교한다 (예: 3.8/4.5 → 100점 만점 84.4점).
  if (req.min_gpa != null && req.min_gpa > 0) {
    const scale = gpaScaleOf(req.min_gpa, req.gpa_scale)
    if (scale == null) {
      // 만점이 0·음수이거나 최소 학점이 만점보다 큰 경우: 추출이 잘못됐을 수 있어 미달로 숨기지 않는다
      checks.push(`학점 조건(${req.min_gpa})의 기준을 공고에서 확인해 주세요`)
    } else if (profile.gpa == null) {
      checks.push(`최소 학점 ${req.min_gpa}(${scale} 만점) 조건이 있어요 — 프로필에 학점을 입력하면 판정할 수 있어요`)
    } else if (convertGpa(profile.gpa, profile.gpaScale, scale) + 1e-9 < req.min_gpa) {
      fails.push(`최소 학점이 ${req.min_gpa}(${scale} 만점)이에요`)
    }
  }

  // 5. 소득: 학자금 지원구간이 상한보다 높으면 미달, 학생이 고르지 않았으면 확인 필요.
  if (req.max_income_level != null) {
    if (profile.incomeLevel == null) {
      checks.push(`학자금 지원구간 ${req.max_income_level}구간 이하 조건이 있어요`)
    } else if (profile.incomeLevel > req.max_income_level) {
      fails.push(`학자금 지원구간 ${req.max_income_level}구간 이하만 지원할 수 있어요`)
    }
  }

  // 6. 지역 (지자체 장학금)
  if (req.residence) {
    const r = judgeResidence(req.residence, profile)
    if (r === "fail") fails.push(`지역 조건: ${req.residence}`)
    else if (r === "check") checks.push(`지역 조건 확인 필요: ${req.residence}`)
  }

  // 7. 기계가 비교할 수 없는 조건, 추출 단계에서 의심스러웠던 공고
  if (req.free_text) checks.push(`기타 조건: ${req.free_text}`)
  if (post.status === "확인 필요") {
    const why = post.issues?.length ? post.issues.join(", ") : "공고 내용 일부를 자동으로 읽지 못했어요"
    checks.push(`공고 확인 필요: ${why}`)
  }

  // 8. 하나라도 미달이면 미달, 아니면 확인할 것이 있을 때 확인 필요
  if (fails.length > 0) return { verdict: "미달", reasons: fails }
  if (checks.length > 0) return { verdict: "확인 필요", reasons: checks }
  return { verdict: "충족", reasons: [] }
}

// ---------- 학년 ----------
export function formatGrades(grades: number[]): string {
  const g = [...new Set(grades)].sort((a, b) => a - b)
  const consecutive = g.every((v, i) => i === 0 || v === g[i - 1] + 1)
  if (g.length >= 2 && consecutive) return `${g[0]}~${g[g.length - 1]}학년`
  return `${g.join("·")}학년`
}

// ---------- 학점 ----------
/**
 * 공고의 학점 만점을 정한다. 비교할 수 없으면(애매하면) null → 호출 쪽에서 "확인 필요".
 * - gpa_scale이 있으면 그 값 (4.5, 4.3, 100 등 무엇이든)
 * - 없으면 min_gpa가 5 이하일 때 평점(4.5 만점), 5보다 크면 백분율(100점 만점)로 본다
 */
export function gpaScaleOf(minGpa: number, gpaScale: number | null | undefined): number | null {
  const scale = gpaScale ?? (minGpa <= 5 ? 4.5 : 100)
  if (!Number.isFinite(scale) || scale <= 0 || minGpa > scale) return null
  return scale
}

/** 학생 학점을 공고 만점 기준으로 바꾼다: 학생 학점 / 학생 만점 × 공고 만점 */
export function convertGpa(gpa: number, fromScale: number, toScale: number): number {
  return fromScale === toScale ? gpa : (gpa / fromScale) * toScale
}

// ---------- 학과 ----------
export function normDept(name: string): string {
  return (name ?? "").replace(/\s+/g, "").replace(/(학부|전공|과)$/, "") // "경영학과"→"경영학", "경영학부"→"경영학"
}

function sameDept(a: string, b: string): boolean {
  return a.length > 0 && b.length > 0 && (a.includes(b) || b.includes(a))
}

function isAllDepartments(d: string): boolean {
  return /^(전체|전\s*학과|모든\s*학과|전공\s*무관|제한\s*없음)/.test(d.trim())
}

function isDeptGroup(d: string): boolean {
  return /(대학|계열|단과|분야)$/.test(d.replace(/\s+/g, ""))
}

// ---------- 재학 상태 ----------
// 조건 글이 자유 문장이므로 "명백히 다른 경우"만 미달로 본다.
export function judgeEnrollment(cond: string, mine: Profile["enrollment"]): "ok" | "check" | "fail" {
  const c = cond.replace(/\s+/g, "")
  const excludes = (word: string) => new RegExp(`${word}[^,.·/]*(제외|불가|안됨)`).test(c)
  const saysEnrolled = /재학|등록(생|자)/.test(c) // "정규학기 등록자"도 재학생이다
  const saysLeave = /휴학/.test(c) && !excludes("휴학")
  const saysGrad = /졸업/.test(c) && !excludes("졸업")
  const saysFresh = /신입/.test(c)

  if (mine === "휴학") {
    if (saysLeave) return "ok"
    if (excludes("휴학")) return "fail"
    if (saysEnrolled || saysGrad) return "fail" // 예: 조건 "재학생", 학생 "휴학"
    return "check"
  }
  if (mine === "졸업예정") {
    if (excludes("졸업")) return "fail"
    if (saysGrad || saysEnrolled) return "ok" // 졸업예정자도 마지막 학기 재학생이다
    if (saysLeave) return "fail"
    return "check"
  }
  // 재학
  if (saysEnrolled) return "ok"
  if (saysFresh) return "check" // 신입생 대상: 1학년이면 해당될 수 있다
  if (saysLeave || saysGrad) return "fail" // 휴학생·졸업(예정)자만 대상
  return "check"
}

// ---------- 지역 ----------
type Place = { sido: string; sigungu: string | null }

const HANGUL = /[가-힣]/
const SIDO_SUFFIX = /^(특별자치시|특별자치도|특별시|광역시|도|시)/

/** 조건 글에서 시·도와 시·군·구를 찾는다. 동음 지명(중구·고성군 등)은 같이 적힌 시·도로 좁힌다. */
export function findPlaces(text: string): Place[] {
  let rest = text
  const sidos = new Set<string>()
  // (1) 시·도: 정식 이름 → 짧은 이름 순. 찾은 부분은 지워서 "서울시강남구" 같은 붙여 쓰기도 처리한다.
  for (const s of SIDO) {
    if (rest.includes(s.name)) {
      sidos.add(s.name)
      rest = rest.split(s.name).join(" ")
    }
  }
  for (const s of SIDO) {
    for (const alias of s.aliases) {
      let idx = rest.indexOf(alias)
      while (idx >= 0) {
        const before = rest[idx - 1] ?? ""
        const after = rest.slice(idx + alias.length)
        const suffix = after.match(SIDO_SUFFIX)?.[0] ?? ""
        // "대전 거주", "대전시", "제주도"는 지명, "경남대학교"·"세종대왕"은 지명이 아님
        const ok = !HANGUL.test(before) && (suffix !== "" || !HANGUL.test(after[0] ?? ""))
        if (ok) {
          // "광주시"는 광주광역시일 수도, 경기도 광주시일 수도 있어 시·군·구 검사용으로 남겨 둔다
          const keepForSigungu = alias === "광주" && suffix === "시"
          sidos.add(s.name)
          if (!keepForSigungu) rest = rest.slice(0, idx) + " ".repeat(alias.length + suffix.length) + after.slice(suffix.length)
        }
        idx = rest.indexOf(alias, idx + 1)
      }
    }
  }
  // (2) 시·군·구: 앞 글자가 한글이 아니어야 한다 ("강남구" 안의 "남구"를 잘못 잡지 않게)
  const found: Place[] = []
  const names = new Set(SIDO.flatMap((s) => s.sigungu))
  for (const name of names) {
    let idx = rest.indexOf(name)
    let hit = false
    while (idx >= 0 && !hit) {
      if (!HANGUL.test(rest[idx - 1] ?? "")) hit = true
      idx = rest.indexOf(name, idx + 1)
    }
    if (!hit) continue
    const owners = SIDO.filter((s) => s.sigungu.includes(name)).map((s) => s.name)
    const narrowed = owners.filter((o) => sidos.has(o))
    for (const o of narrowed.length ? narrowed : owners) found.push({ sido: o, sigungu: name })
  }
  // 시·군·구 없이 시·도만 적힌 경우
  for (const s of sidos) {
    if (!found.some((p) => p.sido === s)) found.push({ sido: s, sigungu: null })
  }
  return found
}

export function judgeResidence(cond: string, profile: Profile): "ok" | "check" | "fail" {
  // "대전 외 지역", "○○ 제외"처럼 빼는 조건은 글자 대조로 판단하기 위험하다
  if (/(제외|이외|외\s*지역|타\s*지역)/.test(cond)) return "check"
  const places = findPlaces(cond)
  if (places.length === 0) return "check" // 지명을 못 찾음
  if (!profile.sido) return "check" // 학생이 거주지를 안 넣음

  const sameSido = places.filter((p) => p.sido === profile.sido)
  if (sameSido.length === 0) return "fail" // 지명이 있는데 하나도 안 맞음
  if (sameSido.some((p) => p.sigungu === null)) return "ok" // 시·도 전체가 대상
  if (!profile.sigungu) return "check" // 시·군·구까지 봐야 하는데 학생이 시·도만 넣음
  return sameSido.some((p) => p.sigungu === profile.sigungu) ? "ok" : "fail"
}
