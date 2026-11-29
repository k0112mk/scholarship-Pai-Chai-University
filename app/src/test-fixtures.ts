// 시험용 가짜 장학금·프로필
import type { Post, Profile, Requirements } from "./types"

const NONE: Requirements = {
  grades: null,
  min_gpa: null,
  gpa_scale: null,
  max_income_level: null,
  departments: null,
  enrollment: null,
  residence: null,
  free_text: null,
}

export function post(req: Partial<Requirements> = {}, extra: Partial<Post> = {}): Post {
  return {
    id: "a1b2c3d4e5",
    updated_at: "2026-11-28T18:05:00+09:00",
    deleted: false,
    status: "정상",
    issues: [],
    name: "교내장학금",
    organizer: "배재대학교",
    apply_start: "2026-12-01",
    apply_end: "2026-12-28",
    apply_url: null,
    source_url: "https://www.pcu.ac.kr/kor/article/scholarship/1",
    source: "pcu",
    post_title: "공지",
    posted_at: "2026-11-27",
    amount: "100만원",
    documents: [],
    requirements: { ...NONE, ...req },
    ...extra,
  }
}

export const me: Profile = {
  grade: 3,
  department: "컴퓨터공학과",
  gpa: 3.6,
  gpaScale: 4.5,
  incomeLevel: 5,
  enrollment: "재학",
  sido: "대전광역시",
  sigungu: "서구",
}
