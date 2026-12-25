<p align="right">
  <a href="README.md">English</a> | <a href="README.zh-CN.md">简体中文</a> | <strong>日本語</strong> | <a href="README.ko.md">한국어</a>
</p>

# Daydreamer

**目の休憩と集中をサポートする、オープンソースのmacOSアプリ。**

画面から目を離すタイミングを知らせ、表示をやわらげ、作業中は気が散るものを暗くする、ネイティブのメニューバーアプリです。無料で、アカウントもテレメトリもありません。

[![macOS 14.0+](https://img.shields.io/badge/macOS-14.0%2B-blue)](https://www.apple.com/macos/)
[![Swift 5.9](https://img.shields.io/badge/Swift-5.9-orange)](https://swift.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![GitHub stars](https://img.shields.io/github/stars/lzhgus/daydreamer?style=social)](https://github.com/lzhgus/daydreamer/stargazers)

<p align="center">
  <img src=".github/assets/hero.gif" alt="Daydreamer 2.0 デモ" width="720">
</p>

<p align="center">
  <a href="https://github.com/lzhgus/daydreamer/releases/latest"><strong>ダウンロード &rarr;</strong></a> &nbsp;&bull;&nbsp;
  <a href="#機能">機能</a> &nbsp;&bull;&nbsp;
  <a href="https://www.awesomemacapp.com/app/daydreamer">公式サイト</a> &nbsp;&bull;&nbsp;
  <a href="#自動化">自動化</a> &nbsp;&bull;&nbsp;
  <a href="#ソースからビルド">ソースからビルド</a>
</p>

---

## ダウンロード

署名・公証済みの最新DMGは [**GitHub Releases →**](https://github.com/lzhgus/daydreamer/releases/latest) から入手できます

Homebrewでもインストールできます。

```bash
brew install --cask lzhgus/tap/daydreamer
```

macOS 14 Sonoma以降が必要です。AppleシリコンとIntelの両方に対応し、Daydreamerは自動で最新の状態に保たれます。

### 作者のほかのMacアプリ

- **[Capso](https://github.com/lzhgus/Capso)**：オープンソースのスクリーンショット・画面収録ツール
- **[MacQuit](https://www.awesomemacapp.com/app/macquit)**：実行中のアプリをメニューバーから終了、強制終了、管理
- **[Shiguang 拾光](https://shiguang.lzhgus.com/)**：見た目を変えずに画像を軽くできる写真ビューア
- **[Awesome Mac App](https://www.awesomemacapp.com/)**：作者のネイティブmacOSアプリ一覧

---

## 画面紹介

<table>
  <tr>
    <td align="center" width="50%"><img src=".github/assets/quick-look-now.png" alt="カウントダウンと、紙・ランプ・集中の操作を表示したクイックルック" width="228"><br><strong>クイックルック：現在</strong><br>カウントダウンと、紙・ランプ・集中の操作</td>
    <td align="center" width="50%"><img src=".github/assets/quick-look-stats.png" alt="スクリーンスコアと1週間の使用時間を表示したクイックルック" width="228"><br><strong>クイックルック：統計</strong><br>スクリーンスコアと過去7日間の推移</td>
  </tr>
  <tr>
    <td align="center" width="50%"><img src=".github/assets/desk-lamp-grid.png" alt="6種類のデスクランプが並ぶ設定画面" width="380"><br><strong>デスクランプ</strong><br>6種類の暖かな光を画面上でプレビュー</td>
    <td align="center" width="50%"><img src=".github/assets/metal-scenes.png" alt="アニメーションする休憩シーンが並ぶ設定画面" width="380"><br><strong>休憩シーン</strong><br>Metalで描画するアニメーション</td>
  </tr>
</table>

---

## 機能

### 休憩

- **休憩のお知らせ**：作業と休憩の長さを自由に設定し、長めの休憩も追加できます。休憩の前には予告が表示され、入力中やドラッグ中は手が止まるまで待ちます。
- **定時の休憩**：昼食など、選んだ曜日の決まった時刻に休憩します。通話や動画の再生中は、終わるまで最大15分待ちます。
- **スキップのルールと1日の上限**：いつでもスキップ可能、少し待てば可能、スキップ不可から選べます。延期とスキップの回数に1日の上限も設定できます。
- **休憩画面**：Metalで描く6種類のアニメーションシーンのほか、壁紙や好きな画像も使えます。名言と音楽付きです。

### 待つべきときを判断

- **スマート一時停止**：通話、動画、フルスクリーンアプリ、ゲームの間は一時停止します。カレンダーの会議中や、指定したアプリの使用中に止めることもできます。音声入力アプリを通話と間違えることはありません。
- **自然な休憩**：Macから離れていた時間を休憩として数えます。アイドル状態から戻ったときは取り消せます。
- **勤務時間と集中モードフィルタ**：仕事の時間だけ動かしたり、macOSの集中モード中に一時停止したりできます。

### 目にやさしい画面

- **紙の質感**：ネイティブに描画する6種類の紙目。ライトとダークで別々に選べ、アプリごとのルールも設定できます。
- **デスクランプ**：画面の端から広がる、調整可能な6種類の暖かな光。プリセットにポインタを重ねるとプレビューできます。
- **集中モード（Focus On）**：使用中のウインドウやアプリ以外を暗くします。

### 健康的な習慣

- **ナッジ**：まばたきや姿勢のほか、自分で追加した内容もさりげなく知らせます。休憩、通話、動画の邪魔はしません。
- **スクリーンスコア**：今日の画面使用時間、休憩回数、最長の連続使用時間と、7日間の推移を確認できます。
- **6言語に対応**：English、简体中文、日本語、한국어、Español、Français。

**好きな音楽を使う：** 音声ファイルを `~/Library/Application Support/Daydreamer/Music` に入れると、内蔵曲と一緒にシャッフル再生されます。

---

## 自動化

スキップのルールと1日の上限は自動化にも適用されます。実行できなかったコマンドは理由を返します。

### グローバルショートカット

Daydreamerの開始と停止、休憩の開始、集中モード・紙の質感・デスクランプの切り替えができます。「設定 → 一般」で設定します。

### ショートカットとSiri

「ショートカット」アプリでDaydreamerを検索してください。

| アクション | Siriのフレーズ |
|---|---|
| 今すぐ休憩を開始 | 「Daydreamerで休憩を開始」 |
| 休憩を延期 | 「Daydreamerの休憩を延期」 |
| Daydreamerを開始または停止 | 「Daydreamerを開始または停止」 |
| 紙の質感を切り替える | 「Daydreamerの紙の質感を切り替える」 |
| 次の紙の質感 |  |
| デスクランプを切り替える | 「Daydreamerのデスクランプを切り替える」 |
| 集中のための減光を切り替える | 「Daydreamerの集中のための減光を切り替える」 |
| 今日の目の健康サマリーを取得 | 「Daydreamerのサマリーを表示」 |

### 集中モードフィルタ

macOSの集中モードに合わせてDaydreamerを一時停止、または動作させます。「システム設定 → 集中モード → 集中モードフィルタ」で追加します。

### AppleScript

スクリプトエディタ、ランチャー、コマンドラインから使えます。

```bash
osascript -e 'tell application "Daydreamer" to start break'
```

| コマンド | |
|---|---|
| `start timer`, `stop timer` | 休憩中に停止すると、スキップとして数えます。 |
| `start break` | 休憩を開始します。 |
| `postpone break` | 5分延期します。`postpone break minutes 10` のように1〜120分を指定できます。 |
| `skip break` | 現在の休憩をスキップします。 |
| `toggle paper`, `cycle paper` | 紙の質感のオンとオフを切り替えるか、次の質感に変えます。 |
| `toggle desk lamp` | デスクランプのオンとオフを切り替えます。 |
| `toggle focus` | 集中のための減光のオンとオフを切り替えます。 |
| `get status` | 下記のJSONを返します。 |

```json
{"deskLampEnabled":false,"focusEnabled":true,"isRunning":true,"paperEnabled":true,"paperPreset":"classicMatte","remainingSeconds":840,"timerState":"working","todayActiveSeconds":7260,"todayBreaks":5,"todayScreenScore":92}
```

`timerState` は `stopped`、`working`、`preBreak`、`onBreak`、`paused` のいずれかです。採点できるデータがまだない場合、`todayScreenScore` は `null` になります。

---

## プライバシー

利用データはすべてMacの中に残ります。テレメトリもクラッシュレポートの送信もなく、アカウントも不要です。

- 統計は `~/Library/Application Support/Daydreamer/stats.sqlite` に保存され、クイックルックからいつでも消去できます。
- カレンダーの予定は、設定を有効にした場合に限り、進行中の会議を見つけるためだけに読み取ります。
- ネットワーク接続はアップデートのためだけに使います。リリースビルドは [Sparkle](https://sparkle-project.org) でGitHub Pages上のファイルを1日1回確認し、新しいバージョンをGitHub Releasesからダウンロードします。デバッグビルドは確認を行いません。

---

## ソースからビルド

macOS 14以降、Xcode 16以降、[XcodeGen](https://github.com/yonaskolb/XcodeGen) が必要です。

```bash
brew install xcodegen
git clone https://github.com/lzhgus/daydreamer.git
cd daydreamer
xcodegen generate
open Daydreamer.xcodeproj
```

ビルドはアドホック署名されるため、デベロッパ証明書は不要です。

### テスト

```bash
xcodebuild test -project Daydreamer.xcodeproj -scheme Daydreamer \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
```

開発に参加するには [CONTRIBUTING.md](CONTRIBUTING.md) をご覧ください。

---

## ライセンス

[MIT](LICENSE)。同梱のGreat Vibesフォントは [SIL Open Font License](Daydreamer/Resources/Fonts/OFL.txt) で提供されています。
