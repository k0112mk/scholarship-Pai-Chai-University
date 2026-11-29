// Gemini가 채울 장학금 양식 (JSON 스키마).
// crawler/scholarship_crawler/schema.py의 Extraction.model_json_schema() 결과를 그대로 옮겼다.
// 양식을 바꾸면 두 곳을 함께 고친다.
const String kExtractionSchema = r'''
{
 "$defs": {
  "Requirements": {
   "properties": {
    "grades": {
     "anyOf": [
      {
       "items": {
        "type": "integer"
       },
       "type": "array"
      },
      {
       "type": "null"
      }
     ],
     "default": null,
     "description": "지원 가능한 학년 목록. 예: 2학년 이상 → [2,3,4]. 제한이 없으면 null",
     "title": "Grades"
    },
    "min_gpa": {
     "anyOf": [
      {
       "type": "number"
      },
      {
       "type": "null"
      }
     ],
     "default": null,
     "description": "최소 성적(평점). 예: 3.5. 조건이 없으면 null",
     "title": "Min Gpa"
    },
    "gpa_scale": {
     "anyOf": [
      {
       "type": "number"
      },
      {
       "type": "null"
      }
     ],
     "default": null,
     "description": "성적 만점 기준. 4.5 또는 4.3. 모르면 null",
     "title": "Gpa Scale"
    },
    "max_income_level": {
     "anyOf": [
      {
       "type": "integer"
      },
      {
       "type": "null"
      }
     ],
     "default": null,
     "description": "학자금 지원구간(소득분위) 상한. 예: 8구간 이하 → 8. 조건이 없으면 null",
     "title": "Max Income Level"
    },
    "departments": {
     "anyOf": [
      {
       "items": {
        "type": "string"
       },
       "type": "array"
      },
      {
       "type": "null"
      }
     ],
     "default": null,
     "description": "대상 학과·계열 목록. 전체 대상이면 null",
     "title": "Departments"
    },
    "enrollment": {
     "anyOf": [
      {
       "type": "string"
      },
      {
       "type": "null"
      }
     ],
     "default": null,
     "description": "재학 상태 조건. 예: 재학생, 휴학생 포함, 신입생. 없으면 null",
     "title": "Enrollment"
    },
    "residence": {
     "anyOf": [
      {
       "type": "string"
      },
      {
       "type": "null"
      }
     ],
     "default": null,
     "description": "거주지·지역 조건 원문 요약. 예: 본인 또는 부모가 대전 1년 이상 거주. 없으면 null",
     "title": "Residence"
    },
    "free_text": {
     "anyOf": [
      {
       "type": "string"
      },
      {
       "type": "null"
      }
     ],
     "default": null,
     "description": "위 칸에 담지 못한 다른 자격 조건을 원문대로 짧게. 없으면 null",
     "title": "Free Text"
    }
   },
   "title": "Requirements",
   "type": "object"
  },
  "Scholarship": {
   "properties": {
    "name": {
     "description": "장학금 이름",
     "title": "Name",
     "type": "string"
    },
    "organizer": {
     "description": "주최·지급 기관. 예: 한국장학재단, 배재대학교, 통영시",
     "title": "Organizer",
     "type": "string"
    },
    "apply_start": {
     "anyOf": [
      {
       "type": "string"
      },
      {
       "type": "null"
      }
     ],
     "default": null,
     "description": "학생 신청 시작일 YYYY-MM-DD. 없으면 null",
     "title": "Apply Start"
    },
    "apply_end": {
     "anyOf": [
      {
       "type": "string"
      },
      {
       "type": "null"
      }
     ],
     "default": null,
     "description": "학생이 신청·서류 제출을 끝내야 하는 마감일 YYYY-MM-DD. 원문에 없으면 null",
     "title": "Apply End"
    },
    "apply_url": {
     "anyOf": [
      {
       "type": "string"
      },
      {
       "type": "null"
      }
     ],
     "default": null,
     "description": "신청하는 사이트 주소. 원문에 없으면 null",
     "title": "Apply Url"
    },
    "amount": {
     "anyOf": [
      {
       "type": "string"
      },
      {
       "type": "null"
      }
     ],
     "default": null,
     "description": "지원 금액 원문 요약. 예: 1인 150만원, 등록금 전액",
     "title": "Amount"
    },
    "documents": {
     "description": "제출 서류 이름 목록",
     "items": {
      "type": "string"
     },
     "title": "Documents",
     "type": "array"
    },
    "requirements": {
     "$ref": "#/$defs/Requirements"
    },
    "evidence": {
     "anyOf": [
      {
       "type": "string"
      },
      {
       "type": "null"
      }
     ],
     "default": null,
     "description": "마감일이 적힌 원문 문장을 고치지 말고 그대로 옮긴 것",
     "title": "Evidence"
    },
    "confidence": {
     "description": "이 항목을 정확히 뽑았다고 보는 확신도 0~1",
     "title": "Confidence",
     "type": "number"
    }
   },
   "required": [
    "name",
    "organizer",
    "confidence"
   ],
   "title": "Scholarship",
   "type": "object"
  }
 },
 "properties": {
  "is_application_notice": {
   "description": "학생이 새로 신청할 수 있는 장학금 공고면 true. 출근부 제출, 선발 결과 발표, 일반 안내면 false",
   "title": "Is Application Notice",
   "type": "boolean"
  },
  "scholarships": {
   "description": "공지에 담긴 장학금들. 신청 공고가 아니면 빈 목록",
   "items": {
    "$ref": "#/$defs/Scholarship"
   },
   "title": "Scholarships",
   "type": "array"
  }
 },
 "required": [
  "is_application_notice"
 ],
 "title": "Extraction",
 "type": "object"
}
''';
