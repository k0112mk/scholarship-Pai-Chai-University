"""첨부 파일을 LLM에 넣을 수 있는 형태로 바꾸는 도구 (RFC-003 형식별 텍스트 추출)."""  # 파일 설명

from __future__ import annotations                          # 3.9에서도 "str | None" 같은 타입 표기를 쓸 수 있게 함

import re                                                   # HWP 텍스트 정리
import struct                                               # HWP 레코드 머리(4바이트 정수) 해석
import zipfile                                              # HWPX는 ZIP 파일
import zlib                                                 # HWP 본문은 zlib으로 압축됨
import xml.etree.ElementTree as ET                          # HWPX 안의 XML 읽기
from dataclasses import dataclass                           # 결과 묶음
from pathlib import Path                                    # 파일 경로

import olefile                                              # HWP(5.x)는 OLE 복합 문서 형식

PARA_TEXT = 67                                              # HWP 레코드 종류: 문단 글자 (HWPTAG_BEGIN 16 + 51)
EIGHT_WCHAR = set(range(1, 10)) | set(range(11, 13)) | set(range(14, 24))  # 8글자 크기를 차지하는 제어 문자 (13 제외)
MAX_INLINE_BYTES = 15 * 1024 * 1024                         # Gemini 요청에 바로 넣을 파일 최대 크기 (15MB)
MIME = {".pdf": "application/pdf", ".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".gif": "image/gif", ".webp": "image/webp"}  # 그대로 보낼 수 있는 형식


@dataclass                                                   # 데이터 보관용 클래스
class PreparedDoc:                                           # 첨부 하나를 준비한 결과
    name: str                                                # 원래 파일 이름
    text: str | None = None                                  # 우리가 직접 뽑은 글자 (HWP, HWPX)
    mime: str | None = None                                  # Gemini에 파일째 보낼 때의 형식 (PDF, 이미지)
    data: bytes | None = None                                # 파일째 보낼 내용
    skipped: str | None = None                               # 못 쓰는 경우 그 이유


def prepare(path: Path, name: str) -> PreparedDoc:           # 파일 확장자에 따라 처리 방법을 고르는 함수
    ext = Path(name).suffix.lower() or path.suffix.lower()   # 확장자 (이름 기준, 없으면 저장 경로 기준)
    try:                                                     # 깨진 파일이 있을 수 있으므로 감싸기
        if ext == ".hwp":                                    # 한글 5.x
            return PreparedDoc(name, text=hwp5_text(path))   # 직접 글자 추출 (Gemini는 HWP를 못 읽음)
        if ext == ".hwpx":                                   # 한글 XML 형식
            return PreparedDoc(name, text=hwpx_text(path))   # ZIP 안 XML에서 글자 추출
        if ext in MIME:                                      # PDF·이미지면
            data = path.read_bytes()                         # 파일 내용 읽기
            if len(data) > MAX_INLINE_BYTES:                 # 너무 크면
                return PreparedDoc(name, skipped=f"{len(data)//1024//1024}MB로 너무 큼")  # 건너뜀
            return PreparedDoc(name, mime=MIME[ext], data=data)  # Gemini가 직접 읽도록 파일째 보냄
        return PreparedDoc(name, skipped=f"지원하지 않는 형식 {ext}")  # 그 밖의 형식은 건너뜀
    except Exception as e:                                   # 읽다가 실패하면
        return PreparedDoc(name, skipped=f"읽기 실패: {e}")  # 이유를 남기고 건너뜀


# ---------- HWP 5.x ----------
def hwp5_text(path: Path) -> str:                            # HWP 파일에서 본문 글자를 뽑는 함수
    with olefile.OleFileIO(str(path)) as ole:                # OLE 복합 문서 열기
        header = ole.openstream("FileHeader").read()         # 파일 정보 영역
        flags = struct.unpack_from("<I", header, 36)[0]      # 36번째 바이트부터 속성 값
        compressed, encrypted = bool(flags & 1), bool(flags & 2)  # 1번 비트 압축, 2번 비트 암호
        sections = sorted(                                   # 본문 구역 스트림들을 순서대로
            (e for e in ole.listdir() if len(e) == 2 and e[0] == "BodyText"),  # BodyText/Section0, Section1 …
            key=lambda e: int(re.sub(r"\D", "", e[1]) or 0),  # 구역 번호 순으로 정렬
        )                                                    # 정렬 끝
        parts = []                                           # 구역별 글자
        if not encrypted:                                    # 암호가 걸리지 않았으면
            for entry in sections:                           # 구역마다
                data = ole.openstream(entry).read()          # 구역 내용
                if compressed:                               # 압축돼 있으면
                    data = zlib.decompress(data, -15)        # 머리 없는 zlib으로 풀기
                parts.append(para_texts(data))               # 문단 글자 모으기
        text = "\n".join(p for p in parts if p).strip()      # 구역들을 이어 붙임
        if not text and ole.exists("PrvText"):               # 본문을 못 읽었으면 (암호·배포용 문서)
            text = ole.openstream("PrvText").read().decode("utf-16-le", "ignore").strip()  # 미리보기 글자라도 사용
        return text                                          # 결과 반환


def para_texts(data: bytes) -> str:                          # 압축을 푼 구역 바이트에서 문단 글자만 꺼내는 함수
    lines, pos = [], 0                                       # 결과 줄들, 읽는 위치
    while pos + 4 <= len(data):                              # 레코드 머리(4바이트)를 읽을 수 있는 동안
        head = struct.unpack_from("<I", data, pos)[0]        # 레코드 머리
        tag, size = head & 0x3FF, (head >> 20) & 0xFFF       # 아래 10비트 = 종류, 위 12비트 = 크기
        pos += 4                                             # 머리만큼 이동
        if size == 0xFFF:                                    # 크기가 4095 이상이면
            size = struct.unpack_from("<I", data, pos)[0]    # 다음 4바이트에 실제 크기가 있음
            pos += 4                                         # 그만큼 이동
        if tag == PARA_TEXT:                                 # 문단 글자 레코드면
            lines.append(decode_para(data[pos:pos + size]))  # 글자로 바꿔 추가
        pos += size                                          # 다음 레코드로 이동
    return "\n".join(l for l in lines if l.strip())          # 빈 문단은 빼고 줄바꿈으로 연결


def decode_para(raw: bytes) -> str:                          # 문단 레코드(UTF-16)를 글자로 바꾸는 함수
    out, i, n = [], 0, len(raw) // 2                         # 결과 글자들, 위치(글자 단위), 전체 글자 수
    while i < n:                                             # 끝까지
        c = struct.unpack_from("<H", raw, i * 2)[0]          # 2바이트 글자 하나
        if c in EIGHT_WCHAR:                                 # 표·그림·탭 같은 제어 문자면 (8글자 크기)
            if c == 9:                                       # 탭이면
                out.append("\t")                             # 탭 글자로 남김
            i += 8                                           # 제어 정보 8글자 건너뜀
        elif c in (10, 13):                                  # 줄바꿈·문단 끝
            out.append("\n")                                 # 줄바꿈
            i += 1                                           # 1글자 이동
        elif c < 32:                                         # 그 밖의 1글자 제어 문자
            i += 1                                           # 무시
        else:                                                # 보통 글자
            out.append(chr(c))                               # 그대로 추가
            i += 1                                           # 1글자 이동
    return "".join(out).strip()                              # 앞뒤 공백 정리


# ---------- HWPX ----------
def hwpx_text(path: Path) -> str:                            # HWPX 파일에서 본문 글자를 뽑는 함수
    out = []                                                 # 결과 조각
    with zipfile.ZipFile(path) as z:                         # ZIP으로 열기
        names = sorted(n for n in z.namelist() if re.match(r"Contents/section\d+\.xml$", n))  # 본문 구역 XML들
        for name in names:                                   # 구역마다
            for event, el in ET.iterparse(z.open(name), events=("end",)):  # 태그가 닫힐 때마다
                local = el.tag.rsplit("}", 1)[-1]            # 이름공간을 뗀 태그 이름
                if local == "t":                             # <hp:t> 글자 태그면
                    out.append("".join(el.itertext()))       # 안쪽 글자 모두 추가
                elif local == "p":                           # <hp:p> 문단이 끝나면
                    out.append("\n")                         # 줄바꿈
    return re.sub(r"\n{3,}", "\n\n", "".join(out)).strip()   # 빈 줄이 너무 많으면 줄이기
