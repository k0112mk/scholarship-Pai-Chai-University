"""수집 → 추출 → posts.json 생성을 한 번에 실행한다.

    python -m scholarship_crawler.pipeline

GitHub Actions에서 하루 4번 이 명령 하나만 돌린다.
한 단계가 실패해도 다음 단계는 최대한 진행한다: 학교 사이트가 잠깐 안 열려도
만료 처리와 posts.json 갱신은 해야 하기 때문이다.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import traceback
from pathlib import Path
from typing import Dict, List

from . import build as build_mod
from . import extract as extract_mod
from . import run as run_mod
from .state import SeenState

MAX_EXTRACT_ATTEMPTS = 3                                    # 같은 글을 이만큼 실패하면 더 시도하지 않음 (요금 보호)


def warn(msg: str) -> None:
    """GitHub Actions에서는 요약 화면에 경고로 뜨게 하고, 로컬에서는 그냥 출력한다."""
    if os.environ.get("GITHUB_ACTIONS"):
        print(f"::warning::{msg}")
    else:
        print(f"[경고] {msg}")


def unextracted_posts(data_dir: Path) -> List[tuple]:
    """수집은 됐는데 추출 결과가 없는 글 (source, post_id) 목록."""
    out = []
    for meta in sorted((data_dir / "raw").glob("*/*/meta.json")):
        source, post_id = meta.parent.parent.name, meta.parent.name
        if not (data_dir / "extracted" / source / f"{post_id}.json").exists():
            out.append((source, post_id))
    return out


def release_for_retry(data_dir: Path, pending: List[tuple], count: bool = True) -> None:
    """추출하지 못한 글을 seen.json에서 지워 다음 실행 때 다시 수집·추출하게 한다.

    GitHub Actions에서는 첨부 원본(data/raw)을 커밋하지 않으므로, 추출에 실패한 글을
    "본 글"로 남겨 두면 영영 다시 읽지 않는다. 대신 무한 재시도로 요금이 새지 않게
    시도 횟수를 data/state/retry.json에 세어 MAX_EXTRACT_ATTEMPTS번에서 멈춘다.
    """
    if not pending:
        return
    retry_path = data_dir / "state" / "retry.json"
    retries: Dict[str, int] = json.loads(retry_path.read_text(encoding="utf-8")) if retry_path.exists() else {}
    state = SeenState(data_dir / "state" / "seen.json")
    for source, post_id in pending:
        key = f"{source}/{post_id}"
        if count:
            retries[key] = retries.get(key, 0) + 1
        if retries.get(key, 0) >= MAX_EXTRACT_ATTEMPTS:
            warn(f"{key} 추출을 {retries[key]}번 실패해 포기합니다")
            continue
        state.data.get(source, {}).pop(post_id, None)
    state.save()
    retry_path.parent.mkdir(parents=True, exist_ok=True)
    retry_path.write_text(json.dumps(retries, ensure_ascii=False, indent=1), encoding="utf-8")


def main(argv=None) -> int:
    p = argparse.ArgumentParser(description="수집 → 추출 → posts.json 생성")
    p.add_argument("--out", default="data", help="데이터 폴더")
    p.add_argument("--model", default=extract_mod.DEFAULT_MODEL, help="Gemini 모델 이름")
    p.add_argument("--max-pages", type=int, default=3)
    p.add_argument("--first-pages", type=int, default=5)
    p.add_argument("--first-days", type=int, default=60)
    p.add_argument("--skip-crawl", action="store_true", help="수집을 건너뛰고 추출·생성만")
    p.add_argument("--no-app-copy", action="store_true", help="app/public/posts.json으로 복사하지 않음")
    a = p.parse_args(argv)
    data_dir = Path(a.out)

    # 1) 수집: 실패해도 기존 추출 결과로 posts.json은 만든다
    if not a.skip_crawl:
        print("== 1/3 수집 ==")
        try:
            run_mod.run(data_dir, a.max_pages, a.first_pages, a.first_days, download=True)
        except Exception as e:
            traceback.print_exc()
            warn(f"수집 실패: {e}")

    # 2) 추출: 키가 없으면 건너뛰고 경고 (수집·생성은 계속)
    print("== 2/3 추출 ==")
    if os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY"):
        try:
            extract_mod.run(data_dir, a.model, force=False, limit=None, dry_run=False)
        except (Exception, SystemExit) as e:                # 모델 이름 오류 등은 SystemExit으로 옴
            traceback.print_exc()
            warn(f"추출 실패: {e}")
        release_for_retry(data_dir, unextracted_posts(data_dir))
    else:
        warn("GEMINI_API_KEY가 없어 추출을 건너뜁니다. 새 공고는 posts.json에 들어가지 않습니다.")
        if os.environ.get("GITHUB_ACTIONS"):                # CI는 첨부 원본이 사라지므로, 키를 넣은 뒤 다시 읽도록 풀어 둠
            release_for_retry(data_dir, unextracted_posts(data_dir), count=False)

    # 3) 생성: 이 단계가 실패하면 배포할 것이 없으므로 실패로 끝낸다
    print("== 3/3 posts.json 생성 ==")
    build_mod.run(data_dir, None if a.no_app_copy else build_mod.default_app_public())
    return 0


if __name__ == "__main__":
    sys.exit(main())
