#!/usr/bin/env bash
# 서버판 APK 빌드: 앱은 GitHub Pages의 posts.json만 받는다 (키는 APK에 들어가지 않음).
# 사용: ./build_apk.sh [posts.json 주소]
#   주소를 안 주면 git 원격 저장소(origin)에서 https://<아이디>.github.io/<저장소>/posts.json 을 만든다.
set -euo pipefail
cd "$(dirname "$0")"

url="${1:-}"
if [ -z "$url" ]; then
  remote="$(git remote get-url origin 2>/dev/null || true)"
  # https://github.com/아이디/저장소(.git) 또는 git@github.com:아이디/저장소(.git)
  if [[ "$remote" =~ github\.com[:/]([^/]+)/([^/]+)$ ]]; then
    owner="${BASH_REMATCH[1]}"
    repo="${BASH_REMATCH[2]%.git}"
    url="https://${owner,,}.github.io/${repo}/posts.json"
  else
    echo "posts.json 주소를 알 수 없어요. ./build_apk.sh https://아이디.github.io/저장소/posts.json 처럼 직접 주세요." >&2
    exit 1
  fi
fi

echo "목록 주소: $url"
flutter build apk --release --dart-define=POSTS_URL="$url"
echo "→ $(pwd)/build/app/outputs/flutter-apk/app-release.apk"
