"""추출 결과(data/extracted/*/*.json)를 모아 앱이 받을 posts.json 하나로 만든다.

서버는 모든 학생에게 같은 파일을 배포하고, 자격 판정·알림은 폰에서만 한다.
그래서 이 파일에는 개인정보가 전혀 없고, 앱이 알림을 정확히 걸고 지울 수 있도록
id·updated_at·deleted 같은 "변경 추적용" 칸을 신중하게 채운다.
"""

from __future__ import annotations                          # 3.9에서도 "str | None" 표기를 쓸 수 있게 함

import argparse
import hashlib
import json
import re
import shutil
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from typing import Dict, List, Optional

KST = timezone(timedelta(hours=9))                          # 한국 시간 (Windows에 tzdata가 없어도 되도록 고정 오프셋)
VERSION = 1                                                 # posts.json 형식 버전 (앱이 모르는 버전이면 무시하도록)
EXPIRE_AFTER_END_DAYS = 30                                  # 마감이 이만큼 지나면 목록에서 뺀다
NO_END_KEEP_DAYS = 60                                       # 마감일을 모르는 항목은 게시일 기준 이만큼만 남긴다
TOMBSTONE_KEEP_DAYS = 30                                    # deleted 표시는 이만큼 남겨 앱이 예약 알림을 지울 시간을 준다

# 내용 비교에서 빼는 칸: 이 값들만 바뀌었다고 "내용이 바뀌었다"고 보면 안 된다
NON_CONTENT_KEYS = {"updated_at", "deleted"}


def make_id(source_url: str, name: str) -> str:
    """같은 장학금이면 내용이 바뀌어도 같은 id가 나와야 한다.

    앱은 이 id에 알림 예약과 "신청 완료" 기록을 걸어 두므로, 마감일·금액처럼
    바뀔 수 있는 값은 넣지 않고 원문 주소와 이름만 쓴다.
    """
    return hashlib.sha1(f"{source_url}|{name}".encode("utf-8")).hexdigest()[:10]


def _norm(text: Optional[str]) -> str:
    """중복 판정용 정규화: 공백 차이로 같은 장학금이 둘로 갈리지 않게 한다."""
    return "".join((text or "").split()).lower()


_MD_LINK = re.compile(r"\[[^\]]*\]\(\s*<?([^)\s>]+)>?\s*\)")      # "[텍스트](주소)" 마크다운 링크
_HAS_SCHEME = re.compile(r"^https?://", re.IGNORECASE)


def clean_apply_url(value: Optional[str]) -> Optional[str]:
    """추출기가 적은 신청 주소를 앱이 바로 열 수 있는 주소로 다듬는다.

    - "[텍스트](주소)" 형태면 괄호 안 주소만 남긴다 (모델이 마크다운으로 답하는 경우).
    - "http"가 없으면(예: "www.kosaf.go.kr") "https://"를 붙인다. 앱은 이 값을 외부 브라우저로
      그대로 여는데, 스킴이 없으면 안드로이드가 주소로 인식하지 못한다.
    - 그래도 주소처럼 보이지 않으면(공백이 있거나 점이 없음, 예: "학교 홈페이지") None으로 둔다.
      그러면 앱이 원문 공지(source_url)를 열어 주므로 잘못된 주소로 보내는 것보다 낫다.
    """
    if not value:
        return None
    url = value.strip()
    m = _MD_LINK.search(url)
    if m:
        url = m.group(1)
    url = url.strip().strip("<>\"'")
    if not url:
        return None
    if not _HAS_SCHEME.match(url):
        url = "https://" + url.lstrip("/")
    host = url.split("://", 1)[1].split("/", 1)[0]
    if any(c.isspace() for c in url) or "." not in host:
        return None
    return url


def _parse_day(value: Optional[str]) -> Optional[date]:
    try:
        return date.fromisoformat(value) if value else None
    except ValueError:
        return None


def load_extracted(data_dir: Path) -> List[dict]:
    """추출 파일을 읽어 장학금 단위의 post 목록으로 펼친다 (아직 중복·만료 처리 전)."""
    posts: List[dict] = []
    for path in sorted((data_dir / "extracted").glob("*/*.json")):
        try:
            ext = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as e:                  # 깨진 파일 하나 때문에 전체가 멈추면 안 됨
            print(f"  ! {path} 읽기 실패: {e}")
            continue
        if not ext.get("is_application_notice"):            # 출근부·선발 결과 같은 공지는 알릴 대상이 아님
            continue
        for s in ext.get("scholarships") or []:
            name = (s.get("name") or "").strip()
            if not name:
                continue
            source_url = ext.get("source_url") or ""
            req = s.get("requirements") or {}
            posts.append({
                "id": make_id(source_url, name),
                "status": s.get("status") or "확인 필요",   # 상태가 비어 있으면 안전한 쪽(확인 필요)으로
                "issues": list(s.get("issues") or []),
                "name": name,
                "organizer": (s.get("organizer") or "").strip(),
                "apply_start": s.get("apply_start"),
                "apply_end": s.get("apply_end"),
                "apply_url": clean_apply_url(s.get("apply_url")),
                "source_url": source_url,
                "source": ext.get("source"),
                "post_title": ext.get("title"),
                "posted_at": ext.get("posted_at"),
                "amount": s.get("amount"),
                "documents": list(s.get("documents") or []),
                "requirements": {
                    "grades": req.get("grades"),
                    "min_gpa": req.get("min_gpa"),
                    "gpa_scale": req.get("gpa_scale"),
                    "max_income_level": req.get("max_income_level"),
                    "departments": req.get("departments"),
                    "enrollment": req.get("enrollment"),
                    "residence": req.get("residence"),
                    "free_text": req.get("free_text"),
                },
            })
    return posts


def dedupe(posts: List[dict]) -> List[dict]:
    """이름·주최·마감일이 같은 항목은 하나로 합친다 (본부·학과가 같은 공고를 따로 올리는 경우).

    어느 쪽을 남길지는 실행마다 같아야 id가 흔들리지 않는다. 그래서 내용(status 등)이 아니라
    "먼저 게시된 글 → 원문 주소" 순으로 고정해서 고른다. 서류 목록만은 합쳐서 빠짐이 없게 한다.
    """
    ordered = sorted(posts, key=lambda p: (p.get("posted_at") or "9999", p.get("source_url") or "", p["name"]))
    kept: Dict[tuple, dict] = {}
    for p in ordered:
        key = (_norm(p["name"]), _norm(p["organizer"]), p.get("apply_end") or "")
        if key not in kept:
            kept[key] = p
            continue
        first = kept[key]
        for doc in p["documents"]:                          # 한쪽에만 적힌 서류도 놓치지 않게 합침
            if doc not in first["documents"]:
                first["documents"].append(doc)
        if not first.get("apply_url") and p.get("apply_url"):
            first["apply_url"] = p["apply_url"]
    return list(kept.values())


def is_expired(p: dict, today: date) -> bool:
    """목록에서 뺄지 판단한다.

    - 마감이 30일 넘게 지난 항목: 학생이 할 수 있는 일이 없다.
    - 마감일이 없는 항목: 언제 끝나는지 모르므로 게시일 기준 60일까지만 둔다.
      (게시일도 모르면 판단 근거가 없으니 남겨 둔다 — 놓치는 것이 더 나쁘다)
    """
    end = _parse_day(p.get("apply_end"))
    if end is not None:
        return end < today - timedelta(days=EXPIRE_AFTER_END_DAYS)
    posted = _parse_day(p.get("posted_at"))
    return posted is not None and posted < today - timedelta(days=NO_END_KEEP_DAYS)


def _content(p: dict) -> dict:
    return {k: v for k, v in p.items() if k not in NON_CONTENT_KEYS}


def merge_with_previous(current: List[dict], previous: List[dict], now: str, today: date) -> List[dict]:
    """직전 posts.json과 비교해 updated_at과 deleted를 정한다.

    - 내용이 같으면 직전 updated_at을 그대로 둔다 → 앱은 updated_at이 바뀐 항목만 알림을 다시 건다.
    - 직전에 있었는데 이번에 없으면 deleted=true로 남긴다 → 앱이 그 항목의 예약 알림을 취소할 수 있다.
    """
    prev_by_id = {p["id"]: p for p in previous}
    out: List[dict] = []
    seen_ids = set()
    for p in current:
        seen_ids.add(p["id"])
        old = prev_by_id.get(p["id"])
        p = dict(p, deleted=False)
        if old is not None and not old.get("deleted") and _content(old) == _content(p):
            p["updated_at"] = old.get("updated_at") or now
        else:                                               # 새 항목, 내용 변경, 삭제됐다가 되살아난 항목
            p["updated_at"] = now
        out.append(p)
    for old in previous:
        if old["id"] in seen_ids:
            continue
        if old.get("deleted"):                              # 이미 삭제 표시된 항목: 일정 기간만 유지
            deleted_on = _parse_day((old.get("updated_at") or "")[:10])
            if deleted_on is not None and deleted_on < today - timedelta(days=TOMBSTONE_KEEP_DAYS):
                continue
            out.append(old)
        else:
            out.append(dict(old, deleted=True, updated_at=now))
    return out


def build(data_dir: Path, now: Optional[datetime] = None, previous: Optional[dict] = None) -> dict:
    """posts.json 내용을 만들어 dict로 돌려준다 (저장은 write_outputs가 한다)."""
    now_dt = (now or datetime.now(KST)).astimezone(KST)
    now_s = now_dt.isoformat(timespec="seconds")
    today = now_dt.date()
    if previous is None:
        prev_path = data_dir / "public" / "posts.json"
        previous = json.loads(prev_path.read_text(encoding="utf-8")) if prev_path.exists() else {}
    prev_posts = [p for p in (previous or {}).get("posts", []) if p.get("id")]

    current = [p for p in dedupe(load_extracted(data_dir)) if not is_expired(p, today)]
    merged = merge_with_previous(current, prev_posts, now_s, today)
    # 만료 규칙은 삭제 표시된 항목에도 적용한다 (마감이 한참 지난 항목은 지울 알림도 없다)
    merged = [p for p in merged if not is_expired(p, today)]
    merged.sort(key=lambda p: (p.get("deleted", False), p.get("apply_end") or "9999-12-31", p["name"]))
    # generated_at은 내용이 그대로여도 매번 갱신한다: 앱의 "○○ 갱신" 문구가 "마지막으로 확인한 시각"을 뜻하게
    return {"version": VERSION, "generated_at": now_s, "posts": merged}


def write_outputs(result: dict, data_dir: Path, app_public: Optional[Path]) -> Path:
    out = data_dir / "public" / "posts.json"
    out.parent.mkdir(parents=True, exist_ok=True)
    tmp = out.with_suffix(".tmp")                           # 쓰다가 끊겨도 직전 파일이 깨지지 않게
    tmp.write_text(json.dumps(result, ensure_ascii=False, indent=1), encoding="utf-8")
    tmp.replace(out)
    if app_public is not None and app_public.is_dir():      # 개발용: 웹 미리보기가 바로 읽게 복사
        shutil.copyfile(out, app_public / "posts.json")
    return out


def run(data_dir: Path, app_public: Optional[Path] = None) -> Path:
    result = build(data_dir)
    out = write_outputs(result, data_dir, app_public)
    if app_public is not None:                              # Flutter 판 앱도 같은 목록을 쓰게 (웹 미리보기·APK에 묶을 목록)
        for d in flutter_copy_dirs():
            if d.is_dir():
                shutil.copyfile(out, d / "posts.json")
        write_flutter_seed(data_dir)
    live = [p for p in result["posts"] if not p["deleted"]]
    print(f"posts.json: 장학금 {len(live)}건 (삭제 표시 {len(result['posts']) - len(live)}건) → {out}")
    return out


def default_app_public() -> Path:
    return Path(__file__).resolve().parents[2] / "app" / "public"


def write_flutter_seed(data_dir: Path) -> None:
    """Flutter 판 개인용 빌드(폰이 직접 수집)가 처음 설치될 때 이어받을 수집 상태.

    이미 처리한 글 ID와 추출 결과를 넣어 두면, 폰이 첫 실행에 예전 글을 다시 받아 Gemini에 보내지 않는다.
    """
    assets = Path(__file__).resolve().parents[2] / "app_flutter" / "assets"
    if not assets.is_dir():
        return
    seen_path = data_dir / "state" / "seen.json"
    seen = json.loads(seen_path.read_text(encoding="utf-8")).get("pcu", {}) if seen_path.exists() else {}
    extracted = {}
    for path in sorted((data_dir / "extracted" / "pcu").glob("*.json")):
        try:
            ext = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        ext.pop("inputs", None)                             # 폰에는 필요 없는 기록
        extracted[str(ext.get("post_id") or path.stem)] = ext
    seed = {"seen": sorted(seen), "extracted": extracted}
    (assets / "seed_state.json").write_text(json.dumps(seed, ensure_ascii=False), encoding="utf-8")


def flutter_copy_dirs() -> list:
    root = Path(__file__).resolve().parents[2] / "app_flutter"
    return [root / "web", root / "assets"]


def main() -> None:
    p = argparse.ArgumentParser(description="posts.json 생성기")
    p.add_argument("--out", default="data", help="수집기·추출기와 같은 데이터 폴더")
    p.add_argument("--no-app-copy", action="store_true", help="app/public·app_flutter로 posts.json을 복사하지 않음")
    a = p.parse_args()
    run(Path(a.out), None if a.no_app_copy else default_app_public())


if __name__ == "__main__":
    main()
