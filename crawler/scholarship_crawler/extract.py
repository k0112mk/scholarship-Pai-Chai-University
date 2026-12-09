"""수집한 공지를 Gemini로 읽어 장학금 칸을 채우고 검증한다 (RFC-004)."""  # 파일 설명

from __future__ import annotations                          # 3.9에서도 "str | None" 같은 타입 표기를 쓸 수 있게 함

import argparse                                             # 명령줄 옵션
import json                                                 # 수집 결과 읽기·추출 결과 저장
import os                                                   # 환경 변수(API 키, 모델 이름) 읽기
import re                                                   # 근거 문장 안 날짜 찾기
import time                                                 # 재시도 전 대기
from datetime import date, datetime, timedelta, timezone    # 날짜 검증, 추출 시각
from pathlib import Path                                    # 파일 경로

from .docs import PreparedDoc, prepare                      # 첨부를 LLM 입력으로 바꾸는 도구
from .schema import Extraction, Scholarship                 # LLM이 채울 양식

DEFAULT_MODEL = os.environ.get("GEMINI_MODEL") or "gemini-3.1-flash-lite"  # 기본 모델 (환경 변수로 바꿀 수 있음, 빈 값이면 기본값)
MIN_CONFIDENCE = 0.7                                        # 이보다 확신도가 낮으면 "확인 필요" (RFC-004 제안값)
MAX_BODY_IMAGES = 6                                         # 본문 이미지를 보낼 때 최대 장수

PROMPT = """너는 대학 장학 공지에서 정보를 뽑는 추출기다.
아래 공지와 첨부를 읽고 주어진 JSON 스키마대로만 답하라.

규칙
1. 원문에 없는 값은 지어내지 말고 null로 둔다.
2. 날짜는 YYYY-MM-DD. 연도가 빠져 있으면 게시일({posted_at}) 이후 가장 가까운 날짜로 본다.
3. apply_end는 학생이 신청하거나 서류를 내야 하는 마지막 날이다. 학과·학교 내부 마감, 결과 발표일이 아니다.
4. 한 공지에 장학금이 여러 개면 각각 따로 적는다. 신청 기간이 같아도 이름이 다르면 따로 적는다.
5. 신청 공고가 아니면(근로장학 출근부 제출, 선발 결과, 일반 안내 등) is_application_notice=false, scholarships=[].
6. 소득 조건은 학자금 지원구간(분위) 숫자로 적는다. 예: "8구간 이하" → 8.
7. 학점 조건은 만점 기준(4.5, 4.3, 백분율이면 100)도 gpa_scale에 적는다.
8. evidence에는 마감일이 적힌 원문 문장을 한 글자도 바꾸지 말고 그대로 옮긴다.
9. apply_url은 주소만 적는다. 예: https://www.kosaf.go.kr — "[텍스트](주소)" 같은 링크 표기나 설명 글을 붙이지 않는다.

공지 제목: {title}
게시일: {posted_at}
작성 부서: {author}
"""                                                         # Gemini에 보내는 지시문 (공지 정보는 format으로 채움)


# ---------- 검증 (RFC-004 검증 규칙) ----------
def parse_day(value: str | None) -> date | None:            # "YYYY-MM-DD" 글자를 날짜로 바꾸는 함수
    try:                                                     # 형식이 틀릴 수 있으므로 감싸기
        return date.fromisoformat(value) if value else None  # 값이 있으면 날짜로, 없으면 None
    except ValueError:                                       # 형식이 틀리면
        return None                                          # None


def validate(s: Scholarship, posted_at: str | None) -> list[str]:  # 장학금 하나를 검사해 문제 목록을 돌려주는 함수
    issues = []                                              # 발견한 문제들
    end, start, posted = parse_day(s.apply_end), parse_day(s.apply_start), parse_day(posted_at)  # 날짜들
    if not s.name.strip() or not s.organizer.strip():        # 이름이나 주최가 비었으면
        issues.append("이름 또는 주최 없음")                     # 문제 기록
    if end is None:                                          # 마감일이 없거나 형식이 틀리면
        issues.append("마감일 없음")                            # 알림을 걸 수 없으므로 문제
    if end and posted and end < posted:                      # 마감일이 게시일보다 앞이면
        issues.append("마감일이 게시일보다 앞섬")                 # 연도를 잘못 붙였을 가능성
    if end and posted and end > posted + timedelta(days=400):  # 마감일이 1년 넘게 뒤면
        issues.append("마감일이 너무 멂")                         # 연도 오류 가능성
    if start and end and start > end:                        # 시작일이 마감일보다 뒤면
        issues.append("시작일이 마감일보다 늦음")                   # 날짜를 뒤바꿔 적었을 가능성
    if end and not date_in_text(end, s.evidence or ""):      # 근거 문장에 그 마감일이 안 보이면
        issues.append("근거 문장에 마감일이 없음")                   # 지어낸 날짜일 가능성
    if s.confidence < MIN_CONFIDENCE:                        # 확신도가 낮으면
        issues.append(f"확신도 낮음 {s.confidence:.2f}")         # 문제 기록
    return issues                                            # 문제 목록 반환 (비었으면 정상)


def date_in_text(d: date, text: str) -> bool:               # 글 안에 그 날짜의 월·일이 적혀 있는지 확인하는 함수
    pattern = rf"(?<!\d)0?{d.month}\s*[./월\-]\s*0?{d.day}(?!\d)"  # 12.28 / 12/28 / 12월 28 / 12-28 같은 표기
    return re.search(pattern, text) is not None              # 찾으면 True


# ---------- 입력 준비 ----------
def load_docs(post_dir: Path, out_dir: Path, meta: dict) -> list[PreparedDoc]:  # 글 하나의 첨부들을 준비하는 함수
    docs = []                                                # 결과 목록
    for att in meta["detail"]["attachments"]:                # 수집기가 기록한 첨부마다
        if att.get("saved_path"):                            # 실제로 저장된 파일만
            docs.append(prepare(out_dir / att["saved_path"], att["name"]))  # 형식에 맞게 준비
    return docs                                              # 준비 결과 반환


def fetch_body_images(meta: dict, http) -> list[PreparedDoc]:  # 첨부로 읽을 게 없을 때 본문 이미지를 받아 오는 함수
    docs = []                                                # 결과 목록
    for url in meta["detail"]["body_images"][:MAX_BODY_IMAGES]:  # 앞쪽 몇 장만
        resp = http.get(url, headers={"Referer": meta["list"]["url"]})  # 글 페이지에서 본 것처럼 요청
        ext = Path(url).suffix.lower()                       # 확장자
        mime = {".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".gif": "image/gif"}.get(ext, "image/png")  # 이미지 형식
        docs.append(PreparedDoc(Path(url).name, mime=mime, data=resp.content))  # 파일째 보낼 이미지로 추가
    return docs                                              # 결과 반환


# ---------- Gemini 호출 ----------
def call_gemini(client, model: str, prompt: str, docs: list[PreparedDoc], attempts: int = 2) -> Extraction:  # Gemini에 보내고 양식대로 받는 함수
    from google.genai import types                           # Gemini SDK 타입 (실제로 부를 때만 불러옴)
    contents: list = []                                      # 보낼 내용 목록
    for d in docs:                                           # 첨부마다
        if d.text:                                           # 직접 뽑은 글자가 있으면
            contents.append(f"[첨부: {d.name}]\n{d.text[:60000]}")  # 이름과 글자를 넣음 (너무 길면 6만 자까지)
        elif d.data:                                         # 파일째 보낼 것이면
            contents.append(f"[첨부: {d.name}]")              # 이름을 먼저 알려 주고
            contents.append(types.Part.from_bytes(data=d.data, mime_type=d.mime))  # PDF·이미지 자체를 넣음
    contents.append(prompt)                                  # 지시문은 맨 끝 (자료를 먼저 보여 주는 편이 잘 따름)
    config = {                                               # 응답 설정
        "response_mime_type": "application/json",            # JSON으로만 답하게
        "response_json_schema": Extraction.model_json_schema(),  # 우리 양식(스키마)을 강제
        "temperature": 0,                                    # 같은 입력엔 같은 답이 나오게
    }                                                        # 설정 끝
    for attempt in range(1, attempts + 1):                   # 실패하면 한 번 더 시도
        try:                                                 # 네트워크·형식 오류 대비
            resp = client.models.generate_content(model=model, contents=contents, config=config)  # 요청 보내기
            return Extraction.model_validate_json(resp.text)  # 받은 JSON을 양식으로 검사하며 변환
        except Exception as e:                               # 실패하면
            if attempt == attempts or "NOT_FOUND" in str(e) or "API_KEY" in str(e):  # 마지막 시도거나 고쳐야 하는 오류면
                raise                                        # 더 시도하지 않고 위로 전달
            time.sleep(5)                                    # 잠시 쉬고 다시 시도
    raise RuntimeError("unreachable")                        # 형식상 둠


# ---------- 글 하나 처리 ----------
def extract_post(post_dir: Path, out_dir: Path, client, model: str, http=None, dry_run: bool = False) -> dict:  # 수집된 글 하나를 추출해 결과 dict를 돌려주는 함수
    meta = json.loads((post_dir / "meta.json").read_text(encoding="utf-8"))  # 수집기 결과 읽기
    lst = meta["list"]                                       # 목록 정보
    docs = load_docs(post_dir, out_dir, meta)                # 첨부 준비
    usable = [d for d in docs if d.text or d.data]           # 실제로 보낼 수 있는 첨부
    if not usable and meta["detail"]["body_images"] and http is not None and not dry_run:  # 첨부로 읽을 게 없고 본문 이미지가 있으면
        docs += fetch_body_images(meta, http)                # 본문 이미지를 대신 보냄 (RFC-003: 비전은 마지막 수단)
    if meta["detail"]["body_text"]:                          # 본문 글자가 있으면
        docs.insert(0, PreparedDoc("본문", text=meta["detail"]["body_text"]))  # 맨 앞에 넣음
    prompt = PROMPT.format(title=lst["title"], posted_at=lst["posted_at"], author=lst["author"])  # 지시문 완성
    result = {                                               # 저장할 결과 묶음
        "source": lst["source"], "post_id": lst["post_id"], "title": lst["title"],  # 출처·글 ID·제목
        "posted_at": lst["posted_at"], "source_url": lst["url"], "pinned": lst["pinned"],  # 게시일·원문 주소·고정 여부
        "inputs": [{"name": d.name, "as": "text" if d.text else ("file" if d.data else f"건너뜀: {d.skipped}")} for d in docs],  # 무엇을 보냈는지 기록
        "model": model,                                      # 사용한 모델
        "extracted_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),  # 추출 시각
    }                                                        # 묶음 끝
    if dry_run:                                              # 시험 실행이면 API를 부르지 않음
        result["dry_run_text_preview"] = {d.name: d.text[:300] for d in docs if d.text}  # 뽑은 글자 앞부분만 보여 줌
        return result                                        # 여기서 끝
    ext = call_gemini(client, model, prompt, [d for d in docs if d.text or d.data])  # Gemini 호출
    result["is_application_notice"] = ext.is_application_notice  # 신청 공고 여부
    result["scholarships"] = []                              # 장학금 목록
    for s in ext.scholarships:                               # 장학금마다
        issues = validate(s, lst["posted_at"])               # 검증
        item = s.model_dump()                                # dict로 변환
        item["status"] = "확인 필요" if issues else "정상"      # 문제가 하나라도 있으면 확인 필요 (지우지 않음)
        item["issues"] = issues                              # 문제 내용
        result["scholarships"].append(item)                  # 추가
    return result                                            # 결과 반환


# ---------- 전체 실행 ----------
def make_client():                                           # Gemini 클라이언트를 만드는 함수
    from google import genai                                 # SDK 불러오기
    if not (os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY")):  # 키가 없으면
        raise SystemExit("GEMINI_API_KEY 환경 변수를 먼저 설정하세요: export GEMINI_API_KEY=발급받은키")  # 안내하고 종료
    return genai.Client()                                    # 환경 변수의 키로 클라이언트 생성


def run(out_dir: Path, model: str, force: bool, limit: int | None, dry_run: bool, client=None, http=None) -> list[Path]:  # 수집된 모든 글을 추출하는 함수
    raw_root = out_dir / "raw"                               # 수집 결과 폴더
    post_dirs = sorted(p.parent for p in raw_root.glob("*/*/meta.json"))  # 글 폴더들 (raw/소스/글ID)
    if client is None and not dry_run:                       # 실제 실행인데 클라이언트가 없으면
        client = make_client()                               # 만들기
    if http is None and not dry_run:                         # 본문 이미지용 HTTP 클라이언트가 없으면
        from .http import PoliteClient                       # 간격 지키는 클라이언트
        http = PoliteClient()                                # 만들기
    written, done = [], 0                                    # 저장한 파일들, 처리 개수
    for post_dir in post_dirs:                               # 글마다
        source, post_id = post_dir.parent.name, post_dir.name  # 소스 이름, 글 ID
        target = out_dir / "extracted" / source / f"{post_id}.json"  # 결과 파일 위치
        if target.exists() and not force and not dry_run:    # 이미 추출했으면
            continue                                         # 건너뜀 (돈 아끼기)
        if limit is not None and done >= limit:              # 개수 제한에 걸리면
            break                                            # 멈춤
        try:                                                 # 한 글이 실패해도 나머지는 계속
            result = extract_post(post_dir, out_dir, client, model, http, dry_run)  # 추출
        except Exception as e:                               # 실패하면
            print(f"  ! {post_id} 실패: {str(e)[:200]}")       # 이유 출력
            if "NOT_FOUND" in str(e):                        # 모델 이름이 틀린 경우
                raise SystemExit(f"모델 '{model}'을 찾을 수 없습니다. --list-models로 이름을 확인하세요.")  # 바로 종료
            continue                                         # 다음 글로
        done += 1                                            # 처리 개수 증가
        if dry_run:                                          # 시험 실행이면
            print(json.dumps(result, ensure_ascii=False, indent=1)[:1500])  # 화면에만 출력
            continue                                         # 저장 안 함
        target.parent.mkdir(parents=True, exist_ok=True)     # 폴더 만들기
        target.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")  # 저장
        written.append(target)                               # 기록
        summary = ", ".join(f"{s['name']}({s['apply_end']}, {s['status']})" for s in result["scholarships"]) or "신청 공고 아님"  # 한 줄 요약
        print(f"  {post_id} | {result['title'][:30]} → {summary}")  # 출력
    print(f"추출 {done}건, 저장 {len(written)}건")              # 전체 결과
    return written                                           # 저장한 파일 목록


def list_models() -> None:                                   # 쓸 수 있는 모델 이름을 보여 주는 함수
    client = make_client()                                   # 클라이언트
    for m in client.models.list():                           # 모델마다
        if "flash" in m.name:                                # flash 계열만 (싼 모델)
            print(m.name.replace("models/", ""))             # 이름 출력


def main() -> None:                                          # 명령줄 시작점
    p = argparse.ArgumentParser(description="장학 공지 추출기 (Gemini)")  # 옵션 설명
    p.add_argument("--out", default="data", help="수집기와 같은 저장 폴더")  # 데이터 폴더
    p.add_argument("--model", default=DEFAULT_MODEL, help="Gemini 모델 이름")  # 모델
    p.add_argument("--force", action="store_true", help="이미 추출한 글도 다시 추출")  # 다시 하기
    p.add_argument("--limit", type=int, default=None, help="이번에 처리할 최대 글 수")  # 시험용 개수 제한
    p.add_argument("--dry-run", action="store_true", help="API를 부르지 않고 무엇을 보낼지만 출력")  # 시험 실행
    p.add_argument("--list-models", action="store_true", help="쓸 수 있는 flash 모델 이름 출력")  # 모델 목록
    a = p.parse_args()                                       # 옵션 읽기
    if a.list_models:                                        # 모델 목록이면
        list_models()                                        # 출력하고
        return                                               # 끝
    run(Path(a.out), a.model, a.force, a.limit, a.dry_run)  # 추출 실행


if __name__ == "__main__":                                   # 직접 실행했을 때만
    main()                                                   # 시작
