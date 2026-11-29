"""배재대학교 장학공지 게시판 소스 (https://www.pcu.ac.kr/kor/article/scholarship)."""  # 파일 설명
 
from __future__ import annotations                          # 3.9에서도 "str | None" 같은 타입 표기를 쓸 수 있게 함 (표기를 바로 계산하지 않음)
 
import re                                                   # 글 ID·날짜를 찾는 정규식
from urllib.parse import urljoin                            # 상대 주소를 전체 주소로 바꾸는 함수
from bs4 import BeautifulSoup, Tag                          # HTML을 읽어 태그를 찾는 라이브러리
 
from ..models import ListItem, PostDetail, Attachment       # 수집기 공통 데이터 모양
 
BASE = "https://www.pcu.ac.kr"                               # 학교 사이트 주소
LIST_URL = BASE + "/kor/article/scholarship"                 # 장학공지 목록 주소 (?pageIndex=N 으로 쪽 이동)
 
ID_IN_URL = re.compile(r"/scholarship/(\d{6,})")             # 주소 안의 글 ID 패턴: .../scholarship/1972437257
ID_IN_ATTR = re.compile(r"(\d{8,})")                         # onclick·data 속성 안의 긴 숫자 (ID 후보)
DATE = re.compile(r"\d{4}-\d{2}-\d{2}")                      # 날짜 패턴: 2026-11-26
SIZE_SUFFIX = re.compile(r"\s*\(\s*[\d.,]+\s*[KMG]?B\s*\)\s*$", re.I)  # 파일명 뒤 "(123KB)" 같은 크기 표시
FILE_NAME = re.compile(r"([^\n/\\]+?\.(?:pdf|hwpx?|docx?|xlsx?|pptx?|zip|jpe?g|png|gif|txt))", re.I)  # 확장자로 끝나는 파일 이름
GENERIC_LABELS = {"", "다운로드", "미리보기", "내려받기", "download"}  # 파일 이름이 아닌 버튼 글자들
BODY_CLASS = re.compile(r"(view|board|bbs|article).*(cont|body|txt|detail)|(cont|body).*view", re.I)  # 본문 영역으로 보이는 class/id 이름
 
 
class PcuScholarship:                                       # 배재대 장학공지 소스 하나를 담당하는 클래스
    name = "pcu"                                            # 저장 폴더·상태 파일에서 쓰는 소스 이름
    label = "배재대학교 장학공지"                               # 사람이 읽는 소스 이름
 
    def list_url(self, page: int) -> tuple[str, dict]:      # 목록 N쪽을 요청할 주소와 매개변수를 돌려주는 함수
        return LIST_URL, {"pageIndex": page}                 # 예: .../scholarship?pageIndex=2
 
    def detail_url(self, post_id: str) -> str:              # 글 ID로 상세 주소를 만드는 함수
        return f"{LIST_URL}/{post_id}?mno=&pageIndex=1&searchCondition=&searchKeyword="  # 사이트가 쓰는 형식 그대로 (쿼리가 없으면 글이 안 열릴 수 있음)
 
    # ---------- 목록 쪽 ----------
    def parse_list(self, html: str) -> list[ListItem]:      # 목록 HTML에서 글 줄들을 뽑는 함수
        soup = BeautifulSoup(html, "html.parser")           # HTML 문자열을 탐색 가능한 구조로 바꿈
        lis = [li for li in soup.select("div.notice_list li") if "thead" not in li.get("class", [])]  # 실제 구조: <div class="notice_list"><ul><li>, 머리줄(li.thead)은 제외
        if lis:                                              # 이 구조로 글 줄을 찾았으면
            items = [self._li_to_item(li) for li in lis]     # 줄마다 ListItem으로 변환 (ID가 없으면 None)
            return [i for i in items if i is not None]       # None을 빼고 반환
        rows = soup.select("table tbody tr") or soup.select("table tr")  # 예비용: 사이트가 표 구조로 바뀌었을 때
        items: list[ListItem] = []                           # 결과를 담을 목록
        for tr in rows:                                      # 줄마다 반복
            cells = tr.find_all("td")                        # 줄 안의 칸들
            if len(cells) < 3:                               # 칸이 너무 적으면 (머리줄, "글이 없습니다" 줄 등)
                continue                                     # 건너뜀
            post_id = self._find_id(tr)                      # 이 줄에서 글 ID 찾기
            if not post_id:                                  # ID가 없으면 열 수 없는 줄이므로
                continue                                     # 건너뜀
            items.append(self._row_to_item(tr, cells, post_id))  # 줄을 ListItem으로 바꿔 추가
        return items                                         # 이번 쪽의 글 목록 반환
 
    def _li_to_item(self, li: Tag) -> ListItem | None:      # 실제 목록 구조의 <li> 한 줄을 ListItem으로 바꾸는 함수
        post_id = self._find_id(li)                          # onclick="article.view('1972437257')" 에서 ID 찾기
        if not post_id:                                      # ID가 없으면 열 수 없는 줄이므로
            return None                                      # 버림
        def text(cls: str) -> str:                           # <p class="cls"> 의 글자를 꺼내는 작은 함수
            p = li.select_one(f"p.{cls}")                    # 해당 class의 <p> 찾기
            return _clean(p.get_text()) if p else ""         # 있으면 공백 정리한 글자, 없으면 빈 문자열
        number = text("no")                                  # 번호 칸: "1157" 또는 "[ 공지 ]"
        types = [i["data-type"] for i in li.select("p.file_atch i[data-type]")]  # 첨부 아이콘의 형식들 (pdf, hwp …)
        return ListItem(                                     # 결과 객체 만들기
            source=self.name,                                # 소스 이름
            post_id=post_id,                                 # 글 ID
            title=text("subject"),                           # 제목 칸 (<p class="subject"> 안 <strong>)
            url=self.detail_url(post_id),                    # 상세 주소
            posted_at=text("date") or None,                  # 등록일 칸
            author=text("writer") or None,                   # 작성자 칸 (예: 학생복지팀, 배재장학재단)
            views=_to_int(text("counter")),                  # 조회수 칸
            pinned="notice" in li.get("class", []) or not number.isdigit(),  # <li class="notice"> 이거나 번호가 숫자가 아니면 고정 공지
            has_attachment=bool(types),                      # 첨부 아이콘이 하나라도 있으면 True
            attachment_types=types,                          # 첨부 형식 목록
        )                                                    # 객체 생성 끝
 
    def _find_id(self, tr: Tag) -> str | None:              # 한 줄에서 글 ID를 찾는 함수
        for a in tr.find_all("a", href=True):                # 1순위: href 안에 /scholarship/숫자 가 있는지
            m = ID_IN_URL.search(a["href"])                  # 패턴 검사
            if m:                                            # 찾았으면
                return m.group(1)                            # 숫자 부분 반환
        for tag in [tr, *tr.find_all(True)]:                 # 2순위: 줄과 그 안 모든 태그의 속성 살펴보기
            for attr, value in tag.attrs.items():            # 속성 이름과 값마다
                if attr == "onclick" or attr.startswith("data-"):  # 클릭 처리나 data-* 속성만 대상
                    text = " ".join(value) if isinstance(value, list) else str(value)  # 값이 목록이면 이어 붙임
                    m = ID_IN_URL.search(text) or ID_IN_ATTR.search(text)  # 주소 형태 또는 긴 숫자 찾기
                    if m:                                    # 찾았으면
                        return m.group(1)                    # 숫자 반환
        return None                                          # 끝까지 없으면 None
 
    def _row_to_item(self, tr: Tag, cells: list[Tag], post_id: str) -> ListItem:  # 줄 하나를 ListItem으로 바꾸는 함수
        number = _clean(cells[0].get_text())                 # 첫 칸: 번호 또는 "[ 공지 ]"
        link = tr.find("a")                                  # 제목 링크
        title = _clean(link.get_text()) if link else _clean(cells[1].get_text())  # 링크 글자를 제목으로, 없으면 둘째 칸
        date_idx = next((i for i, c in enumerate(cells) if DATE.fullmatch(_clean(c.get_text()))), None)  # 날짜만 있는 칸의 위치
        posted_at = _clean(cells[date_idx].get_text()) if date_idx is not None else _first_date(tr.get_text(" "))  # 작성일
        author = _clean(cells[date_idx + 1].get_text()) if date_idx is not None and date_idx + 1 < len(cells) else None  # 날짜 다음 칸 = 작성 부서
        views = _to_int(cells[date_idx + 2].get_text()) if date_idx is not None and date_idx + 2 < len(cells) else None  # 그다음 칸 = 조회수
        last = cells[-1]                                     # 마지막 칸 = 첨부 표시 칸
        attach_hint = last.get_text() + " ".join(img.get("alt", "") for img in last.find_all("img"))  # 글자와 아이콘 설명 모으기
        return ListItem(                                     # 결과 객체 만들기
            source=self.name,                                # 소스 이름
            post_id=post_id,                                 # 글 ID
            title=title,                                     # 제목
            url=self.detail_url(post_id),                    # 상세 주소
            posted_at=posted_at,                             # 작성일
            author=author or None,                           # 작성 부서 (빈 문자열이면 None)
            views=views,                                     # 조회수
            pinned=not number.isdigit(),                     # 번호가 숫자가 아니면 고정 공지
            has_attachment=("첨부" in attach_hint) or bool(last.find("img")),  # 첨부 글자나 아이콘이 있으면 True
        )                                                    # 객체 생성 끝
 
    # ---------- 상세 쪽 ----------
    def parse_detail(self, html: str, page_url: str) -> PostDetail:  # 상세 HTML에서 본문·첨부를 뽑는 함수
        soup = BeautifulSoup(html, "html.parser", on_duplicate_attribute="ignore")  # 같은 속성이 두 번 나오면 첫 번째 값 유지 (첨부 링크가 href="/attach/…" href="#" 로 되어 있음)
        body = soup.select_one("li.content div.contents") or _find_body(soup)  # 실제 본문 영역 <li class="content"><div class="contents">, 없으면 추측으로 찾기
        scope = body or soup                                 # 본문을 못 찾으면 페이지 전체에서 이미지 찾기
        images = [urljoin(page_url, img["src"]) for img in scope.find_all("img", src=True) if "/upload/" in img["src"]]  # 업로드된 본문 이미지만
        return PostDetail(                                   # 결과 객체 만들기
            body_text=_clean_block(body.get_text("\n")) if body else "",  # 본문 글자 (줄바꿈 유지)
            body_images=list(dict.fromkeys(images)),         # 순서를 지키며 중복 이미지 제거
            attachments=_find_attachments(soup, page_url),   # 첨부파일 목록
            department=None,                                 # 페이지 하단 "담당부서"는 게시판 관리 부서라 글마다 같으므로 쓰지 않음
        )                                                    # 객체 생성 끝
 
 
# ---------- 도우미 함수 ----------
def _clean(text: str) -> str:                               # 앞뒤 공백과 여러 칸 공백을 정리하는 함수
    return re.sub(r"\s+", " ", text or "").strip()           # 공백 덩어리를 한 칸으로, 양끝 공백 제거
 
 
def _clean_block(text: str) -> str:                         # 여러 줄 글에서 빈 줄을 정리하는 함수
    lines = [_clean(line) for line in text.splitlines()]     # 줄마다 공백 정리
    return "\n".join(line for line in lines if line)         # 빈 줄은 빼고 다시 이어 붙임
 
 
def _first_date(text: str) -> str | None:                   # 글 안에서 첫 번째 날짜를 찾는 함수
    m = DATE.search(text)                                    # 날짜 패턴 검색
    return m.group(0) if m else None                         # 찾으면 날짜, 없으면 None
 
 
def _to_int(text: str) -> int | None:                       # "1,387" 같은 글자를 숫자로 바꾸는 함수
    digits = re.sub(r"[^\d]", "", text or "")                # 숫자 외 글자 제거
    return int(digits) if digits else None                   # 숫자가 남으면 정수로, 없으면 None
 
 
def _find_body(soup: BeautifulSoup) -> Tag | None:          # 상세 페이지에서 본문 영역을 고르는 함수
    candidates = [t for t in soup.find_all(True) if BODY_CLASS.search(" ".join(t.get("class", [])) + " " + (t.get("id") or ""))]  # 본문처럼 보이는 이름의 태그들
    candidates = [t for t in candidates if not t.find("a", href=re.compile(r"/attach/"))] or candidates  # 첨부 목록까지 감싸는 큰 상자는 가능하면 제외
    if not candidates:                                       # 후보가 없으면
        return None                                          # 본문을 못 찾은 것으로 처리
    return max(candidates, key=lambda t: len(t.get_text(strip=True)) + 200 * len(t.find_all("img")))  # 글자·이미지가 가장 많은 후보 선택
 
 
def _find_attachments(soup: BeautifulSoup, page_url: str) -> list[Attachment]:  # 첨부파일 링크를 모으는 함수
    found: dict[str, Attachment] = {}                        # 주소별로 하나씩만 담는 사전
    for a in soup.find_all("a", href=True):                  # 페이지의 모든 링크 중
        url = urljoin(page_url, a["href"])                   # 전체 주소로 변환
        if "/attach/" not in url or "/attach/preview/" in url:  # 다운로드 링크가 아니거나 미리보기 링크면
            continue                                         # 건너뜀
        name = SIZE_SUFFIX.sub("", _clean(a.get_text()))       # 링크 글자 (크기 표시 제거)
        if name.lower() in GENERIC_LABELS or not FILE_NAME.search(name):  # 글자가 "다운로드" 같은 버튼 이름이면
            name = _name_before(a) or url.rsplit("/", 1)[-1]   # 링크 바로 앞에 적힌 파일 이름을 찾고, 없으면 주소 끝 해시
        found.setdefault(url, Attachment(name=name, url=url))  # 처음 본 주소만 추가
    return list(found.values())                              # 첨부 목록 반환
 
 
def _name_before(a: Tag) -> str | None:                    # 링크 앞쪽 글자에서 가장 가까운 파일 이름을 찾는 함수
    for text in a.find_all_previous(string=True, limit=40):   # 링크 바로 앞 글자 조각부터 거꾸로 40개까지
        m = FILE_NAME.search(_clean(str(text)))               # 확장자로 끝나는 이름이 있는지
        if m:                                                 # 찾았으면
            return m.group(1).strip()                         # 그 이름 반환
    return None                                               # 못 찾으면 None
 
 
def _find_department(soup: BeautifulSoup) -> str | None:    # "담당부서" 글자 옆의 부서명을 찾는 함수
    text = soup.get_text("\n")                               # 페이지 글자를 줄 단위로
    m = re.search(r"담당부서\s*[:：]?\s*\n?\s*([^\n]+)", text)  # "담당부서" 다음에 오는 한 줄
    return _clean(m.group(1)) if m else None                 # 찾으면 정리해서 반환
 