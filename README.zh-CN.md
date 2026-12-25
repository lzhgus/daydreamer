<p align="right">
  <a href="README.md">English</a> | <strong>简体中文</strong> | <a href="README.ja.md">日本語</a> | <a href="README.ko.md">한국어</a>
</p>

# Daydreamer

**开源的 macOS 护眼休息与专注工具。**

一款原生菜单栏 App：提醒你适时移开视线，让屏幕更柔和，并在工作时淡化干扰。免费，无需账号，没有遥测。

[![macOS 14.0+](https://img.shields.io/badge/macOS-14.0%2B-blue)](https://www.apple.com/macos/)
[![Swift 5.9](https://img.shields.io/badge/Swift-5.9-orange)](https://swift.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![GitHub stars](https://img.shields.io/github/stars/lzhgus/daydreamer?style=social)](https://github.com/lzhgus/daydreamer/stargazers)

<p align="center">
  <img src=".github/assets/hero.gif" alt="Daydreamer 2.0 演示" width="720">
</p>

<p align="center">
  <a href="https://github.com/lzhgus/daydreamer/releases/latest"><strong>下载 &rarr;</strong></a> &nbsp;&bull;&nbsp;
  <a href="#功能">功能</a> &nbsp;&bull;&nbsp;
  <a href="https://www.awesomemacapp.com/app/daydreamer">官网</a> &nbsp;&bull;&nbsp;
  <a href="#自动化">自动化</a> &nbsp;&bull;&nbsp;
  <a href="#从源码构建">从源码构建</a>
</p>

---

## 下载

从 [**GitHub Releases →**](https://github.com/lzhgus/daydreamer/releases/latest) 下载最新的已签名、已公证 DMG

或者用 Homebrew 安装：

```bash
brew install --cask lzhgus/tap/daydreamer
```

需要 macOS 14 Sonoma 或更高版本，支持 Apple 芯片和 Intel Mac。Daydreamer 会自动保持更新。

### 作者的其他 Mac App

- **[Capso](https://github.com/lzhgus/Capso)**：开源的截图与录屏工具
- **[MacQuit](https://www.awesomemacapp.com/app/macquit)**：在菜单栏退出、强制退出和管理正在运行的 App
- **[Shiguang 拾光](https://shiguang.lzhgus.com/)**：看图工具，压缩图片而肉眼看不出差别
- **[Awesome Mac App](https://www.awesomemacapp.com/)**：作者的全部原生 macOS App

---

## 界面一览

<table>
  <tr>
    <td align="center" width="50%"><img src=".github/assets/quick-look-now.png" alt="快速查看中的倒计时，以及纸纹、台灯和专注控制" width="228"><br><strong>快速查看：此刻</strong><br>倒计时，以及纸纹、台灯和专注控制</td>
    <td align="center" width="50%"><img src=".github/assets/quick-look-stats.png" alt="快速查看中的用眼评分与一周屏幕时间" width="228"><br><strong>快速查看：统计</strong><br>用眼评分与最近 7 天趋势</td>
  </tr>
  <tr>
    <td align="center" width="50%"><img src=".github/assets/desk-lamp-grid.png" alt="设置中的六种台灯预设" width="380"><br><strong>台灯</strong><br>六种暖光，可在屏幕上实时预览</td>
    <td align="center" width="50%"><img src=".github/assets/metal-scenes.png" alt="设置中的动态休息场景" width="380"><br><strong>休息场景</strong><br>由 Metal 渲染的动态画面</td>
  </tr>
</table>

---

## 功能

### 休息

- **休息提醒**：自定工作与休息时长，可加入长休息，每次休息前都会提前提醒。正在打字或拖动时，会等你停下来再开始。
- **定时休息**：在选定的日子里按固定时间休息，比如午餐。遇到通话或视频，最多等待 15 分钟。
- **跳过规则与每日限额**：可随时跳过、稍等片刻后跳过或禁止跳过，还能限制每天推迟和跳过的次数。
- **休息画面**：六款 Metal 动态场景，也可使用桌面墙纸或自己的图片，并配有语录和音乐。

### 懂得等待

- **智能暂停**：通话、看视频、使用全屏 App 或玩游戏时自动暂停；日历会议期间和使用指定 App 时也可暂停。语音输入不会被误认为通话。
- **自然休息**：离开 Mac 的时间会计为休息。闲置后回来时可以撤销。
- **工作时段与专注过滤条件**：只在工作时间运行，或在 macOS 专注模式开启时暂停。

### 更柔和的屏幕

- **纸纹**：六种原生渲染的纸张纹理，浅色与深色主题可分别选择，也可按 App 设置规则。
- **台灯**：六种从屏幕边缘洒下的可调暖光，悬停在预设上即可预览。
- **专注暗化**：调暗当前窗口或 App 之外的一切。

### 健康习惯

- **微提醒**：可选的小提醒：眨眨眼、坐直，或任何你添加的内容。休息、通话和看视频时不会打扰你。
- **用眼评分**：查看今天的屏幕时间、休息次数和最长连续用眼时间，以及 7 天趋势。
- **六种语言**：English、简体中文、日本語、한국어、Español 和 Français。

**使用自己的音乐：** 把音频文件放进 `~/Library/Application Support/Daydreamer/Music`，它们会与内置曲目一起随机播放。

---

## 自动化

跳过规则和每日限额对自动化同样有效。命令被拒绝时会返回原因。

### 全局快捷键

开始或停止 Daydreamer、立即休息，或开关专注暗化、纸纹和台灯。可在“设置 → 通用”中设定。

### 快捷指令与 Siri

在“快捷指令”App 中搜索 Daydreamer。

| 操作 | Siri 短语 |
|---|---|
| 立即休息 | “用Daydreamer开始休息” |
| 推迟休息 | “推迟Daydreamer休息” |
| 开始或停止 Daydreamer | “开始或停止Daydreamer” |
| 开关纸纹 | “开关Daydreamer纸纹” |
| 下一种纸纹 |  |
| 开关台灯 | “开关Daydreamer台灯” |
| 开关专注暗化 | “开关Daydreamer专注暗化” |
| 获取今日用眼小结 | “查看我的Daydreamer小结” |

### 专注过滤条件

在 macOS 专注模式开启时暂停或运行 Daydreamer。在“系统设置 → 专注模式 → 专注模式过滤条件”中添加。

### AppleScript

可在脚本编辑器、启动器或命令行中使用：

```bash
osascript -e 'tell application "Daydreamer" to start break'
```

| 命令 | |
|---|---|
| `start timer`, `stop timer` | 休息期间停止计时，会计为跳过。 |
| `start break` | 开始休息。 |
| `postpone break` | 推迟 5 分钟；用 `postpone break minutes 10` 可指定 1 到 120 分钟。 |
| `skip break` | 跳过当前休息。 |
| `toggle paper`, `cycle paper` | 开关纸纹，或切换到下一种。 |
| `toggle desk lamp` | 开关台灯。 |
| `toggle focus` | 开关专注暗化。 |
| `get status` | 返回 JSON，见下方。 |

```json
{"deskLampEnabled":false,"focusEnabled":true,"isRunning":true,"paperEnabled":true,"paperPreset":"classicMatte","remainingSeconds":840,"timerState":"working","todayActiveSeconds":7260,"todayBreaks":5,"todayScreenScore":92}
```

`timerState` 的值为 `stopped`、`working`、`preBreak`、`onBreak` 或 `paused`。还没有可评分的数据时，`todayScreenScore` 为 `null`。

---

## 隐私

你的使用数据只留在这台 Mac 上：没有遥测，没有崩溃上报，也不需要账号。

- 统计数据保存在 `~/Library/Application Support/Daydreamer/stats.sqlite`，可随时在快速查看中清除。
- 只有在你开启相关选项后，才会读取日历日程，并且仅用于判断会议是否正在进行。
- 唯一的网络连接用于更新。Release 版本通过 [Sparkle](https://sparkle-project.org) 每天检查一次 GitHub Pages 上的更新文件，并从 GitHub Releases 下载新版本。Debug 版本从不检查更新。

---

## 从源码构建

需要 macOS 14 或更高版本、Xcode 16 或更高版本，以及 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。

```bash
brew install xcodegen
git clone https://github.com/lzhgus/daydreamer.git
cd daydreamer
xcodegen generate
open Daydreamer.xcodeproj
```

构建使用 ad hoc 签名，不需要开发者证书。

### 测试

```bash
xcodebuild test -project Daydreamer.xcodeproj -scheme Daydreamer \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
```

想参与贡献？请看 [CONTRIBUTING.md](CONTRIBUTING.md)。

---

## 许可证

[MIT](LICENSE)。内置的 Great Vibes 字体采用 [SIL Open Font License](Daydreamer/Resources/Fonts/OFL.txt)。
