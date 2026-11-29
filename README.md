# 장학알림

배재대학교 장학 공고를 매일 모아, 내 조건에 맞는 장학금을 **마감 전에** 알려 주는 안드로이드 앱입니다.

- 서버(GitHub Actions)는 공고를 모아 `posts.json` 하나를 만들어 올리기만 합니다. 모든 학생이 같은 파일을 받습니다.
- 학년·학점·소득구간 같은 **개인정보는 폰 밖으로 나가지 않습니다.** 자격 판정과 알림은 폰 안에서만 합니다.
- 판정이 애매하면 숨기지 않고 **"확인 필요"**로 보여 줍니다.

> 이 앱은 학교 공식 앱이 아닙니다. 공고 내용은 자동으로 정리한 것이라 틀릴 수 있으니, 신청 전에 앱의 원문 공지 링크로 꼭 확인하세요.

```
crawler/   Python 수집·추출 파이프라인 → crawler/data/public/posts.json
app/       React 앱 (웹 미리보기 + Capacitor 안드로이드 앱)
app_flutter/  같은 앱의 Flutter 판 (시험 중, 기존 app/과 나란히 둠)
.github/workflows/data.yml   하루 4번 자동 갱신 + GitHub Pages 배포
```

---

## 1. 준비물

| 도구 | 버전 | 용도 |
|---|---|---|
| Node.js | 22 이상 | 앱 빌드, 웹 미리보기 |
| Python | 3.9 이상 | 데이터 파이프라인 |
| JDK | **21** | APK 빌드 (Capacitor 8 요구사항) |
| Android SDK | platform 36, build-tools 35 | APK 빌드 |

Android Studio를 설치하면 JDK 21과 SDK가 함께 들어옵니다. 명령줄만 쓰려면:

```bash
# Android 명령줄 도구를 ~/Android/Sdk/cmdline-tools/latest 에 풀어 둔 뒤
export ANDROID_HOME=~/Android/Sdk
export JAVA_HOME=<JDK 21 경로>
$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager --licenses
$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager "platform-tools" "platforms;android-36" "build-tools;35.0.0"
```

## 2. Gemini 키 발급·설정

공고 첨부(PDF·HWP·이미지)를 읽어 장학금 정보를 뽑는 데 Google Gemini를 씁니다.

1. https://aistudio.google.com/apikey 에서 **Create API key**를 눌러 키를 만듭니다.
2. 키는 코드나 커밋에 넣지 말고 환경 변수로만 씁니다.

```bash
# macOS / Linux
export GEMINI_API_KEY=발급받은키
# Windows PowerShell
$env:GEMINI_API_KEY="발급받은키"
```

모델은 `GEMINI_MODEL`로 바꿀 수 있습니다(기본 `gemini-3.1-flash-lite`). 쓸 수 있는 이름은
`python -m scholarship_crawler.extract --list-models`로 확인합니다.

## 3. 데이터 파이프라인 실행

```bash
cd crawler
python -m venv .venv
source .venv/bin/activate          # Windows: .venv\Scripts\activate
pip install -r requirements.txt

python -m scholarship_crawler.pipeline
```

한 줄로 **수집 → 추출 → `posts.json` 생성**까지 끝납니다.

- 결과: `crawler/data/public/posts.json` (웹 미리보기용으로 `app/public/posts.json`에도 복사)
- 키가 없으면 수집과 생성만 하고 경고를 띄웁니다(새 공고는 반영되지 않음).
- 학교 사이트에는 요청 사이 2초씩 쉬며, 처음에는 최근 60일 글만 받습니다.
- 단계별로 따로 돌릴 수도 있습니다: `scholarship_crawler.run`(수집), `.extract`(추출), `.build`(생성)

시험: `python -m pytest -q`

## 4. 웹 미리보기

```bash
cd app
npm install
npm run dev
```

브라우저에서 표시된 주소(보통 http://localhost:5173)를 엽니다. 왼쪽 메뉴로 화면을 오갈 수 있고,
**알림 화면**에서는 잠금화면에 알림이 어떻게 뜨는지 실제 목록으로 미리 볼 수 있습니다.
목록은 `app/public/posts.json`을 읽습니다(파이프라인을 돌리면 갱신됨).

시험: `npm test` (자격 판정·알림 계획·백그라운드 러너) / 빌드 확인: `npm run build`

## 5. APK 빌드·설치

### 5-1. 목록 주소 정하기 (한 번만)

앱이 새 공고를 받을 주소를 정합니다. 7장(GitHub Pages)을 먼저 마친 뒤:

```bash
cd app
cp .env.example .env.production.local
# .env.production.local 을 열어 VITE_POSTS_URL 을 자기 Pages 주소로 바꿉니다
#   예) VITE_POSTS_URL=https://내아이디.github.io/scholarship-alarm/posts.json
```

이 주소를 정하지 않고 빌드하면 **빌드할 때의 목록만** 앱에 묶여 들어가고 새 공고는 반영되지 않습니다.

### 5-2. 빌드

```bash
cd app
npm install
npm run android                     # 웹 빌드 + npx cap sync android
cd android
./gradlew assembleDebug             # Windows: gradlew.bat assembleDebug
```

결과: `app/android/app/build/outputs/apk/debug/app-debug.apk`

### 5-3. 설치

- 폰을 USB로 연결하고 개발자 옵션의 USB 디버깅을 켠 뒤: `adb install -r app/android/app/build/outputs/apk/debug/app-debug.apk`
- 또는 APK 파일을 폰으로 옮겨 열고 "출처를 알 수 없는 앱 설치"를 허용합니다.

처음 열면 프로필을 입력하고, 저장 직후 알림 권한을 묻습니다(안드로이드 13 이상). **허용**해야 알림이 옵니다.

### 앱이 하는 일

- 앱을 열 때마다 목록을 새로 받고, 받은 목록은 폰에 보관해 오프라인에서도 보입니다.
- 앱이 꺼져 있어도 2시간쯤마다(안드로이드가 정한 때) 목록을 확인해 **새 장학금**을 알립니다.
- 신청 완료로 표시하지 않은 장학금은 마감 **D-7, D-3, D-1 오전 9시**에 알립니다. 폰을 재부팅해도 예약이 유지됩니다.
- 알림을 누르면 그 장학금 상세가 열립니다.
- 삼성 등 일부 폰은 배터리 절약 기능이 백그라운드 확인을 막을 수 있습니다. 알림이 늦으면 설정 → 애플리케이션 → 장학알림 → 배터리 → **제한 없음**으로 바꿔 주세요.

### 확인한 것 / 못 한 것

- 이 저장소에서 `assembleDebug`로 APK를 만들고, 병합된 권한(알림·부팅 후 복원만, 위치·정확한 알람 권한 없음)과 포함 파일을 확인했습니다.
- **에뮬레이터·실제 폰에서는 아직 실행해 보지 못했습니다** (작업한 PC에 에뮬레이터가 없음). 처음 설치할 때 프로필 입력 → 목록 → 알림 권한 → 상세 → 원문 열기 → 신청 완료를 한 번 확인해 주세요. 백그라운드 알림은 앱을 닫고 몇 시간 뒤에 확인할 수 있습니다.

### 5-4. Flutter 판 (`app_flutter/`, 시험 중)

같은 화면·판정 규칙·알림 규칙을 Flutter(Dart)로 옮긴 판입니다. 기존 `app/`(React + Capacitor)은 그대로 두었고, 둘을 한 폰에 같이 설치할 수 있습니다(Flutter 판 이름은 **장학알림 F**, 패키지 `com.scholarshipalarm.app.flutter`).

준비물: Flutter 3.47 이상(이 PC는 `~/.local/share/flutter`), 위와 같은 JDK 21·Android SDK. 처음 빌드할 때 Android SDK 37·CMake를 자동으로 받아 15분쯤 걸립니다.

```bash
cd app_flutter
flutter pub get
flutter test                      # 판정·알림 계산·화면 시험

# 웹 미리보기 (브라우저에서 같은 화면)
flutter run -d chrome

# 폰에 깔 APK (기본: 서버판 — 앱은 GitHub Pages의 posts.json만 받음, 키 없음)
./build_apk.sh                         # git 원격(origin)에서 Pages 주소를 알아서 만든다
# ./build_apk.sh https://내아이디.github.io/scholarship-alarm/posts.json   # 주소를 직접 줄 때
# → build/app/outputs/flutter-apk/app-release.apk

# (선택) 개인용: 서버 없이 폰이 직접 학교 사이트를 읽고 Gemini로 정리
# cp secrets.example.json secrets.json   # GEMINI_API_KEY에 자기 키 (커밋되지 않음)
# flutter build apk --release --dart-define-from-file=secrets.json
```

- **서버판(기본)**: 수집·추출은 GitHub Actions가 하루 4번(6장) 하고, 앱은 그 결과 `posts.json` 하나만 받습니다. 학생이 몇 명이든 학교 사이트 요청과 Gemini 키는 서버 한 곳뿐이고, APK에 키가 없어 남에게 줘도 됩니다. 앱은 열 때·다시 볼 때·목록을 당길 때와 백그라운드(약 2시간마다)에 이 파일을 받습니다(작은 정적 파일이라 부담 없음). 6·7장 설정(저장소·Secrets·Pages)을 먼저 끝내야 합니다.
- **개인용 빌드(`secrets.json`)**: 서버 없이 폰이 `crawler/`가 하던 일을 그대로 합니다 — 학교 장학공지 목록 확인(최대 3쪽, 요청 간격 2초) → 새 글의 본문·첨부(HWP·HWPX·PDF·이미지) 읽기 → Gemini로 장학금 정보 추출 → 목록 갱신. 앱을 열 때와 백그라운드에서 **3시간에 한 번까지만** 학교 사이트를 확인하고, 목록을 아래로 당기면 10분 간격으로 직접 확인합니다. 한 번에 새 글은 최대 10건, 추출에 3번 실패한 글은 포기합니다(요금 보호).
- Gemini에는 **공지 내용만** 보냅니다. 학년·학점 같은 프로필은 지금처럼 폰 밖으로 나가지 않습니다.
- 키가 APK 안에 들어가므로 **APK를 남에게 주지 마세요** (APK를 풀면 키를 꺼낼 수 있습니다). 키가 새면 Google AI Studio에서 지우고 새로 발급받아 다시 빌드하면 됩니다.
- 처음 설치하면 빌드할 때의 수집 상태(`assets/seed_state.json`: 이미 처리한 글 47건과 추출 결과)로 시작해서, 예전 글을 다시 Gemini에 보내지 않습니다. 이 파일과 `assets/posts.json`은 `python -m scholarship_crawler.build`가 함께 새로 만듭니다.
- 키도 `POSTS_URL`도 없이 빌드하면 빌드할 때의 목록만 보이고 새로 받지 않습니다.
- 웹 미리보기(`flutter run -d chrome`)는 브라우저가 학교 사이트 요청을 막아(CORS) 직접 수집을 하지 않고 같은 폴더의 `posts.json`을 씁니다.
- Flutter 디버그 APK(`flutter build apk --debug`)는 188MB에 느리게 돌아서 폰에 깔 때는 릴리스 APK를 쓰세요. 릴리스도 지금은 개발용 키로 서명돼 있어 Play 스토어에는 올릴 수 없습니다.
- 달라진 점: 백그라운드 동기화가 앱과 같은 Dart 코드로 돌아서, 앱이 꺼져 있는 동안 공고가 삭제되거나 마감일이 바뀌어도 백그라운드에서 바로 알림 예약을 고칩니다(Capacitor 판의 "앱을 열 때까지 옛 예약이 울릴 수 있음" 한계가 없음).
- 확인한 것: `flutter test` 33개 통과(폰 수집기 11개 포함: 실제 학교 페이지 견본으로 목록·상세·첨부 파싱, 받아 둔 실제 HWP 7개를 Python판과 글자 하나까지 같게 읽음, 서버판과 같은 장학금 id), 웹 빌드를 헤드리스 Chrome으로 열어 프로필 → 목록 → 상세 → 신청 완료까지 눌러 봄, 릴리스·디버그 APK 빌드와 병합된 권한(정확한 알람 권한 없음, 부팅 후 복원 있음, 백업 차단) 확인.
- **못 한 것: 실제 폰·에뮬레이터 실행**(이 PC에 에뮬레이터 없음), 실제 학교 사이트·Gemini에 붙인 시험(작업할 때 이 PC에서 학교 서버 연결이 막혀 있었음). 알림 권한 요청, 마감 알림, 알림을 눌러 상세 열기, 백그라운드 동기화는 폰에서 확인이 필요합니다.

## 6. GitHub Actions 자동 갱신

`.github/workflows/data.yml`이 **한국 시간 10·14·18·22시**에 파이프라인을 돌려 상태 파일을 커밋하고 `posts.json`을 배포합니다.

1. 이 폴더를 GitHub 저장소로 올립니다.
   ```bash
   git add -A && git commit -m "장학알림 첫 커밋"
   git remote add origin https://github.com/<아이디>/<저장소>.git
   git push -u origin master
   ```
2. 저장소 **Settings → Secrets and variables → Actions**
   - Secrets에 `GEMINI_API_KEY` 추가
   - (선택) Variables에 `GEMINI_MODEL` 추가
3. **Actions** 탭 → "장학 데이터 갱신" → **Run workflow**로 한 번 돌려 확인합니다.

커밋되는 것: `crawler/data/state/`(처리 기록), `crawler/data/extracted/`(추출 결과), `crawler/data/public/posts.json`.
첨부 원본(`data/raw/`)은 커밋하지 않습니다.

> 공개 저장소는 60일 동안 활동이 없으면 예약 실행이 멈출 수 있습니다. 워크플로가 하루 4번 커밋하므로 보통 문제없지만, 멈췄다면 Actions 탭에서 다시 켜 주세요.

## 7. posts.json 공개 주소

### 방법 A: 공개 저장소 + GitHub Pages (기본)

무료 계정의 Pages는 **공개 저장소**가 필요합니다. `posts.json`에는 공고 정보만 있고 개인정보는 없습니다.

1. 저장소를 Public으로 둡니다.
2. **Settings → Pages → Build and deployment → Source**를 **GitHub Actions**로 바꿉니다.
3. 워크플로를 한 번 돌리면 `https://<아이디>.github.io/<저장소>/posts.json`에 올라갑니다.
4. 이 주소를 5-1의 `VITE_POSTS_URL`에 넣고 APK를 다시 빌드합니다. Flutter 판은 `app_flutter/build_apk.sh`가 이 주소를 알아서 씁니다.

### 방법 B: 비공개 저장소

저장소를 비공개로 두려면 `posts.json`만 다른 정적 호스팅에 올립니다. 예:

- **Cloudflare Pages / Netlify**: 워크플로의 "배포할 파일 준비" 다음에 각 서비스의 배포 단계(예: `cloudflare/wrangler-action`)를 넣고 `deploy` 작업을 지웁니다. 키는 Secrets에 둡니다.
- **공개용 저장소를 따로 하나**: 워크플로가 `posts.json`만 그 공개 저장소에 커밋하고, 그 저장소의 Pages로 공개합니다.

어느 쪽이든 앱은 HTTPS로 받을 수 있는 `posts.json` 주소 하나만 있으면 됩니다.
단 앱이 다른 주소에서 읽으므로 응답에 `Access-Control-Allow-Origin: *` 헤더가 있어야 합니다.
GitHub Pages는 기본으로 붙이고, Cloudflare Pages·Netlify는 `_headers` 파일에 직접 적어야 합니다.

---

작업 중 내린 결정과 이유는 [DECISIONS.md](DECISIONS.md)에 있습니다.
