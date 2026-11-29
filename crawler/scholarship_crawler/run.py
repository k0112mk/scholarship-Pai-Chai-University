"""수집 실행: 목록 → 새 글 고르기 → 상세·첨부 받기 → 저장 (RFC-003 결정 1~3번)."""  # 파일 설명

from __future__ import annotations                          # 3.9에서도 "str | None" 같은 타입 표기를 쓸 수 있게 함 (표기를 바로 계산하지 않음)

import argparse                                             # 명령줄 옵션을 읽는 도구
import json                                                 # 글 정보를 JSON 파일로 저장
import re                                                   # 파일 이름에서 위험한 글자를 지우는 정규식
from datetime import date, datetime, timedelta, timezone    # 날짜 비교와 수집 시각 기록
from pathlib import Path                                    # 파일 경로 다루기

from .http import PoliteClient                              # 간격을 지키는 HTTP 클라이언트
from .models import ListItem, to_dict                       # 목록 한 줄 모양, dict 변환 함수
from .sources import SOURCES                                # 수집할 소스 목록
from .state import SeenState                                # 처리한 글 ID 기록


def collect_new_items(source, client, state, max_pages: int) -> list[ListItem]:  # 목록을 넘기며 새 글만 모으는 함수
    found: dict[str, ListItem] = {}                          # 글 ID별로 하나씩 (고정 공지는 모든 쪽에 반복되므로)
    for page in range(1, max_pages + 1):                     # 1쪽부터 max_pages쪽까지
        url, params = source.list_url(page)                  # 이번 쪽 주소 만들기
        items = source.parse_list(client.get(url, params=params).text)  # 받아서 글 줄 뽑기
        if not items:                                        # 글이 하나도 없으면 (마지막 쪽을 넘김)
            break                                            # 그만 넘김
        for item in items:                                   # 이번 쪽 글마다
            if not state.has(source.name, item.post_id):     # 처리한 적 없는 글이면
                found.setdefault(item.post_id, item)         # 새 글 후보로 담기 (같은 ID는 한 번만)
        regular = [i for i in items if not i.pinned]         # 고정 공지를 뺀 일반 글들
        if regular and all(state.has(source.name, i.post_id) for i in regular):  # 일반 글이 전부 이미 본 글이면
            break                                            # 그 뒤 쪽도 다 본 글이므로 멈춤
    return list(found.values())                              # 새 글 목록 반환


def safe_filename(name: str, index: int) -> str:            # 첨부 이름을 저장해도 안전한 파일 이름으로 바꾸는 함수
    cleaned = re.sub(r'[\\/:*?"<>|\x00-\x1f]', "_", name).strip() or "file"  # 경로·예약 문자를 밑줄로
    return f"{index:02d}_{cleaned[:120]}"                     # 앞에 순번을 붙이고 너무 길면 자름


def save_post(source, client, item: ListItem, out_dir: Path, download: bool) -> Path:  # 글 하나의 상세·첨부를 받아 저장하는 함수
    post_dir = out_dir / "raw" / source.name / item.post_id  # 저장 위치: out/raw/pcu/1972437257
    (post_dir / "files").mkdir(parents=True, exist_ok=True)  # 첨부 폴더까지 만들기
    detail = source.parse_detail(client.get(item.url).text, item.url)  # 상세 페이지 받아서 읽기
    if download:                                             # 첨부를 내려받기로 했으면
        for i, att in enumerate(detail.attachments, start=1):  # 첨부마다 순번과 함께
            path = post_dir / "files" / safe_filename(att.name, i)  # 저장할 파일 경로
            path.write_bytes(client.get(att.url).content)    # 받아서 그대로 저장 (원본 보관, RFC-003 결정 3)
            att.saved_path = str(path.relative_to(out_dir))  # out 폴더 기준 상대 경로 기록
    meta = {                                                 # 다음 단계(추출기)에 넘길 정보 묶음
        "list": to_dict(item),                               # 목록에서 읽은 정보
        "detail": to_dict(detail),                           # 상세에서 읽은 정보
        "fetched_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),  # 수집 시각
    }                                                        # 묶음 끝
    (post_dir / "meta.json").write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")  # JSON 파일로 저장
    return post_dir                                          # 저장한 폴더 반환


def run(out_dir: Path, max_pages: int, first_pages: int, first_days: int, download: bool, client=None, today: date | None = None) -> list[Path]:  # 전체 수집을 한 번 실행하는 함수
    client = client or PoliteClient()                        # 시험할 때는 가짜 클라이언트를 받을 수 있게 함
    today = today or date.today()                            # 기준 날짜 (시험에서는 고정 날짜를 넣음)
    state = SeenState(out_dir / "state" / "seen.json")      # 처리 기록 불러오기
    saved: list[Path] = []                                   # 이번에 저장한 글 폴더들
    try:                                                     # 중간에 오류가 나도 기록은 저장하도록 감싸기
        for source in SOURCES:                               # 소스마다
            first = state.is_first_run(source.name)          # 이 소스가 처음인지
            items = collect_new_items(source, client, state, first_pages if first else max_pages)  # 새 글 모으기
            cutoff = (today - timedelta(days=first_days)).isoformat()  # 첫 실행 때 받을 최소 날짜
            for item in items:                               # 새 글마다
                too_old = first and item.posted_at is not None and item.posted_at < cutoff  # 첫 실행이고 오래된 글인지
                if not too_old:                              # 오래된 글이 아니면
                    saved.append(save_post(source, client, item, out_dir, download))  # 상세·첨부 받아 저장
                state.add(source.name, item.post_id)         # 받았든 건너뛰었든 처리한 글로 기록
                state.save()                                 # 글 하나마다 저장 (중간에 멈춰도 다시 받지 않음)
            print(f"[{source.label}] 새 글 {len(items)}건, 저장 {len(saved)}건")  # 결과 출력
    finally:                                                 # 성공하든 실패하든
        state.save()                                         # 마지막 상태 저장
    return saved                                             # 저장한 폴더 목록 반환


def dump(out_dir: Path, client=None) -> None:               # 파서가 안 맞을 때 원본 HTML을 저장해 보는 함수
    client = client or PoliteClient()                        # HTTP 클라이언트 준비
    debug = out_dir / "debug"                                # 저장 폴더: out/debug
    debug.mkdir(parents=True, exist_ok=True)                 # 폴더 만들기
    for source in SOURCES:                                   # 소스마다
        url, params = source.list_url(1)                     # 목록 1쪽 주소
        html = client.get(url, params=params).text           # 목록 원본 받기
        (debug / f"{source.name}_list.html").write_text(html, encoding="utf-8")  # 원본 저장
        items = source.parse_list(html)                      # 파서로 읽어 보기
        print(f"[{source.label}] 목록에서 찾은 글 {len(items)}건")  # 찾은 개수 출력
        for item in items[:5]:                               # 앞 5건만
            print(f"  {item.post_id} | 고정={item.pinned} | {item.posted_at} | {item.title}")  # 요약 출력
        if items:                                            # 하나라도 찾았으면
            detail_html = client.get(items[0].url).text      # 첫 글 상세 원본 받기
            (debug / f"{source.name}_detail.html").write_text(detail_html, encoding="utf-8")  # 저장
            d = source.parse_detail(detail_html, items[0].url)  # 파서로 읽어 보기
            print(f"  상세: 본문 {len(d.body_text)}자, 이미지 {len(d.body_images)}개, 첨부 {len(d.attachments)}개, 부서={d.department}")  # 결과 출력
            print_detail_clues(detail_html, items[0].title)  # 파서를 고치는 데 필요한 단서 출력


def print_detail_clues(html: str, title: str) -> None:      # 상세 HTML에서 첨부·본문 위치를 찾을 단서를 출력하는 함수
    print("  --- 진단 단서 (이 아래를 그대로 붙여 주세요) ---")  # 구분선
    print(f"  HTML 크기: {len(html)}자, 제목 포함 여부: {title[:15] in html}")  # 상세 글이 실제로 들어 있는지
    lines = html.splitlines()                                # 줄 단위로 나누기
    patterns = {                                             # 찾을 단서 종류와 정규식
        "첨부": re.compile(r"attach|첨부|down|file", re.I),   # 첨부 관련 줄
        "이미지": re.compile(r"/upload/"),                    # 업로드 이미지 줄
        "본문후보": re.compile(r'class="[^"]*(view|cont|txt|board)[^"]*"', re.I),  # 본문 영역으로 보이는 class 줄
    }                                                        # 단서 종류 끝
    for label, pat in patterns.items():                      # 단서 종류마다
        hits = [(n, l.strip()) for n, l in enumerate(lines, 1) if pat.search(l) and "<script src" not in l and "<link " not in l]  # 맞는 줄 (스크립트·CSS 불러오기 줄 제외)
        print(f"  [{label}] {len(hits)}줄")                  # 개수 출력
        for n, l in hits[:12]:                               # 앞 12줄만
            print(f"    {n}: {l[:220]}")                      # 줄 번호와 앞 220자


def main() -> None:                                          # 명령줄에서 실행할 때의 시작점
    p = argparse.ArgumentParser(description="장학 공지 수집기")  # 옵션 설명 만들기
    p.add_argument("--out", default="data", help="저장 폴더")  # 결과를 저장할 폴더
    p.add_argument("--max-pages", type=int, default=3, help="평소 실행 때 최대로 넘길 쪽 수")  # 평소엔 3쪽까지
    p.add_argument("--first-pages", type=int, default=5, help="처음 실행 때 넘길 쪽 수")  # 첫 실행엔 5쪽(50건)
    p.add_argument("--first-days", type=int, default=60, help="처음 실행 때 받을 기간(일)")  # 최근 60일 글만 상세를 받음
    p.add_argument("--no-download", action="store_true", help="첨부를 내려받지 않음")  # 첨부 없이 빠르게 시험할 때
    p.add_argument("--dump", action="store_true", help="원본 HTML만 저장하고 파서 결과 확인")  # 진단 모드
    args = p.parse_args()                                    # 옵션 읽기
    out = Path(args.out)                                     # 저장 폴더 경로
    if args.dump:                                            # 진단 모드면
        dump(out)                                            # 원본 저장과 요약 출력만
    else:                                                    # 보통 실행이면
        run(out, args.max_pages, args.first_pages, args.first_days, not args.no_download)  # 수집 실행


if __name__ == "__main__":                                   # 이 파일을 직접 실행했을 때만
    main()                                                   # 시작점 호출
