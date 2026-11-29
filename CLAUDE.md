# 장학알림 — Claude Code 작업 지시서

이 저장소를 **실제로 쓸 수 있는 안드로이드 앱**과 **매일 자동으로 갱신되는 장학금 데이터**로 완성한다.
사용자는 동작 원리보다 결과물(설치 가능한 APK, 자동 갱신되는 데이터)을 원한다.
아래 단계를 순서대로 진행하고, 단계마다 "완료 기준"을 직접 실행해 확인한 뒤 다음으로 넘어간다.
막히면 멈추지 말고 가장 합리적인 쪽을 골라 진행하며, 고른 내용을 `DECISIONS.md`에 한 줄씩 남긴다.

---

## 1. 무엇을 만드는가

배재대학교 학생에게 자격이 맞는 장학금을 **마감 전에** 알려 주는 앱.

- 사용자 스토리
  1. 장학금 정보를 가능한 한 빨리 얻고 싶다 (서류 준비 시간 확보).
  2. 장학금 정보를 알림으로 받고 싶다 (기관마다 요건·기한·사이트가 달라 직접 찾기 어렵다).
  3. 한눈에 확인하고, 원하는 것이 있으면 바로 신청 사이트로 가고 싶다.
- 핵심 설계 (바꾸지 말 것)
  - **서버는 공고 수집·추출만** 한다. 모든 학생에게 같은 `posts.json` 하나를 배포한다.
  - **자격 판정과 알림은 폰 안에서만** 한다. 학년·학점·소득분위 같은 개인정보는 폰 밖으로 나가지 않는다 (서버 전송, 분석 도구 전송 모두 금지).
  - 새 공고 반영은 **최대 하루 지연까지 허용**한다. 푸시 서버(FCM)는 쓰지 않는다.
  - 판정이 애매하면 "미달"이 아니라 **"확인 필요"**로 두고 알림 대상에 포함한다. 놓치는 것이 잘못 알리는 것보다 나쁘다.

## 2. 최종 산출물 (완료의 정의)

1. `app/android/app/build/outputs/apk/debug/app-debug.apk` — 폰에 설치해 실제 배재대 장학 공고를 보고 알림을 받을 수 있는 APK
2. `python -m scholarship_crawler.pipeline` 한 줄로 수집 → 추출 → `posts.json` 생성까지 끝나는 데이터 파이프라인
3. GitHub Actions가 하루 4번 파이프라인을 돌려 `posts.json`을 공개 주소에 올리는 워크플로
4. `npm run dev`로 브라우저에서 같은 앱을 확인할 수 있는 웹 미리보기
5. 루트 `README.md`: 설치·실행·APK 빌드·키 설정 방법 (한국어)

## 3. 저장소 구조 (목표)

```
scholarship-alarm/
├── CLAUDE.md                 ← 이 파일
├── DECISIONS.md              ← 작업 중 내린 결정 기록 (새로 만든다)
├── README.md                 ← 사용자용 안내 (새로 만든다)
├── crawler/                  ← Python 수집·추출 파이프라인 (이미 동작함)
│   ├── scholarship_crawler/
│   │   ├── run.py            수집기 (완성)
│   │   ├── extract.py        Gemini 추출기 (완성)
│   │   ├── build.py          ★ posts.json 생성기 (새로 만든다)
│   │   └── pipeline.py       ★ 수집→추출→생성 한 번에 (새로 만든다)
│   └── tests/
├── app/                      ← Figma Make에서 내보낸 React 프로토타입 (디자인 기준)
│   └── src/App.tsx, src/index.css …
└── .github/workflows/data.yml ← ★ 자동 갱신 워크플로 (새로 만든다)
```

## 4. 이미 있는 것과 주의점

### crawler/ (Python, 동작 확인 완료)
- `python -m scholarship_crawler.run` : 배재대 장학공지(`https://www.pcu.ac.kr/kor/article/scholarship`)에서 새 글을 찾아 `data/raw/pcu/<글ID>/`에 `meta.json`과 첨부 원본을 저장한다. 처리 기록은 `data/state/seen.json`.
- `python -m scholarship_crawler.extract` : 수집 결과를 Gemini(구조화 출력)로 읽어 `data/extracted/pcu/<글ID>.json`에 저장한다. 공지 하나에 장학금이 여러 개일 수 있고, 각 장학금에 `status`("정상"/"확인 필요")와 `issues`가 붙는다. 키는 `GEMINI_API_KEY`, 모델은 `GEMINI_MODEL` 환경 변수(기본 `gemini-3.1-flash-lite`, `--list-models`로 확인).
- 사이트 구조에 맞춰 이미 고친 부분이므로 **파서(`sources/pcu.py`)는 시험 없이 바꾸지 않는다**: 목록은 `div.notice_list li`, 글 ID는 `onclick="article.view('ID')"`, 상세 본문은 `li.content div.contents`, 첨부 링크는 `href`가 두 번 들어 있어 `on_duplicate_attribute="ignore"`로 읽는다, 첨부 다운로드는 브라우저형 User-Agent와 `Referer`가 필요하다.
- **사용자 PC는 Python 3.9**다. 새 Python 파일 맨 위에 `from __future__ import annotations`를 넣고, 3.10+ 전용 문법(match 문, `X | Y`를 실행 시점에 평가하는 코드 등)을 쓰지 않는다.
- 요청 간격 2초, robots.txt 허용 범위 준수(현재 전체 허용)는 유지한다.

### app/ (Figma Make 내보내기, React 19 + Vite 8 + Tailwind v4 + lucide-react)
- 화면 5개: 프로필 입력, 맞춤 목록, 상세, 신청 사이트(가짜), 잠금화면 알림(가짜). 데이터는 `App.tsx` 안 하드코딩 배열.
- **디자인(색, 카드, 배지, 레이아웃, 문구 톤)은 최대한 유지**하고 데이터·동작만 실제로 바꾼다.
- 알려진 문제
  - `src/App.tsx` 88줄 `{ days: number label: string }` → `;` 누락으로 타입 오류. 고친다.
  - `vite.config.ts`가 `.figma/make/site.json`과 Figma 전용 플러그인들을 쓴다. Figma 밖에서도 빌드되도록 **React·Tailwind 플러그인과 `@` 별칭만 남기고** 정리한다 (포트 고정 `strictPort` 제거).
  - `app/CLAUDE.md`, `app/AGENTS.md`는 "개발 서버가 이미 떠 있다"는 Figma Make 전용 안내라 틀리다. **삭제**한다.
  - `src/index.css`가 Google Fonts를 네트워크로 불러온다. 앱이 오프라인에서도 글꼴이 깨지지 않도록 `@fontsource/noto-sans-kr` 등으로 번들한다.
  - 패키지 매니저는 `.mise.toml` 기준 pnpm이지만, 사용자 환경에 없으면 npm으로 해도 된다 (결정 기록).

---

## 5. 작업 단계

### 단계 0. 정리
- 루트에 `git init`(이미 있으면 생략), `.gitignore`에 `node_modules`, `.venv`, `data/raw/`, `app/android/app/build/`, `.env` 추가.
- 위 "알려진 문제"를 고친다.
- **완료 기준**: `cd app && npm install && npm run build` 성공, `cd crawler && python -m pytest -q` 전부 통과.

### 단계 1. posts.json 생성기 (`crawler/scholarship_crawler/build.py`)
`data/extracted/*/*.json`을 모아 앱이 받을 파일 하나로 만든다.

- 출력: `data/public/posts.json` (+ 개발용으로 `app/public/posts.json`에 복사)
- 형식
  ```json
  {
    "version": 1,
    "generated_at": "2026-11-28T18:05:00+09:00",
    "posts": [
      {
        "id": "a1b2c3d4e5",
        "updated_at": "…",
        "deleted": false,
        "status": "정상",
        "issues": [],
        "name": "…", "organizer": "…",
        "apply_start": "2026-12-01", "apply_end": "2026-12-28",
        "apply_url": null, "source_url": "https://www.pcu.ac.kr/…",
        "source": "pcu", "post_title": "…", "posted_at": "2026-11-27",
        "amount": "…", "documents": ["…"],
        "requirements": { "grades": [2,3,4], "min_gpa": 3.5, "gpa_scale": 4.5, "max_income_level": 8,
                          "departments": null, "enrollment": "재학생", "residence": null, "free_text": null }
      }
    ]
  }
  ```
- 규칙
  - `is_application_notice=false`인 공지는 넣지 않는다.
  - `id` = `sha1(source_url + "|" + name)` 앞 10자리. 내용이 바뀌어도 같은 장학금이면 같은 id (알림 예약·신청 기록이 여기에 걸린다).
  - 이름·주최·마감일이 같은 항목은 하나로 합친다 (본부·학과 중복 게시 대비).
  - 직전 `posts.json`과 비교해 내용이 바뀐 항목만 `updated_at`을 갱신한다. 직전에 있었는데 이번에 없는 항목은 `deleted: true`로 남긴다 (앱이 예약 알림을 취소해야 하므로).
  - 마감이 30일 넘게 지난 항목은 뺀다. 마감일이 없는 "확인 필요" 항목은 게시일 기준 60일까지만 남긴다.
- `crawler/scholarship_crawler/pipeline.py`: `run`(수집) → `extract`(추출) → `build`(생성)를 차례로 실행. 추출 키가 없으면 수집·생성만 하고 경고.
- **완료 기준**: 가짜 extracted JSON으로 위 규칙 각각을 확인하는 pytest 추가·통과. 실제 데이터가 있으면 `python -m scholarship_crawler.build` 결과를 눈으로 확인.

### 단계 2. 앱에 실제 데이터 연결 (`app/src`)
`App.tsx`가 600줄이므로 `types.ts`, `match.ts`, `storage.ts`, `sync.ts`, `notify.ts`, `screens/*.tsx`로 나눈다.

- **데이터 받기 (`sync.ts`)**: `import.meta.env.VITE_POSTS_URL`(없으면 `/posts.json`)에서 받는다. 받은 목록과 마지막 동기화 시각은 기기 저장소에 보관해 오프라인에서도 목록이 보이게 한다. 앱을 열 때마다 동기화한다.
- **프로필 화면**: 기존 디자인 유지, 칸을 실제 판정에 맞게 바꾼다.
  - 학년(1~4, 5 이상), 학과(자유 입력), 직전 학기 학점(숫자) + 만점(4.5/4.3), 학자금 지원구간(선택 안 함, 0~10구간), 재학 상태(재학/휴학/졸업예정), **거주지(시·도 + 시·군·구, 선택)** — 지자체 장학금 판정에 필요.
  - 저장 위치는 기기 저장소만. 첫 화면 이후에는 목록 상단 버튼으로 다시 수정할 수 있게 한다.
- **자격 판정 (`match.ts`)** — 결과는 `"충족" | "확인 필요" | "미달"`
  1. `grades`가 있고 학생 학년이 없으면 → 미달
  2. `departments`가 있고 학생 학과와 맞는 것이 없으면 → 미달 (공백·"학과/학부/과" 꼬리 제거 후 서로 포함 관계로 비교)
  3. `enrollment`가 있고 학생 상태와 명백히 다르면(예: 조건 "재학생", 학생 "휴학") → 미달, 애매하면 확인 필요 표시
  4. `min_gpa`가 있을 때: 학생 학점이 없으면 확인 필요 표시, 있으면 만점이 다르면 비율로 환산해 비교, 모자라면 → 미달
  5. `max_income_level`이 있을 때: 학생이 선택 안 했으면 확인 필요 표시, 넘으면 → 미달
  6. `residence`가 있을 때: 조건 글에서 지명(…시/군/구/도, 시·도 이름)을 찾아, 학생 거주지와 맞으면 통과, 지명이 있는데 하나도 안 맞으면 → 미달, 학생이 거주지를 안 넣었거나 지명을 못 찾으면 확인 필요 표시
  7. `free_text`가 있거나 공고 `status`가 "확인 필요"면 확인 필요 표시
  8. 확인 필요 표시가 하나라도 있으면 "확인 필요", 없으면 "충족"
  - 이 규칙을 그대로 시험하는 단위 시험을 만든다 (vitest).
- **목록 화면**: 미달·마감 지난 항목·`deleted` 항목은 숨긴다. 마감 임박 순, 신청 완료한 항목은 아래로 내리고 "신청 완료" 배지. 요약 카드 숫자와 "○○ 갱신" 문구는 실제 값으로. 인사말의 이름("민규님")은 지운다(이름을 받지 않으므로).
- **상세 화면**: 실제 필드로 채운다 — 신청 기간, 대상 학년, 최소 학점(만점 함께), 소득 기준, 지역 조건, 기타 조건, 지원 금액, 제출 서류, 원문 공지 링크. "확인 필요"면 그 이유(어느 조건을 판단 못 했는지 / `issues`)를 자격 카드에 보여 준다.
  - [신청 사이트로 이동]: `apply_url`이 있으면 그 주소, 없으면 원문 공지(`source_url`)를 **외부 브라우저**로 연다. 가짜 "신청 사이트" 화면은 삭제한다.
  - [신청 완료로 표시]: 장학금 id별로 저장하고 그 장학금의 마감 알림 예약을 취소한다. 다시 누르면 해제(알림 재예약).
- **잠금화면 화면**: 앱 화면에서는 뺀다. 웹 미리보기(`npm run dev`)에서만 왼쪽 프로토타입 메뉴로 볼 수 있게 남겨도 된다. 폰에서는 프로토타입 메뉴 없이 전체 화면.
- **완료 기준**: `app/public/posts.json`(단계 1 결과 또는 가짜 데이터)으로 `npm run dev`에서 프로필 입력 → 목록 → 상세 → 원문 열기 → 신청 완료까지 동작. `npm run build`와 vitest 통과.

### 단계 3. 안드로이드 앱 (Capacitor)
웹 코드를 그대로 쓰기 위해 Capacitor로 감싼다. 패키지 이름은 `kr.ac.pcu.scholarshipalarm`이 아니라 학교 소유처럼 보이지 않는 `com.scholarshipalarm.app`, 앱 이름 "장학알림".

- 필요한 플러그인 (설치 전 최신 문서로 API·버전을 확인한다)
  - `@capacitor/local-notifications` — 알림 표시·예약·취소
  - `@capacitor/preferences` — 프로필·신청 기록·알림 기록·마지막 동기화 시각 저장
  - `@capacitor/browser` 또는 `@capacitor/app-launcher` — 외부 브라우저로 신청 사이트 열기
  - 백그라운드 동기화: `@capacitor/background-runner`(공식)를 우선 검토. 런너는 앱과 별도 JS 환경이므로 프로필을 런너 저장소(CapacitorKV)에도 넣어 두는 방식이 필요하다. 너무 불안정하면 대안(안드로이드 WorkManager 기반 플러그인)을 쓰고 결정을 기록한다.
- 알림 규칙
  - 동기화 때 "새로 보이는" 항목 중 판정이 충족/확인 필요인 것 → 즉시 알림 "새 장학금: {이름}" / "{판정} · 마감 D-{n}". 이미 알린 id는 저장해 두고 다시 알리지 않는다.
  - 신청 완료가 아닌 충족/확인 필요 항목마다 마감 **D-7, D-3, D-1 오전 9시(Asia/Seoul)**에 리마인더 예약. 지난 시각은 건너뛴다.
  - 알림 id는 `장학금 id + D-n`으로 만든 정수(해시)라 정확히 찾아 취소할 수 있어야 한다.
  - 신청 완료, `deleted`, 마감일 변경, 프로필 수정으로 미달이 된 경우 해당 예약을 취소·재예약한다.
  - 알림을 누르면 앱이 열리고 해당 장학금 상세로 간다.
  - 정확한 시각 예약 권한(SCHEDULE_EXACT_ALARM)은 요청하지 않는다(부정확 예약으로 충분). 안드로이드 13 이상 알림 권한은 프로필 저장 직후 요청한다. 재부팅 후에도 예약이 유지되는지 확인한다.
- 시스템 바·노치 영역을 고려한 여백(safe area), 뒤로 가기 버튼 동작(상세 → 목록)을 맞춘다.
- **완료 기준**: `npx cap sync android` 후 `cd app/android && ./gradlew assembleDebug`로 APK 생성. 에뮬레이터가 있으면 설치해 프로필 입력 → 목록 → 알림 예약까지 확인하고, 없으면 그 사실을 README에 적는다.

### 단계 4. 자동 갱신 (`.github/workflows/data.yml`)
- 일정: 한국 시간 10·14·18·22시 = cron `0 1,5,9,13 * * *`(UTC) + 수동 실행(`workflow_dispatch`).
- 동작: Python 3.11 설치 → `crawler/requirements.txt` 설치 → `python -m scholarship_crawler.pipeline` → 결과 공개.
- 상태 유지: `data/state/seen.json`, `data/extracted/`, `data/public/posts.json`을 저장소에 커밋해 다음 실행이 이어서 하게 한다. 첨부 원본(`data/raw/`)은 커밋하지 않는다(추출 후 필요 없음).
- 공개: `data/public/posts.json`을 GitHub Pages로 배포하고, 앱의 `VITE_POSTS_URL`을 그 주소로 한다. 무료 계정의 Pages는 공개 저장소가 필요하다 — 저장소 공개 여부는 사용자가 정할 일이므로 README에 두 가지 방법(공개 저장소 + Pages / 비공개면 다른 정적 호스팅)을 적고, 기본값은 Pages로 둔다.
- 비밀값: `GEMINI_API_KEY`(Secrets), `GEMINI_MODEL`(Variables). 코드·커밋에 키를 절대 넣지 않는다.
- **완료 기준**: `act`가 없으면 워크플로 YAML 문법 검사(actionlint 등)와, 같은 명령을 로컬에서 순서대로 실행해 성공하는 것으로 대신한다.

### 단계 5. 마무리
- 루트 `README.md` (한국어): 준비물(Node 22, Python 3.9+, JDK 17+, Android SDK), 데이터 파이프라인 실행, Gemini 키 발급·설정, 웹 미리보기, APK 빌드·설치, GitHub Actions·Pages 설정 순서.
- `DECISIONS.md`: 작업 중 고른 것들(백그라운드 방식, 패키지 매니저, 호스팅 등)과 이유.
- 모든 시험(pytest, vitest)과 빌드(`npm run build`, `assembleDebug`) 최종 확인.

---

## 6. 작업 규칙
- UI 문구와 README·주석은 한국어. 핵심 로직(판정, 알림 예약, posts.json 생성)에는 왜 그렇게 하는지 주석을 단다.
- 개인정보(프로필)는 기기 밖으로 보내지 않는다. 로그·분석·크래시 리포트에도 넣지 않는다.
- 학교 사이트 요청은 수집기를 통해서만 하고, 간격(2초)과 페이지 수 제한을 지킨다.
- 실제 학교·기관을 사칭하는 화면이나 문구(학교 로고, "OO대학교 공식 앱" 등)를 만들지 않는다. 원문 출처는 항상 링크로 표시한다.
- 큰 변경 후에는 해당 단계의 완료 기준을 다시 실행한다. 실패하면 고치고 넘어간다.
