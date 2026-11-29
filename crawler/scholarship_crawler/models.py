"""수집기 안에서 주고받는 데이터 모양 정의."""  # 파일 설명

from __future__ import annotations                          # 3.9에서도 "str | None" 같은 타입 표기를 쓸 수 있게 함 (표기를 바로 계산하지 않음)

from dataclasses import dataclass, field, asdict           # 간단한 데이터 클래스를 만드는 도구


@dataclass                                                  # 아래 클래스를 데이터 보관용으로 만듦
class ListItem:                                             # 게시판 목록의 글 한 줄
    source: str                                             # 어느 소스에서 왔는지 (예: "pcu")
    post_id: str                                            # 글 고유 ID (예: "1972437257"), 새 글 판단 기준
    title: str                                              # 글 제목
    url: str                                                # 상세 페이지 주소
    posted_at: str | None = None                            # 작성일 "YYYY-MM-DD", 못 찾으면 None
    author: str | None = None                               # 작성 부서 (예: "학생복지팀")
    views: int | None = None                                # 조회수
    pinned: bool = False                                    # 고정 공지 여부 (모든 쪽에 반복해서 나옴)
    has_attachment: bool = False                            # 목록에 첨부 표시가 있는지
    attachment_types: list[str] = field(default_factory=list)  # 목록에 표시된 첨부 형식 (예: ["pdf"], ["hwp"])


@dataclass                                                  # 데이터 보관용 클래스
class Attachment:                                           # 첨부파일 하나
    name: str                                               # 파일 이름 (예: "선발공고.hwp")
    url: str                                                # 다운로드 주소
    saved_path: str | None = None                           # 내려받은 뒤 저장한 위치, 아직이면 None


@dataclass                                                  # 데이터 보관용 클래스
class PostDetail:                                           # 상세 페이지에서 읽은 내용
    body_text: str                                          # 본문 글자 (이미지만 있으면 빈 문자열)
    body_images: list[str] = field(default_factory=list)   # 본문에 들어 있는 이미지 주소 목록
    attachments: list[Attachment] = field(default_factory=list)  # 첨부파일 목록
    department: str | None = None                           # 담당부서 (예: "교무처 학사지원팀")


def to_dict(obj) -> dict:                                   # 데이터 클래스를 JSON으로 저장할 수 있는 dict로 바꾸는 함수
    return asdict(obj)                                      # 안쪽 데이터 클래스까지 모두 dict로 변환
