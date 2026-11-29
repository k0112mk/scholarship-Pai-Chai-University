"""추출기 시험: HWP·HWPX 글자 추출, 검증 규칙, 가짜 Gemini 응답으로 전체 흐름."""  # 파일 설명

from __future__ import annotations                          # 3.9 호환

import json                                                 # 결과 파일 읽기
import struct                                               # 가짜 HWP 레코드 만들기
import zipfile                                              # 가짜 HWPX 만들기
from pathlib import Path                                    # 경로

from scholarship_crawler.docs import para_texts, hwpx_text  # 시험 대상: HWP 레코드 해석, HWPX 추출
from scholarship_crawler.extract import validate, date_in_text, run  # 시험 대상: 검증, 날짜 찾기, 전체 실행
from scholarship_crawler.schema import Extraction, Scholarship  # 양식
from datetime import date                                   # 날짜


def record(tag: int, payload: bytes) -> bytes:              # HWP 레코드 하나를 만드는 함수 (머리 4바이트 + 내용)
    return struct.pack("<I", tag | (len(payload) << 20)) + payload  # 아래 10비트 종류, 위 12비트 크기


def test_hwp_para_text_skips_controls():                    # 문단 글자에서 제어 문자를 빼고 읽는지
    tab = struct.pack("<H", 9) + b"\x00" * 14               # 탭 제어 문자 (8글자 크기)
    table = struct.pack("<H", 11) + b"\x00" * 14            # 표 제어 문자 (8글자 크기, 글자로 남기지 않음)
    para = "신청기간:".encode("utf-16-le") + tab + "12.28".encode("utf-16-le") + table + "\r".encode("utf-16-le")  # 문단 내용
    data = record(66, b"\x00" * 8) + record(67, para) + record(67, "제출서류".encode("utf-16-le"))  # 다른 레코드 + 문단 2개
    assert para_texts(data) == "신청기간:\t12.28\n제출서류"     # 탭은 남고 표 제어는 빠짐


def test_hwpx_text(tmp_path):                               # HWPX에서 문단 글자를 읽는지
    xml = ('<hs:sec xmlns:hs="s" xmlns:hp="p"><hp:p><hp:run><hp:t>장학금 안내</hp:t></hp:run></hp:p>'  # 첫 문단
           '<hp:p><hp:run><hp:t>마감 12월 28일</hp:t></hp:run></hp:p></hs:sec>')  # 둘째 문단
    path = tmp_path / "a.hwpx"                               # 가짜 파일 경로
    with zipfile.ZipFile(path, "w") as z:                    # ZIP 만들기
        z.writestr("Contents/section0.xml", xml)             # 본문 구역 넣기
    assert hwpx_text(path) == "장학금 안내\n마감 12월 28일"      # 두 문단이 줄바꿈으로


def sch(**kw) -> Scholarship:                               # 시험용 장학금 하나를 만드는 함수
    base = dict(name="교내장학금", organizer="배재대학교", apply_start="2026-12-01", apply_end="2026-12-28",  # 기본값
                evidence="신청기간: 2026.12.1.(화) ~ 12.28.(월)", confidence=0.9)  # 근거 문장과 확신도
    base.update(kw)                                          # 바꿀 값 덮어쓰기
    return Scholarship(**base)                               # 객체 생성


def test_validate_rules():                                  # 검증 규칙
    assert validate(sch(), "2026-11-27") == []               # 정상
    assert "마감일 없음" in validate(sch(apply_end=None), "2026-11-27")  # 마감일 없음
    assert "마감일이 게시일보다 앞섬" in validate(sch(apply_end="2025-12-28", evidence="12.28"), "2026-11-27")  # 연도 오류
    assert "근거 문장에 마감일이 없음" in validate(sch(evidence="자세한 내용은 첨부 참조"), "2026-11-27")  # 근거 없음
    assert any(i.startswith("확신도 낮음") for i in validate(sch(confidence=0.5), "2026-11-27"))  # 확신도 낮음


def test_date_in_text_formats():                            # 여러 날짜 표기를 알아보는지
    d = date(2027, 1, 7)                                     # 1월 7일
    for t in ["~1.7.", "2027. 1. 7.", "1월 7일", "01-07", "(26.11.24 ~ 27.01.07)"]:  # 공지에 나오는 표기들
        assert date_in_text(d, t), t                         # 모두 찾아야 함
    assert not date_in_text(d, "11.17")                      # 11월 17일은 아님


class FakeModels:                                            # client.models 흉내
    def __init__(self, reply: dict):                         # 돌려줄 답
        self.reply, self.calls = reply, []                   # 답과 호출 기록

    def generate_content(self, model, contents, config):     # 실제 SDK와 같은 이름의 함수
        self.calls.append(contents)                          # 보낸 내용 기록
        return type("R", (), {"text": json.dumps(self.reply, ensure_ascii=False)})()  # .text를 가진 가짜 응답


def test_run_end_to_end(tmp_path):                          # 수집 결과 → 추출 → 저장 전체 흐름
    post = tmp_path / "raw" / "pcu" / "1980624953"            # 가짜 수집 폴더
    (post / "files").mkdir(parents=True)                     # 첨부 폴더
    (post / "files" / "01_안내.pdf").write_bytes(b"%PDF-1.4 fake")  # 가짜 PDF
    with zipfile.ZipFile(post / "files" / "02_신청서.hwpx", "w") as z:  # 가짜 HWPX
        z.writestr("Contents/section0.xml", '<s xmlns:hp="p"><hp:p><hp:t>신청서 양식</hp:t></hp:p></s>')  # 내용
    meta = {"list": {"source": "pcu", "post_id": "1980624953", "title": "2027-1학기 교내장학금 신청 안내", "url": "https://x/1",  # 목록 정보
                     "posted_at": "2026-11-27", "author": "학생처장", "pinned": True},  # 게시일 등
            "detail": {"body_text": "", "body_images": ["https://x/a.png"],  # 상세 정보
                       "attachments": [{"name": "안내.pdf", "url": "u1", "saved_path": "raw/pcu/1980624953/files/01_안내.pdf"},  # PDF 첨부
                                       {"name": "신청서.hwpx", "url": "u2", "saved_path": "raw/pcu/1980624953/files/02_신청서.hwpx"}]}}  # HWPX 첨부
    (post / "meta.json").write_text(json.dumps(meta, ensure_ascii=False), encoding="utf-8")  # 저장
    reply = Extraction(is_application_notice=True, scholarships=[sch(), sch(name="한가족장학금", evidence="별도 공지")]).model_dump()  # 가짜 Gemini 답: 정상 1, 근거 없음 1
    client = type("C", (), {"models": FakeModels(reply)})()   # 가짜 클라이언트
    written = run(tmp_path, "test-model", force=False, limit=None, dry_run=False, client=client, http=object())  # 실행
    assert len(written) == 1                                 # 결과 파일 1개
    out = json.loads(written[0].read_text(encoding="utf-8"))  # 결과 읽기
    assert [s["status"] for s in out["scholarships"]] == ["정상", "확인 필요"]  # 두 번째는 검증에 걸림
    assert [i["as"] for i in out["inputs"]] == ["file", "text"]  # PDF는 파일째, HWPX는 글자로 보냄
    sent = client.models.calls[0]                            # 실제로 보낸 내용
    assert isinstance(sent[-1], str) and "게시일: 2026-11-27" in sent[-1]  # 지시문이 맨 끝
    assert run(tmp_path, "test-model", force=False, limit=None, dry_run=False, client=client, http=object()) == []  # 다시 돌리면 건너뜀
