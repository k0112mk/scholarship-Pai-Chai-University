"""LLM이 채울 장학금 정보 양식 (RFC-004 추출 칸). Gemini에 JSON 스키마로 그대로 넘긴다."""  # 파일 설명

from __future__ import annotations                          # 3.9에서도 "str | None" 같은 타입 표기를 쓸 수 있게 함

from typing import List, Optional                           # 스키마 생성기가 확실히 읽도록 typing 표기 사용
from pydantic import BaseModel, Field                       # 데이터 모양 정의 + JSON 스키마 자동 생성


class Requirements(BaseModel):                              # 자격 요건을 비교 가능한 칸으로 나눈 것 (RFC-007 판정자가 사용)
    grades: Optional[List[int]] = Field(None, description="지원 가능한 학년 목록. 예: 2학년 이상 → [2,3,4]. 제한이 없으면 null")  # 학년
    min_gpa: Optional[float] = Field(None, description="최소 성적(평점). 예: 3.5. 조건이 없으면 null")  # 최소 학점
    gpa_scale: Optional[float] = Field(None, description="성적 만점 기준. 4.5, 4.3, 백분율이면 100. 모르면 null")  # 학점 만점 (4.5/4.3)
    max_income_level: Optional[int] = Field(None, description="학자금 지원구간(소득분위) 상한. 예: 8구간 이하 → 8. 조건이 없으면 null")  # 소득분위 상한
    departments: Optional[List[str]] = Field(None, description="대상 학과·계열 목록. 전체 대상이면 null")  # 대상 학과
    enrollment: Optional[str] = Field(None, description="재학 상태 조건. 예: 재학생, 휴학생 포함, 신입생. 없으면 null")  # 재학 상태
    residence: Optional[str] = Field(None, description="거주지·지역 조건 원문 요약. 예: 본인 또는 부모가 대전 1년 이상 거주. 없으면 null")  # 지역 조건 (지자체 장학금)
    free_text: Optional[str] = Field(None, description="위 칸에 담지 못한 다른 자격 조건을 원문대로 짧게. 없으면 null")  # 기계가 비교 못 하는 조건


class Scholarship(BaseModel):                               # 공지 안의 장학금 하나
    name: str = Field(description="장학금 이름")             # 장학금 이름 (필수)
    organizer: str = Field(description="주최·지급 기관. 예: 한국장학재단, 배재대학교, 통영시")  # 주최 기관 (필수)
    apply_start: Optional[str] = Field(None, description="학생 신청 시작일 YYYY-MM-DD. 없으면 null")  # 신청 시작일
    apply_end: Optional[str] = Field(None, description="학생이 신청·서류 제출을 끝내야 하는 마감일 YYYY-MM-DD. 원문에 없으면 null")  # 마감일 (알림 기준)
    apply_url: Optional[str] = Field(None, description="신청하는 사이트 주소만 (예: https://www.kosaf.go.kr). 원문에 없으면 null")  # 신청 사이트
    amount: Optional[str] = Field(None, description="지원 금액 원문 요약. 예: 1인 150만원, 등록금 전액")  # 지원 금액
    documents: List[str] = Field(default_factory=list, description="제출 서류 이름 목록")  # 제출 서류
    requirements: Requirements = Field(default_factory=Requirements)  # 자격 요건 묶음
    evidence: Optional[str] = Field(None, description="마감일이 적힌 원문 문장을 고치지 말고 그대로 옮긴 것")  # 마감일 근거 (검증용)
    confidence: float = Field(description="이 항목을 정확히 뽑았다고 보는 확신도 0~1")  # LLM 자기 확신도


class Extraction(BaseModel):                                # 공지 하나에 대한 추출 결과 전체
    is_application_notice: bool = Field(description="학생이 새로 신청할 수 있는 장학금 공고면 true. 출근부 제출, 선발 결과 발표, 일반 안내면 false")  # 신청 공고 여부
    scholarships: List[Scholarship] = Field(default_factory=list, description="공지에 담긴 장학금들. 신청 공고가 아니면 빈 목록")  # 장학금 목록
