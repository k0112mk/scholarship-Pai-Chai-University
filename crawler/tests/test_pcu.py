"""배재대 소스 파서와 수집 흐름 시험 (네트워크 없이 가짜 HTML로)."""  # 파일 설명
 
from __future__ import annotations                          # 3.9에서도 "str | None" 같은 타입 표기를 쓸 수 있게 함 (표기를 바로 계산하지 않음)
 
import json                                                 # 저장된 meta.json 읽기
from datetime import date                                   # 기준 날짜 고정
from pathlib import Path                                    # 픽스처 경로
 
from scholarship_crawler.sources.pcu import PcuScholarship  # 시험 대상 소스
from scholarship_crawler.run import run                     # 시험 대상 실행 함수
 
FIX = Path(__file__).parent / "fixtures"                    # 가짜 HTML이 있는 폴더
SRC = PcuScholarship()                                      # 소스 객체 하나
 
 
def read(name: str) -> str:                                 # 픽스처 파일을 읽는 함수
    return (FIX / name).read_text(encoding="utf-8")         # UTF-8 글자로 반환
 
 
def test_parse_real_list_page():                            # 실제 사이트에서 받은 목록 1쪽 HTML로 시험
    items = SRC.parse_list(read("pcu_list_real.html"))      # 실제 HTML 읽기
    assert len(items) == 13                                  # 고정 공지 3건 + 일반 글 10건
    assert [i.pinned for i in items[:4]] == [True, True, True, False]  # 앞 3건만 고정 공지
    first, normal = items[0], items[3]                       # 첫 고정 공지와 첫 일반 글
    assert first.post_id == "1980624953"                     # article.view('1980624953')
    assert first.title == "2027-1학기 교내장학금 신청 안내(12/1~28)"  # 제목 앞뒤 공백·줄바꿈 정리됨
    assert (first.posted_at, first.author, first.views) == ("2026-11-27", "학생처장", 147)  # 날짜·작성자·조회수
    assert first.attachment_types == ["pdf"]                 # 첨부 형식
    assert normal.post_id == "1972437257" and normal.attachment_types == ["hwp"]  # 보내 주신 상세 글과 같은 ID
    assert not items[2].has_attachment                       # 국가장학금 1차 공지는 첨부 없음
    assert items[-1].title.startswith("[한국장학재단] 2026년 2학기 푸른등대")  # 마지막 줄까지 읽음
 
 
def test_parse_list_finds_ids_in_all_three_forms():         # onclick, data-*, href 세 가지 형태 모두 ID를 찾는지
    items = SRC.parse_list(read("pcu_list_p1.html"))        # 1쪽 읽기
    assert [i.post_id for i in items] == ["1972430001", "1972437257", "1972430003"]  # 세 글 ID가 순서대로
    assert items[0].pinned and not items[1].pinned          # 첫 줄만 고정 공지
    assert items[1].posted_at == "2026-11-26"               # 작성일
    assert items[1].author == "학생복지팀"                     # 작성 부서
    assert items[2].views == 1196                           # "1,196" → 1196
    assert items[1].has_attachment and not items[2].has_attachment  # 첨부 표시 유무
    assert items[1].url.startswith("https://www.pcu.ac.kr/kor/article/scholarship/1972437257?mno=")  # 상세 주소 (사이트 형식)
 
 
def test_parse_detail_body_images_attachments_department():  # 상세에서 이미지·첨부·부서를 뽑는지
    d = SRC.parse_detail(read("pcu_detail.html"), SRC.detail_url("1972437257"))  # 상세 읽기
    assert d.body_images == ["https://www.pcu.ac.kr/upload/i97c8910e55b74a51a0f18c4220bd90371.png"]  # 본문 이미지 1장
    assert [a.url.rsplit("/", 1)[-1] for a in d.attachments] == ["9a9d", "778b", "1305"]  # 미리보기 링크는 빠지고 3개
    assert d.attachments[0].name.endswith(".hwp")           # "(52KB)" 크기 표시가 지워짐
    assert d.department is None                              # 페이지 하단 담당부서는 게시판 관리 부서라 읽지 않음
 
 
def test_attachment_name_from_text_before_button():        # 링크 글자가 "다운로드"일 때 앞쪽 파일 이름을 쓰는지
    html = ('<li class="filebox"><ul><li><span>2027 교내장학 안내.pdf</span>'   # 실제 사이트처럼 이름과 버튼이 따로 있음
            '<a title="첨부파일 다운로드" href="/attach/h1/f1" href="#">다운로드</a>'  # 중복 href, 버튼 글자
            '<a href="/attach/preview/h1/f1">미리보기</a></li></ul></li>')            # 미리보기 링크
    d = SRC.parse_detail(html, SRC.detail_url("1"))           # 상세로 읽기
    assert [(a.name, a.url.rsplit("/", 1)[-1]) for a in d.attachments] == [("2027 교내장학 안내.pdf", "f1")]  # 이름과 주소
 
 
class FakeClient:                                            # 실제 사이트 대신 픽스처를 돌려주는 가짜 클라이언트
    def __init__(self):                                      # 생성자
        self.calls: list[str] = []                           # 요청한 주소 기록
 
    def get(self, url, params=None, headers=None):           # PoliteClient.get과 같은 모양
        self.calls.append(url + (f"?pageIndex={params['pageIndex']}" if params else ""))  # 요청 기록
        if params:                                           # 목록 요청이면
            page = params["pageIndex"]                       # 몇 쪽인지
            body = read(f"pcu_list_p{page}.html") if page <= 2 else "<html></html>"  # 1·2쪽만 있고 그 뒤는 빈 쪽
        elif "/attach/" in url:                              # 첨부 요청이면
            body = "FILE"                                    # 가짜 파일 내용
        else:                                                # 상세 요청이면
            body = read("pcu_detail.html")                   # 같은 상세 픽스처
        return type("R", (), {"text": body, "content": body.encode()})()  # .text와 .content를 가진 가짜 응답
 
 
def test_first_run_then_second_run(tmp_path):               # 첫 실행과 두 번째 실행 흐름
    client = FakeClient()                                    # 가짜 클라이언트
    saved = run(tmp_path, max_pages=3, first_pages=5, first_days=60, download=True, client=client, today=date(2026, 11, 28))  # 첫 실행
    ids = sorted(p.name for p in saved)                      # 저장된 글 ID들
    assert ids == ["1972420004", "1972430001", "1972430003", "1972437257"]  # 고정 공지는 한 번만, 3월 글은 기간 밖이라 제외
    seen = json.loads((tmp_path / "state" / "seen.json").read_text(encoding="utf-8"))["pcu"]  # 처리 기록
    assert "1972100005" in seen                              # 오래된 글도 처리한 것으로 기록 (다음에 또 보지 않게)
    meta = json.loads((tmp_path / "raw" / "pcu" / "1972437257" / "meta.json").read_text(encoding="utf-8"))  # 저장 내용
    assert meta["detail"]["attachments"][0]["saved_path"].startswith("raw/pcu/1972437257/files/01_")  # 첨부 저장 경로
    assert (tmp_path / meta["detail"]["attachments"][0]["saved_path"]).read_bytes() == b"FILE"  # 첨부 파일이 실제로 저장됨
 
    client2 = FakeClient()                                   # 두 번째 실행용 새 클라이언트
    saved2 = run(tmp_path, max_pages=3, first_pages=5, first_days=60, download=True, client=client2, today=date(2026, 11, 28))  # 두 번째 실행
    assert saved2 == []                                      # 새 글이 없으니 아무것도 저장하지 않음
    assert client2.calls == ["https://www.pcu.ac.kr/kor/article/scholarship?pageIndex=1"]  # 1쪽만 보고 바로 멈춤
 