"""posts.json 생성기 시험: CLAUDE.md 단계 1의 규칙을 하나씩 확인한다."""

from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path

from scholarship_crawler import pipeline
from scholarship_crawler.build import KST, build, clean_apply_url, make_id, write_outputs

NOW = datetime(2026, 11, 28, 18, 5, tzinfo=KST)


def sch(**kw) -> dict:
    base = {
        "name": "교내장학금", "organizer": "배재대학교", "apply_start": "2026-12-01", "apply_end": "2026-12-28",
        "apply_url": None, "amount": "100만원", "documents": ["신청서"], "status": "정상", "issues": [],
        "requirements": {"grades": [2, 3, 4], "min_gpa": 3.5, "gpa_scale": 4.5},
    }
    base.update(kw)
    return base


def write_ext(data: Path, post_id: str, scholarships: list, is_app: bool = True, posted_at: str = "2026-11-27") -> str:
    url = f"https://www.pcu.ac.kr/kor/article/scholarship/{post_id}"
    path = data / "extracted" / "pcu" / f"{post_id}.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps({
        "source": "pcu", "post_id": post_id, "title": f"공지 {post_id}", "posted_at": posted_at,
        "source_url": url, "is_application_notice": is_app, "scholarships": scholarships,
    }, ensure_ascii=False), encoding="utf-8")
    return url


def test_format_and_id(tmp_path):
    url = write_ext(tmp_path, "1", [sch()])
    out = build(tmp_path, now=NOW, previous={})
    assert out["version"] == 1 and out["generated_at"] == "2026-11-28T18:05:00+09:00"
    [p] = out["posts"]
    assert p["id"] == make_id(url, "교내장학금") and len(p["id"]) == 10
    assert p["deleted"] is False and p["updated_at"] == out["generated_at"]
    assert p["source_url"] == url and p["post_title"] == "공지 1" and p["posted_at"] == "2026-11-27"
    assert p["requirements"]["min_gpa"] == 3.5 and p["requirements"]["residence"] is None  # 빠진 칸은 null로 채움


def test_skips_non_application_notice(tmp_path):
    write_ext(tmp_path, "1", [sch()], is_app=False)
    assert build(tmp_path, now=NOW, previous={})["posts"] == []


def test_id_stable_when_content_changes(tmp_path):
    write_ext(tmp_path, "1", [sch()])
    a = build(tmp_path, now=NOW, previous={})["posts"][0]["id"]
    write_ext(tmp_path, "1", [sch(apply_end="2026-12-30", amount="200만원")])
    assert build(tmp_path, now=NOW, previous={})["posts"][0]["id"] == a


def test_dedupe_same_name_org_deadline(tmp_path):
    write_ext(tmp_path, "1", [sch(documents=["신청서"])], posted_at="2026-11-20")       # 본부 게시
    write_ext(tmp_path, "2", [sch(name="교내 장학금", documents=["성적증명서"])])        # 학과 게시 (공백만 다름)
    write_ext(tmp_path, "3", [sch(apply_end="2027-01-05")])                              # 마감이 다르면 별개
    posts = build(tmp_path, now=NOW, previous={})["posts"]
    assert len(posts) == 2
    first = [p for p in posts if p["apply_end"] == "2026-12-28"][0]
    assert first["source_url"].endswith("/1")                                            # 먼저 게시된 글을 남김
    assert first["documents"] == ["신청서", "성적증명서"]                                  # 서류는 합침


def test_updated_at_only_when_changed(tmp_path):
    write_ext(tmp_path, "1", [sch(), sch(name="희망장학금")])
    first = build(tmp_path, now=NOW, previous={})
    later = datetime(2026, 11, 29, 10, 0, tzinfo=KST)
    write_ext(tmp_path, "1", [sch(), sch(name="희망장학금", apply_end="2026-12-31")])
    second = {p["name"]: p for p in build(tmp_path, now=later, previous=first)["posts"]}
    assert second["교내장학금"]["updated_at"] == "2026-11-28T18:05:00+09:00"              # 그대로
    assert second["희망장학금"]["updated_at"] == "2026-11-29T10:00:00+09:00"              # 바뀜


def test_missing_item_marked_deleted(tmp_path):
    write_ext(tmp_path, "1", [sch(), sch(name="희망장학금")])
    first = build(tmp_path, now=NOW, previous={})
    write_ext(tmp_path, "1", [sch()])
    later = datetime(2026, 11, 29, 10, 0, tzinfo=KST)
    posts = {p["name"]: p for p in build(tmp_path, now=later, previous=first)["posts"]}
    assert posts["희망장학금"]["deleted"] is True
    assert posts["희망장학금"]["updated_at"] == "2026-11-29T10:00:00+09:00"
    assert posts["교내장학금"]["deleted"] is False


def test_deleted_then_restored(tmp_path):
    write_ext(tmp_path, "1", [sch()])
    first = build(tmp_path, now=NOW, previous={})
    (tmp_path / "extracted" / "pcu" / "1.json").unlink()
    gone = build(tmp_path, now=datetime(2026, 11, 29, tzinfo=KST), previous=first)
    assert gone["posts"][0]["deleted"] is True
    write_ext(tmp_path, "1", [sch()])
    back = build(tmp_path, now=datetime(2026, 11, 30, tzinfo=KST), previous=gone)["posts"][0]
    assert back["deleted"] is False and back["updated_at"].startswith("2026-11-30")


def test_expiry_rules(tmp_path):
    write_ext(tmp_path, "1", [
        sch(name="마감 29일 지남", apply_end="2026-10-30"),                              # 30일 안 → 남김
        sch(name="마감 31일 지남", apply_end="2026-10-28"),                              # 30일 넘음 → 뺌
    ])
    write_ext(tmp_path, "2", [sch(name="마감일 모름 최근", apply_end=None, status="확인 필요")], posted_at="2026-10-01")  # 58일 → 남김
    write_ext(tmp_path, "3", [sch(name="마감일 모름 오래됨", apply_end=None, status="확인 필요")], posted_at="2026-09-28")  # 61일 → 뺌
    names = {p["name"] for p in build(tmp_path, now=NOW, previous={})["posts"]}
    assert names == {"마감 29일 지남", "마감일 모름 최근"}


def test_sorted_by_deadline_and_written(tmp_path):
    write_ext(tmp_path, "1", [sch(name="B", apply_end="2027-01-10"), sch(name="A", apply_end="2026-12-05")])
    app_public = tmp_path / "app_public"
    app_public.mkdir()
    out = build(tmp_path, now=NOW, previous={})
    assert [p["name"] for p in out["posts"]] == ["A", "B"]
    path = write_outputs(out, tmp_path, app_public)
    assert json.loads(path.read_text(encoding="utf-8")) == out
    assert (app_public / "posts.json").read_text(encoding="utf-8") == path.read_text(encoding="utf-8")


def test_pipeline_without_key_builds(tmp_path, monkeypatch, capsys):
    monkeypatch.delenv("GEMINI_API_KEY", raising=False)
    monkeypatch.delenv("GOOGLE_API_KEY", raising=False)
    monkeypatch.delenv("GITHUB_ACTIONS", raising=False)
    write_ext(tmp_path, "1", [sch()])
    assert pipeline.main(["--out", str(tmp_path), "--skip-crawl", "--no-app-copy"]) == 0
    assert "GEMINI_API_KEY가 없어" in capsys.readouterr().out
    assert len(json.loads((tmp_path / "public" / "posts.json").read_text(encoding="utf-8"))["posts"]) == 1


def test_release_for_retry(tmp_path):
    (tmp_path / "raw" / "pcu" / "7").mkdir(parents=True)
    (tmp_path / "raw" / "pcu" / "7" / "meta.json").write_text("{}", encoding="utf-8")
    seen = tmp_path / "state" / "seen.json"
    seen.parent.mkdir(parents=True)
    seen.write_text(json.dumps({"pcu": {"7": "t", "8": "t"}}), encoding="utf-8")
    pending = pipeline.unextracted_posts(tmp_path)
    assert pending == [("pcu", "7")]
    for _ in range(pipeline.MAX_EXTRACT_ATTEMPTS - 1):                                   # 다시 받도록 풀어 줌
        seen.write_text(json.dumps({"pcu": {"7": "t", "8": "t"}}), encoding="utf-8")
        pipeline.release_for_retry(tmp_path, pending)
        assert json.loads(seen.read_text(encoding="utf-8")) == {"pcu": {"8": "t"}}
    seen.write_text(json.dumps({"pcu": {"7": "t", "8": "t"}}), encoding="utf-8")
    pipeline.release_for_retry(tmp_path, pending)                                        # 한도에 닿으면 포기 (본 글로 둠)
    assert "7" in json.loads(seen.read_text(encoding="utf-8"))["pcu"]


def test_clean_apply_url():
    # 마크다운 링크는 괄호 안 주소만
    assert clean_apply_url("[한국장학재단](https://www.kosaf.go.kr)") == "https://www.kosaf.go.kr"
    assert clean_apply_url("[신청](www.rhof.or.kr/apply)") == "https://www.rhof.or.kr/apply"
    # http가 없으면 https:// 를 붙인다
    assert clean_apply_url("www.rhof.or.kr") == "https://www.rhof.or.kr"
    assert clean_apply_url("  forms.gle/abc ") == "https://forms.gle/abc"
    # 이미 주소면 그대로 (http도 유지)
    assert clean_apply_url("http://www.kosaf.go.kr") == "http://www.kosaf.go.kr"
    assert clean_apply_url("HTTPS://Example.com/a") == "HTTPS://Example.com/a"
    # 주소가 아니면 None → 앱이 원문 공지를 연다
    assert clean_apply_url(None) is None
    assert clean_apply_url("") is None
    assert clean_apply_url("학교 홈페이지") is None
    assert clean_apply_url("방문 제출") is None


def test_build_cleans_apply_url(tmp_path):
    data = tmp_path / "data"
    write_ext(data, "1", [sch(name="가", apply_url="www.rhof.or.kr"),
                          sch(name="나", apply_url="[재단](https://a.or.kr/x)")])
    posts = {p["name"]: p for p in build(data, now=NOW)["posts"]}
    assert posts["가"]["apply_url"] == "https://www.rhof.or.kr"
    assert posts["나"]["apply_url"] == "https://a.or.kr/x"
