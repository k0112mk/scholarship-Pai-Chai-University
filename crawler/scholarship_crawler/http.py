"""학교 서버에 부담을 주지 않는 HTTP 요청 도구 (RFC-010 크롤링 정책)."""  # 파일 설명

from __future__ import annotations                          # 3.9에서도 "str | None" 같은 타입 표기를 쓸 수 있게 함 (표기를 바로 계산하지 않음)

import time                                                  # 요청 사이 대기 시간을 재기 위해 사용
import httpx                                                 # 실제 HTTP 요청을 보내는 라이브러리

USER_AGENT = (                                               # 학교 서버가 브라우저가 아니면 첨부 다운로드를 거부하므로 브라우저 형식을 씀
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "     # 일반 리눅스 크롬과 같은 앞부분
    "(KHTML, like Gecko) Chrome/124.0 Safari/537.36 "         # 브라우저 판별에 쓰이는 부분
    "ScholarshipAlarmBot/0.1"                                 # 맨 뒤에 서비스 이름을 밝힘 (RFC-010)
)                                                             # 문자열 끝


class PoliteClient:                                          # 요청 간격과 재시도를 지키는 HTTP 클라이언트
    def __init__(self, delay: float = 2.0, timeout: float = 20.0, retries: int = 3):  # 생성자: 간격·제한시간·재시도 횟수
        self.delay = delay                                   # 요청과 요청 사이 최소 간격(초)
        self.retries = retries                               # 실패 시 최대 시도 횟수
        self._last = 0.0                                     # 마지막 요청을 보낸 시각 (처음엔 0)
        self.client = httpx.Client(                          # 연결을 재사용하는 httpx 클라이언트 생성
            headers={"User-Agent": USER_AGENT},              # 모든 요청에 서비스 이름 붙이기
            timeout=timeout,                                 # 응답을 기다리는 최대 시간
            follow_redirects=True,                           # 서버가 다른 주소로 보내면 따라가기
        )                                                    # 클라이언트 생성 끝

    def _wait_turn(self) -> None:                            # 직전 요청 후 delay초가 지날 때까지 기다리는 함수
        remaining = self.delay - (time.monotonic() - self._last)  # 아직 더 기다려야 하는 시간 계산
        if remaining > 0:                                    # 기다릴 시간이 남았으면
            time.sleep(remaining)                            # 그만큼 잠시 멈춤

    def get(self, url: str, params: dict | None = None, headers: dict | None = None) -> httpx.Response:  # 간격을 지키며 GET 요청을 보내는 함수 (headers: 이 요청에만 붙일 머리)
        for attempt in range(1, self.retries + 1):           # 1번째부터 retries번째 시도까지 반복
            self._wait_turn()                                # 요청 전에 간격 지키기
            try:                                             # 네트워크 오류가 날 수 있으므로 감싸기
                response = self.client.get(url, params=params, headers=headers)  # 실제 요청 보내기
                self._last = time.monotonic()                # 요청 시각 기록
                response.raise_for_status()                  # 4xx·5xx 응답이면 예외 발생
                return response                              # 성공하면 응답 반환
            except httpx.HTTPError:                          # 연결 실패나 오류 응답이면
                self._last = time.monotonic()                # 실패한 요청도 시각을 기록해 간격 유지
                if attempt == self.retries:                  # 마지막 시도였다면
                    raise                                    # 더 시도하지 않고 오류를 위로 전달
                time.sleep(5 * attempt)                      # 5초, 10초처럼 점점 길게 쉬고 다시 시도
        raise RuntimeError("unreachable")                    # 반복문 밖으로는 나올 수 없지만 형식상 둠

    def close(self) -> None:                                 # 다 쓴 뒤 연결을 닫는 함수
        self.client.close()                                  # httpx 연결 정리