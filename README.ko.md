<p align="right">
  <a href="README.md">English</a> | <a href="README.zh-CN.md">简体中文</a> | <a href="README.ja.md">日本語</a> | <strong>한국어</strong>
</p>

# Daydreamer

**눈 휴식과 집중을 돕는 오픈 소스 macOS 앱.**

화면에서 눈을 뗄 때를 알려 주고, 화면을 부드럽게 만들고, 작업 중에는 방해 요소를 어둡게 해 주는 네이티브 메뉴 막대 앱입니다. 무료이며 계정도 원격 측정도 없습니다.

[![macOS 14.0+](https://img.shields.io/badge/macOS-14.0%2B-blue)](https://www.apple.com/macos/)
[![Swift 5.9](https://img.shields.io/badge/Swift-5.9-orange)](https://swift.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![GitHub stars](https://img.shields.io/github/stars/lzhgus/daydreamer?style=social)](https://github.com/lzhgus/daydreamer/stargazers)

<p align="center">
  <img src=".github/assets/hero.gif" alt="Daydreamer 2.0 데모" width="720">
</p>

<p align="center">
  <a href="https://github.com/lzhgus/daydreamer/releases/latest"><strong>다운로드 &rarr;</strong></a> &nbsp;&bull;&nbsp;
  <a href="#기능">기능</a> &nbsp;&bull;&nbsp;
  <a href="https://www.awesomemacapp.com/app/daydreamer">웹사이트</a> &nbsp;&bull;&nbsp;
  <a href="#자동화">자동화</a> &nbsp;&bull;&nbsp;
  <a href="#소스에서-빌드">소스에서 빌드</a>
</p>

---

## 다운로드

서명과 공증을 마친 최신 DMG를 [**GitHub Releases →**](https://github.com/lzhgus/daydreamer/releases/latest)에서 받으세요

Homebrew로도 설치할 수 있습니다.

```bash
brew install --cask lzhgus/tap/daydreamer
```

macOS 14 Sonoma 이상이 필요하며 Apple Silicon과 Intel Mac을 모두 지원합니다. Daydreamer는 자동으로 최신 버전을 유지합니다.

### 제작자의 다른 Mac 앱

- **[Capso](https://github.com/lzhgus/Capso)**: 오픈 소스 스크린샷 및 화면 기록 도구
- **[MacQuit](https://www.awesomemacapp.com/app/macquit)**: 메뉴 막대에서 실행 중인 앱을 종료, 강제 종료, 관리
- **[Shiguang 拾光](https://shiguang.lzhgus.com/)**: 눈에 띄는 차이 없이 이미지 용량을 줄여 주는 사진 뷰어
- **[Awesome Mac App](https://www.awesomemacapp.com/)**: 제작자의 모든 네이티브 macOS 앱

---

## 화면 미리보기

<table>
  <tr>
    <td align="center" width="50%"><img src=".github/assets/quick-look-now.png" alt="카운트다운과 종이, 램프, 집중 제어가 있는 빠른 보기" width="228"><br><strong>빠른 보기: 지금</strong><br>카운트다운과 종이, 램프, 집중 제어</td>
    <td align="center" width="50%"><img src=".github/assets/quick-look-stats.png" alt="스크린 점수와 주간 화면 사용 시간이 있는 빠른 보기" width="228"><br><strong>빠른 보기: 통계</strong><br>스크린 점수와 최근 7일 추이</td>
  </tr>
  <tr>
    <td align="center" width="50%"><img src=".github/assets/desk-lamp-grid.png" alt="여섯 가지 데스크 램프 프리셋이 있는 설정 화면" width="380"><br><strong>데스크 램프</strong><br>화면에서 바로 미리 보는 여섯 가지 따뜻한 빛</td>
    <td align="center" width="50%"><img src=".github/assets/metal-scenes.png" alt="애니메이션 휴식 장면이 있는 설정 화면" width="380"><br><strong>휴식 장면</strong><br>Metal로 그리는 애니메이션</td>
  </tr>
</table>

---

## 기능

### 휴식

- **휴식 알림**: 작업과 휴식 시간을 정하고 긴 휴식도 추가할 수 있습니다. 휴식 전에 미리 알려 주며, 입력하거나 드래그하는 중에는 멈출 때까지 기다립니다.
- **예약 휴식**: 점심시간처럼 원하는 요일의 정해진 시각에 쉽니다. 통화나 동영상이 끝날 때까지 최대 15분 기다립니다.
- **걸러뛰기 규칙과 하루 사용 횟수**: 언제든 걸러뛰기, 잠시 기다린 뒤 걸러뛰기, 걸러뛰기 금지 중에서 고르고, 하루에 미루거나 걸러뛸 수 있는 횟수도 제한할 수 있습니다.
- **휴식 화면**: 여섯 가지 Metal 애니메이션 장면이나 배경화면, 원하는 이미지를 명언과 음악과 함께 보여 줍니다.

### 기다릴 때를 아는 앱

- **스마트 일시 정지**: 통화, 동영상, 전체 화면 앱, 게임 중에는 일시 정지합니다. 캘린더 회의 중이나 지정한 앱을 쓰는 동안에도 멈출 수 있습니다. 받아쓰기 앱을 통화로 착각하지 않습니다.
- **자연스러운 휴식**: Mac에서 떨어져 있던 시간을 휴식으로 기록합니다. 유휴 상태에서 돌아오면 취소할 수 있습니다.
- **업무 시간과 집중 모드 필터**: 일하는 시간에만 실행하거나 macOS 집중 모드가 켜져 있을 때 일시 정지합니다.

### 더 편안한 화면

- **종이 질감**: 네이티브로 렌더링한 여섯 가지 종이 결. 라이트와 다크 테마에 각각 고를 수 있고 앱별 규칙도 설정할 수 있습니다.
- **데스크 램프**: 화면 가장자리에서 퍼지는 여섯 가지 따뜻한 빛을 조절할 수 있습니다. 프리셋 위에 포인터를 올리면 미리 볼 수 있습니다.
- **집중 모드(Focus On)**: 사용 중인 윈도우나 앱 뒤의 모든 것을 어둡게 합니다.

### 건강한 습관

- **건강 알림**: 눈 깜빡임, 바른 자세 등 원하는 내용을 가볍게 알려 줍니다. 휴식, 통화, 동영상 중에는 방해하지 않습니다.
- **스크린 점수**: 오늘의 화면 사용 시간, 휴식 횟수, 최장 연속 사용 시간과 7일 추이를 보여 줍니다.
- **여섯 가지 언어**: English, 简体中文, 日本語, 한국어, Español, Français.

**내 음악 사용하기:** 오디오 파일을 `~/Library/Application Support/Daydreamer/Music`에 넣으면 내장 음악과 함께 임의 재생됩니다.

---

## 자동화

걸러뛰기 규칙과 하루 사용 횟수는 자동화에도 적용됩니다. 거부된 명령은 이유를 알려 줍니다.

### 전역 단축키

Daydreamer를 시작하거나 정지하고, 휴식을 시작하고, 집중 모드, 종이 질감, 데스크 램프를 켜고 끌 수 있습니다. ‘설정 → 일반’에서 지정하세요.

### 단축어와 Siri

단축어 앱에서 Daydreamer를 검색하세요.

| 동작 | Siri 문구 |
|---|---|
| 지금 휴식 시작 | “Daydreamer에서 휴식 시작” |
| 휴식 미루기 | “내 Daydreamer 휴식 미루기” |
| Daydreamer 시작 또는 정지 | “Daydreamer 시작 또는 정지” |
| 종이 질감 전환 | “Daydreamer 종이 질감 전환” |
| 다음 종이 질감 |  |
| 데스크 램프 전환 | “Daydreamer 데스크 램프 전환” |
| 집중 배경 어둡게 전환 | “Daydreamer 집중 배경 어둡게 전환” |
| 오늘의 눈 건강 요약 가져오기 | “내 Daydreamer 요약 보기” |

### 집중 모드 필터

macOS 집중 모드가 켜져 있는 동안 Daydreamer를 일시 정지하거나 실행합니다. ‘시스템 설정 → 집중 모드 → 집중 모드 필터’에서 추가하세요.

### AppleScript

스크립트 편집기, 런처, 명령어 라인에서 사용할 수 있습니다.

```bash
osascript -e 'tell application "Daydreamer" to start break'
```

| 명령 | |
|---|---|
| `start timer`, `stop timer` | 휴식 중에 정지하면 걸러뛴 것으로 기록됩니다. |
| `start break` | 휴식을 시작합니다. |
| `postpone break` | 5분 미룹니다. `postpone break minutes 10`처럼 1~120분을 지정할 수 있습니다. |
| `skip break` | 현재 휴식을 걸러뜁니다. |
| `toggle paper`, `cycle paper` | 종이 질감을 켜거나 끄고, 다음 질감으로 바꿉니다. |
| `toggle desk lamp` | 데스크 램프를 켜거나 끕니다. |
| `toggle focus` | 집중 배경 어둡게를 켜거나 끕니다. |
| `get status` | 아래와 같은 JSON을 반환합니다. |

```json
{"deskLampEnabled":false,"focusEnabled":true,"isRunning":true,"paperEnabled":true,"paperPreset":"classicMatte","remainingSeconds":840,"timerState":"working","todayActiveSeconds":7260,"todayBreaks":5,"todayScreenScore":92}
```

`timerState`는 `stopped`, `working`, `preBreak`, `onBreak`, `paused` 중 하나입니다. 아직 점수를 매길 데이터가 없으면 `todayScreenScore`는 `null`입니다.

---

## 개인정보 보호

모든 사용 기록은 Mac에만 남습니다. 원격 측정도, 충돌 보고도, 계정도 없습니다.

- 통계는 `~/Library/Application Support/Daydreamer/stats.sqlite`에 저장되며 빠른 보기에서 언제든 지울 수 있습니다.
- 캘린더 이벤트는 해당 기능을 켠 경우에만, 진행 중인 회의를 확인하는 용도로만 읽습니다.
- 네트워크는 업데이트에만 사용합니다. 릴리스 빌드는 [Sparkle](https://sparkle-project.org)로 하루에 한 번 GitHub Pages의 파일을 확인하고 새 버전을 GitHub Releases에서 다운로드합니다. 디버그 빌드는 업데이트를 확인하지 않습니다.

---

## 소스에서 빌드

macOS 14 이상, Xcode 16 이상, [XcodeGen](https://github.com/yonaskolb/XcodeGen)이 필요합니다.

```bash
brew install xcodegen
git clone https://github.com/lzhgus/daydreamer.git
cd daydreamer
xcodegen generate
open Daydreamer.xcodeproj
```

빌드는 임시(ad hoc) 서명되므로 개발자 인증서가 필요 없습니다.

### 테스트

```bash
xcodebuild test -project Daydreamer.xcodeproj -scheme Daydreamer \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
```

함께 만들고 싶다면 [CONTRIBUTING.md](CONTRIBUTING.md)를 읽어 주세요.

---

## 라이선스

[MIT](LICENSE). 포함된 Great Vibes 서체는 [SIL Open Font License](Daydreamer/Resources/Fonts/OFL.txt)를 따릅니다.
