// 자격 판정 규칙 시험 — CLAUDE.md 단계 2 "자격 판정" 1~8번을 그대로 확인한다.
import { describe, expect, it } from "vitest"
import { evaluate, findPlaces, judgeEnrollment, normDept } from "./match"
import { me, post } from "./test-fixtures"
import type { Post, Profile, Requirements } from "./types"

const v = (req: Partial<Requirements>, profile: Partial<Profile> = {}, extra: Partial<Post> = {}) =>
  evaluate(post(req, extra), { ...me, ...profile }).verdict

describe("판정 규칙", () => {
  it("조건이 없으면 충족", () => {
    expect(evaluate(post(), me)).toEqual({ verdict: "충족", reasons: [] })
  })

  it("1. 학년 목록에 학생 학년이 없으면 미달", () => {
    expect(v({ grades: [2, 3, 4] })).toBe("충족")
    expect(v({ grades: [1, 2] })).toBe("미달")
    expect(v({ grades: [3] }, { grade: 4 })).toBe("미달")
    expect(v({ grades: [2, 3, 4] }, { grade: 5 })).toBe("확인 필요") // 5학년 이상은 마지막 학년일 수 있음
    expect(v({ grades: [1, 2] }, { grade: 5 })).toBe("미달")
  })

  it("2. 학과는 공백·학과/학부/과 꼬리를 떼고 서로 포함 관계로 비교", () => {
    expect(normDept(" 컴퓨터 공학과 ")).toBe("컴퓨터공학")
    expect(v({ departments: ["컴퓨터공학부"] })).toBe("충족")
    expect(v({ departments: ["컴퓨터공학"] })).toBe("충족")
    expect(v({ departments: ["공학"] })).toBe("충족") // 포함 관계
    expect(v({ departments: ["간호학과", "유아교육과"] })).toBe("미달")
    expect(v({ departments: ["전체"] })).toBe("충족")
    expect(v({ departments: ["공과대학"] })).toBe("확인 필요") // 묶음 이름은 판단 불가
    expect(v({ departments: ["간호학과"] }, { department: "" })).toBe("확인 필요")
  })

  it("3. 재학 상태가 명백히 다르면 미달, 애매하면 확인 필요", () => {
    expect(v({ enrollment: "재학생" })).toBe("충족")
    expect(v({ enrollment: "재학생" }, { enrollment: "휴학" })).toBe("미달")
    expect(v({ enrollment: "재학생 및 휴학생" }, { enrollment: "휴학" })).toBe("충족")
    expect(v({ enrollment: "재학생(휴학생 제외)" }, { enrollment: "휴학" })).toBe("미달")
    expect(v({ enrollment: "졸업예정자" })).toBe("미달")
    expect(v({ enrollment: "졸업예정자" }, { enrollment: "졸업예정" })).toBe("충족")
    expect(v({ enrollment: "재학생" }, { enrollment: "졸업예정" })).toBe("충족")
    expect(v({ enrollment: "정규학기 등록자" })).toBe("충족")
    expect(v({ enrollment: "신입생" })).toBe("확인 필요")
    expect(judgeEnrollment("만 30세 미만", "재학")).toBe("check")
  })

  it("4. 학점: 없으면 확인 필요, 만점이 다르면 비율 환산, 모자라면 미달", () => {
    expect(v({ min_gpa: 3.5, gpa_scale: 4.5 })).toBe("충족")
    expect(v({ min_gpa: 3.5, gpa_scale: 4.5 }, { gpa: null })).toBe("확인 필요")
    expect(v({ min_gpa: 3.7, gpa_scale: 4.5 })).toBe("미달")
    // 3.4/4.3 = 0.791 ≥ 3.5/4.5 = 0.778 → 충족, 3.3/4.3 = 0.767 → 미달
    expect(v({ min_gpa: 3.5, gpa_scale: 4.5 }, { gpa: 3.4, gpaScale: 4.3 })).toBe("충족")
    expect(v({ min_gpa: 3.5, gpa_scale: 4.5 }, { gpa: 3.3, gpaScale: 4.3 })).toBe("미달")
    expect(v({ min_gpa: 3.6, gpa_scale: 4.5 })).toBe("충족") // 같으면 통과
    expect(v({ min_gpa: 70, gpa_scale: 100 })).toBe("확인 필요") // 백분율은 비교하지 않음
    expect(v({ min_gpa: 60 })).toBe("확인 필요")
  })

  it("5. 소득: 선택 안 했으면 확인 필요, 넘으면 미달", () => {
    expect(v({ max_income_level: 8 })).toBe("충족")
    expect(v({ max_income_level: 8 }, { incomeLevel: null })).toBe("확인 필요")
    expect(v({ max_income_level: 4 })).toBe("미달")
    expect(v({ max_income_level: 5 })).toBe("충족")
  })

  it("6. 지역: 맞으면 통과, 지명이 있는데 안 맞으면 미달, 모르면 확인 필요", () => {
    expect(v({ residence: "본인 또는 부모가 대전 1년 이상 거주" })).toBe("충족")
    expect(v({ residence: "대전광역시 서구 거주자" })).toBe("충족")
    expect(v({ residence: "대전광역시 유성구 거주자" })).toBe("미달")
    expect(v({ residence: "공고일 기준 3년 이상 통영시 거주" })).toBe("미달")
    expect(v({ residence: "공고일 기준 3년 이상 통영시 거주" }, { sido: "경상남도", sigungu: "통영시" })).toBe("충족")
    expect(v({ residence: "통영시 거주" }, { sido: "경상남도", sigungu: "" })).toBe("확인 필요")
    expect(v({ residence: "대전 거주" }, { sido: "", sigungu: "" })).toBe("확인 필요") // 거주지 안 넣음
    expect(v({ residence: "관내 고등학교 졸업자" })).toBe("확인 필요") // 지명 없음
    expect(v({ residence: "대전 외 지역 출신" })).toBe("확인 필요") // 빼는 조건은 판단 보류
  })

  it("6. 지명 찾기: 붙여 쓰기, 동음 지명, 지명이 아닌 단어", () => {
    expect(findPlaces("서울시강남구 거주")).toEqual([{ sido: "서울특별시", sigungu: "강남구" }])
    expect(findPlaces("대전 중구")).toEqual([{ sido: "대전광역시", sigungu: "중구" }])
    expect(findPlaces("경남대학교 재학생")).toEqual([]) // "경남"이 지명이 아님
    expect(findPlaces("강원도 고성군")).toEqual([{ sido: "강원특별자치도", sigungu: "고성군" }])
    expect(findPlaces("고성군 거주").map((p) => p.sido).sort()).toEqual(["강원특별자치도", "경상남도"])
  })

  it("7. 기타 조건이 있거나 공고가 확인 필요면 확인 필요 (이유 포함)", () => {
    const r = evaluate(post({ free_text: "TOEIC 900점 이상" }), me)
    expect(r.verdict).toBe("확인 필요")
    expect(r.reasons[0]).toContain("TOEIC 900점 이상")
    const s = evaluate(post({}, { status: "확인 필요", issues: ["마감일 없음"] }), me)
    expect(s.verdict).toBe("확인 필요")
    expect(s.reasons[0]).toContain("마감일 없음")
  })

  it("8. 미달이 하나라도 있으면 미달, 확인 표시만 있으면 확인 필요", () => {
    expect(v({ grades: [1], free_text: "기타" })).toBe("미달")
    expect(v({ min_gpa: 3.0, max_income_level: 8 }, { gpa: null, incomeLevel: null })).toBe("확인 필요")
  })
})
