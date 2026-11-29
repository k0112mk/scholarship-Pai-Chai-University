// posts.json 형식 (crawler/scholarship_crawler/build.py가 만든다)

export type Requirements = {
  grades: number[] | null
  min_gpa: number | null
  gpa_scale: number | null
  max_income_level: number | null
  departments: string[] | null
  enrollment: string | null
  residence: string | null
  free_text: string | null
}

export type Post = {
  id: string
  updated_at: string
  deleted: boolean
  status: "정상" | "확인 필요"
  issues: string[]
  name: string
  organizer: string
  apply_start: string | null
  apply_end: string | null
  apply_url: string | null
  source_url: string
  source: string
  post_title: string
  posted_at: string | null
  amount: string | null
  documents: string[]
  requirements: Requirements
}

export type PostsFile = {
  version: number
  generated_at: string
  posts: Post[]
}

// 학생 프로필 — 이 기기 저장소에만 둔다 (서버·분석 도구로 보내지 않음)
export type Enrollment = "재학" | "휴학" | "졸업예정"

export type Profile = {
  grade: number // 1~4, 5는 "5학년 이상"
  department: string
  gpa: number | null
  gpaScale: 4.5 | 4.3
  incomeLevel: number | null // 학자금 지원구간 0~10, null = 선택 안 함
  enrollment: Enrollment
  sido: string // 시·도 정식 이름, "" = 선택 안 함
  sigungu: string // 시·군·구 이름, "" = 선택 안 함
}

export type Verdict = "충족" | "확인 필요" | "미달"

export type MatchResult = {
  verdict: Verdict
  /** 확인 필요·미달인 이유 (상세 화면 자격 카드에 그대로 보여 준다) */
  reasons: string[]
}
