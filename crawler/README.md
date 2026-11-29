# 장학알림 수집기 (RFC-003)

배재대학교 장학공지에서 새 글을 찾아 본문·첨부를 내려받아 `data/raw/`에 저장합니다.
LLM 추출(RFC-004)은 다음 단계에서 이 폴더를 읽습니다.

## 설치

```bash
python -m venv .venv
source .venv/bin/activate        # Windows: .venv\Scripts\activate
pip install -r requirements.txt
```

## 1. 먼저 진단 실행 (실제 사이트에서 파서 확인)

```bash
python -m scholarship_crawler.run --dump
```

목록에서 찾은 글 5건과, 첫 글의 본문 글자 수·이미지·첨부 개수가 출력됩니다.
`data/debug/`에 원본 HTML이 저장되니, 숫자가 0으로 나오면 그 파일 두 개를 보내 주세요.

## 2. 수집 실행

```bash
python -m scholarship_crawler.run                 # 첨부까지 저장
python -m scholarship_crawler.run --no-download   # 첨부 없이 빠르게
```

- 처음 실행: 목록 5쪽(50건)을 읽고, 최근 60일 글만 상세·첨부를 받습니다.
- 다음 실행부터: 1쪽부터 읽다가 일반 글이 전부 이미 본 글인 쪽이 나오면 멈춥니다.
- 요청 사이에는 2초를 쉽니다.

## 3. 추출 · posts.json 생성 · 한 번에 실행

```bash
export GEMINI_API_KEY=발급받은키
python -m scholarship_crawler.extract     # data/extracted/pcu/<글ID>.json
python -m scholarship_crawler.build       # data/public/posts.json (+ app/public/posts.json 복사)
python -m scholarship_crawler.pipeline    # 수집 → 추출 → 생성 한 번에 (GitHub Actions가 쓰는 명령)
```

## 저장 구조

```
data/
  state/seen.json                    처리한 글 ID (새 글 판단 기준)
  raw/pcu/<글ID>/meta.json           목록·상세 정보
  raw/pcu/<글ID>/files/01_<첨부>     첨부 원본
  extracted/pcu/<글ID>.json          Gemini 추출 결과 (장학금 여러 개 + 확인 필요 표시)
  public/posts.json                  앱이 받는 파일
  state/retry.json                   추출 실패 재시도 횟수
  debug/                             --dump 결과
```

## 시험

```bash
python -m pytest -q
```
