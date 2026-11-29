"""이미 처리한 글 ID를 기억하는 상태 파일 (RFC-003 신규 글 감지)."""  # 파일 설명

from __future__ import annotations                          # 3.9에서도 "str | None" 같은 타입 표기를 쓸 수 있게 함 (표기를 바로 계산하지 않음)

import json                                                 # 상태를 JSON 파일로 읽고 쓰기
from datetime import datetime, timezone                     # 처음 본 시각 기록용
from pathlib import Path                                    # 파일 경로 다루기


class SeenState:                                            # 소스별로 처리한 글 ID를 보관하는 클래스
    def __init__(self, path: Path):                          # 생성자: 상태 파일 경로를 받음
        self.path = path                                     # 파일 경로 저장
        self.data: dict[str, dict[str, str]] = {}            # {소스 이름: {글 ID: 처음 본 시각}}
        if path.exists():                                    # 이전 실행이 남긴 파일이 있으면
            self.data = json.loads(path.read_text(encoding="utf-8"))  # 읽어 들임

    def has(self, source: str, post_id: str) -> bool:       # 이 글을 이미 처리했는지 확인하는 함수
        return post_id in self.data.get(source, {})          # 소스 안에 ID가 있으면 True

    def add(self, source: str, post_id: str) -> None:       # 처리한 글로 기록하는 함수
        now = datetime.now(timezone.utc).isoformat(timespec="seconds")  # 현재 시각 (UTC)
        self.data.setdefault(source, {})[post_id] = now      # 소스 칸이 없으면 만들고 ID 기록

    def is_first_run(self, source: str) -> bool:            # 이 소스를 처음 수집하는지 확인하는 함수
        return not self.data.get(source)                     # 기록이 하나도 없으면 첫 실행

    def save(self) -> None:                                  # 상태를 파일로 저장하는 함수
        self.path.parent.mkdir(parents=True, exist_ok=True)  # 폴더가 없으면 만들기
        tmp = self.path.with_suffix(".tmp")                  # 임시 파일에 먼저 쓰기 (쓰다가 끊겨도 원본 보호)
        tmp.write_text(json.dumps(self.data, ensure_ascii=False, indent=1), encoding="utf-8")  # 한글 그대로 저장
        tmp.replace(self.path)                               # 다 쓴 임시 파일로 원본을 한 번에 교체
