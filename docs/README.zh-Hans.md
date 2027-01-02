<p align="center">
<img src="../img/tinyrecorder-header.png" alt="TinyRecorder" width="800">
</p>
<h3 align="center">免费开源的 macOS 原生轻量化录屏与系统内录工具（macOS 12.3–27）</h3>
<p align="center">
<a href="https://github.com/33to9/TinyRecorder/releases/latest"><img src="https://img.shields.io/github/v/release/33to9/TinyRecorder?style=flat" alt="Latest release"></a> <a href="https://github.com/33to9/TinyRecorder/releases"><img src="https://img.shields.io/github/downloads/33to9/TinyRecorder/total?style=flat" alt="Total downloads"></a> <a href="https://github.com/33to9/TinyRecorder/releases/latest"><img src="https://img.shields.io/github/downloads/33to9/TinyRecorder/latest/total?style=flat" alt="Downloads of the latest release"></a> <a href="https://github.com/33to9/TinyRecorder/blob/main/LICENSE"><img src="https://img.shields.io/github/license/33to9/TinyRecorder?style=flat" alt="License"></a> <a href="https://buymeacoffee.com/tinyrecorder"><img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Support-FFDD00?style=flat&logo=buy-me-a-coffee&logoColor=black" alt="Buy Me a Coffee"></a>
</p>
<p align="center">
<a href="https://www.tinyrecorder.app/zh-Hans/"><b>官网：www.tinyrecorder.app</b></a> · <a href="https://x.com/TinyRecorderapp"><b>X：@TinyRecorderapp</b></a> · <a href="https://www.tinyrecorder.app/zh-Hans/#video"><b>▶ 快速上手视频（英文）</b></a>
</p>
<p align="center">
<a href="../README.md">English</a> · <b>简体中文</b> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.it.md">Italiano</a> · <a href="README.ja.md">日本語</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a>
</p>

> **TinyRecorder** 是一款免费开源（约 3.3 MB 安装包）的 macOS 原生录屏工具，基于 ScreenCaptureKit 构建，适用于日常演示、会议、网课与访谈——原生内录系统声音（免装 BlackHole）、支持纯音频录制、录前与菜单栏实时麦克风音量条/200% 增益与断连自动回退、浮窗直接拖拽分享、内置零依赖 GIF 导出、一键压缩至 `<10 MB`、录屏隐私隐身保护、每 10 秒分段防崩写入、剪辑友好独立双音轨，以及面向启动器、脚本和 AI Agent 的 `tinyrecorder` CLI、可选 `tinyrecorder://` URL Scheme、录后快捷指令/脚本与完整 AppleScript 接口。无机器人入会、无账号、无水印、无广告。


https://github.com/user-attachments/assets/bf8c2512-a823-40e2-bb89-748e7202bd74

## 核心亮点

- **免驱动内录系统声 · 麦克风防翻车**：macOS 13+ 免装 BlackHole 开箱直录系统声与麦克风，也支持纯录音频（AAC、MP3、Opus、ALAC、FLAC）。开录前与菜单栏实时显示麦克风电平条，避免讲完 15 分钟才发现没收进人声；人声偏小可开最高 200% 软限幅增益，外接麦半路拔掉自动切回默认麦继续录。默认合并主音轨确保常规播放器直接有声，关闭 **偏好设置 → 输出设置 → 将麦克风录制到主音轨** 即可保存为独立双音轨，方便剪映、Final Cut Pro、Premiere 或 DaVinci Resolve 后期调音。
- **本地录会议、网课与访谈**：直接录制会议应用、指定窗口或纯音频（AAC / MP3 / Opus / ALAC / FLAC），支持系统声与麦克风分轨、通知与敏感应用隐私隐藏、10 秒防崩分段守护长会议，以及录后快捷指令/脚本自动上传或转写。不会有机器人加入你的会议，也不上传云端，文件始终留在你的 Mac 本地。
- **浮窗拖走即发 · 内置 GIF 与一键压缩**：录完直接从非抢焦悬浮预览窗拖进微信、Slack、GitHub、访达或剪辑软件；内置免第三方一键转 GIF，或一键压成 10 MB 以内 MP4 便于分享，原始录像始终保留不动。
- **录屏防社死隐私保护**：自动排除指定敏感应用（即使录制中途新启动的窗口也不会露帧）、系统通知横幅（macOS 14+ 含桌面小组件）、桌面文件、控制中心图标与 TinyRecorder 自身。
- **断电防崩 & 剪辑友好输出**：视频每 10 秒分段写入并监测磁盘余量，崩溃或断电也不会整片报废；支持 H.265 / H.264、HDR（macOS 15+）与透明 Alpha 通道输出。
- **启动器一键录发 · 录后脚本 · AI Agent**：支持按需开启的 `tinyrecorder://` 链接（在 Raycast、Alfred、快捷指令或 Stream Deck 绑一条 `tinyrecorder://toggle-copy` 一键录完粘贴）；支持每次录完在后台自动运行 macOS 快捷指令或自定义脚本（自动上传/转文字/归档）；内置 `tinyrecorder` CLI（含 `skill` 指南输出与 zsh/bash 自动补全）和完整 AppleScript，方便 Claude Code 或 Codex 自主录屏抽帧。
- **轻量原生 · 专为日常演示与会议打造（macOS 12.3–27）**：仅约 3.3 MB 通用安装包（Apple Silicon 与 Intel），自动记住上次选用的副屏与各屏选区，窗口选择器一键对齐 1080p / 720p 等标准尺寸，并支持数据线直录 iPhone/iPad，持续适配包括 macOS 27（Golden Gate）在内的最新系统。

## 能录什么

- 全屏（自动记住上次屏幕）、选定区域（按屏记忆）、一个或多个窗口（内置 1280×720 / 1440×900 / 1600×900 / 1920×1080 / 800×600 一键尺寸预设）、单个应用
- 只录系统声音，可同时录麦克风
- **连接到 Mac 的 iPhone 或 iPad**，见下文
- 录制时显示摄像头悬浮窗、演讲者前置（macOS 14 及以上）
- 录制期间可通过菜单栏、顶部 **录制** 菜单（`⌘.` 停止）、程序坞右键菜单或悬浮控制条停止、暂停和静音

### 录制 iPhone / iPad

TinyRecorder 可以录制连接到 Mac 的 iPhone 或 iPad 的屏幕。它运行在 Mac 上，不是 iOS App。

1. 用 USB 数据线连接设备，解锁设备；如果弹出提示，点 **信任**。
2. 在 TinyRecorder 的录制工具栏中点 **录制移动设备**，会列出已连接的设备。
3. 按需打开 **静音**、在 **预设** 中选择画质，然后点设备名开始录制。

macOS 把设备当成一个外接摄像头，所以需要的是 **摄像头** 权限，而不是屏幕录制权限。如果列表里没有设备，请重新插拔数据线，并确认设备已解锁。

## 系统要求

- macOS 12.3 及更高版本

## 安装

### 方式一：一行命令安装（推荐，不会被系统拦截）

打开「终端」，粘贴并回车：

```bash
curl -fsSL https://dl.tinyrecorder.app/install.sh | bash
```

脚本会直接下载最新版（无需 GitHub 账号，如直连失败会自动回退到 GitHub）、校验 SHA-256 与代码签名，然后安装到「应用程序」并打开。用 curl 下载的文件不带隔离标记，所以首次打开不会被 Gatekeeper 拦截。脚本很短，可以先[看一眼](../install.sh)再运行。

### 方式二：Homebrew

```bash
brew install --cask 33to9/tap/tinyrecorder
```

如果你先用 `brew tap 33to9/tap` 单独添加了 tap，Homebrew 7 及以上版本要先运行 `brew trust 33to9/tap` 才会读取其中的 cask。上面的命令会自动完成这一步。

### 方式三：下载 DMG

从[官网直接下载](https://www.tinyrecorder.app/zh-Hans/download)（无需 GitHub 账号）或从 [GitHub Releases](https://github.com/33to9/TinyRecorder/releases/latest) 下载最新的 `TinyRecorder_vX.Y.Z.dmg`，打开后拖入「应用程序」文件夹。

App 未经 Apple 公证，第一次打开会被拦截一次：
- **macOS 15 及以上**：双击一次（会弹出提示），然后打开 **系统设置 → 隐私与安全性**，往下滚动，点 **仍要打开**
- **macOS 12–14**：**右键点击 App → 打开**

### 以后怎么升级

在应用内点 **检查程序更新…** 即可：不用重新下载，不会被拦截，权限也会保留。

## 所需权限

| 权限 | 用途 |
|---|---|
| 屏幕录制 | 录制屏幕 / 窗口 / 应用 / 系统声音 |
| 麦克风 | 录制人声 |
| 摄像头 | 摄像头悬浮窗 / 演讲者前置 / 录制 iPhone、iPad |
| 辅助功能（可选） | 仅在窗口选择器中使用一键尺寸预设（如 720p / 1080p）时需要 |

### 首次使用引导

第一次打开时，会出现一个分步引导窗：

1. **屏幕录制权限**：点 **开始授权**，在 **系统设置 → 隐私与安全性 → 录屏与系统录音** 中打开 **TinyRecorder** 的开关。引导窗出现绿色对勾后，3 秒内自动重启（也可以立即重启）。
2. **麦克风**（可跳过）：需要边录边讲解的话现在允许，第一次录制时就不会被弹窗打断。
3. **默认格式**：H.265 / H.264、MP4 / MOV，之后可在偏好设置里修改。
4. **开始**：告诉你在哪里开始录制（菜单栏图标 / 程序坞），然后打开录制工具栏。

### 升级后一直弹出授权窗口

从 v1.7.15 起，App 使用固定证书签名，应用内升级会保留权限。一般只有从更早的版本升级时，才会遇到这个问题。

如果 TinyRecorder 的开关已经打开、打不开，或者点任何功能键都弹出授权引导窗，说明系统里的权限记录属于旧版本（macOS 按应用的代码签名记录权限，而签名已经变了）。任选一种方法修复：

- 在授权引导窗中点击 **重置授权并重启**，然后重新授权；或
- **偏好设置 → 一般设置 → 权限 → 屏幕录制权限 → 修复…**；或
- 退出 TinyRecorder，在终端执行 `tccutil reset ScreenCapture com.33to9.TinyRecorder`，再打开 TinyRecorder 重新授权。

## 隐私

录像只保存在你的 Mac 上，不会上传。为了改进应用，TinyRecorder 会通过 [TelemetryDeck](https://telemetrydeck.com/privacy/) 发送匿名使用统计：应用和 macOS 版本、语言、Mac 机型，以及每次录制的类型（全屏、窗口、区域、音频等）、格式、编码器、帧率、是否开启麦克风及其增益档位、是否开启隐藏系统通知、时长、是否保存成功，录制失败时还有错误代码。每次录制会带一个随机 ID，用来关联这些数据，它与你本人和文件都无关。打开录制选择器、选中目标或未开始录制就关闭也会带一个随机选择 ID；若应用在录制或保存途中退出或崩溃，下次启动会补报该次未完成的尝试（仅包含该随机 ID、类型、来源和最后阶段）。此外还会发送首次引导走到了哪一步、是否中途关闭、是否请求并获得了录屏和麦克风权限、悬浮预览窗的操作类型（如拖拽、复制、裁剪、分享及文件种类）、内置 GIF 或 10 MB 压缩导出的结果（耗时、体积压缩比区间，或失败原因与错误代码）、外接麦克风断开是否成功回退、窗口尺寸预设使用情况，以及录后快捷指令或脚本的触发方式与执行结果。每次录制还会记录是从哪里开始的（工具栏、菜单栏、快捷键、脚本、URL 链接或命令行工具），以及是不是第一次录制。绝不发送录像内容、文件名、文件夹、窗口或应用标题，也不发送错误信息原文。没有账户或用户 ID：应用会生成一个随机标识符，发送前经过哈希处理，TelemetryDeck 也不保存 IP 地址。如需关闭，请打开 偏好设置 › 一般设置 › 隐私，关闭“共享匿名使用数据”。

使用统计默认开启。详细说明：[隐私页](https://www.tinyrecorder.app/zh-Hans/privacy)。

## 命令行工具

TinyRecorder 自带 `tinyrecorder` 命令。用 Homebrew 安装时会自动配置好；一键安装脚本在不需要密码时也会自动链接。否则选择 **TinyRecorder › 安装命令行工具…**（1.8.22 及以上版本，偏好设置 › 一般设置中也有），或运行一次下面的命令：

```bash
sudo mkdir -p /usr/local/bin && sudo ln -sfn /Applications/TinyRecorder.app/Contents/Resources/tinyrecorder /usr/local/bin/tinyrecorder
```

之后就可以这样用：

```bash
tinyrecorder record screen 1 --duration 10
tinyrecorder list windows --app TextEdit          # 窗口 ID、标题和尺寸
tinyrecorder record window --id 1234 --output ~/Desktop/demo.mp4
tinyrecorder status
tinyrecorder stop
tinyrecorder record area 0,0,1280,720 --duration 5 --quiet
tinyrecorder frames ~/Desktop/demo.mp4 --sheet    # 一张图看清录了什么
tinyrecorder screenshot window --id 1234 --output shot.png
tinyrecorder doctor                               # 检查权限和保存文件夹
```

`record` 会等录制真正开始后才返回，`stop` 会等文件保存完成后打印文件路径，加上 `--json` 时命令输出 JSON（JSON 对象，`list` 输出 JSON 数组）。

- `list displays`、`list windows` 和 `list apps` 列出可以录制的对象，附带屏幕编号和窗口 ID。
- `record area X,Y,WIDTH,HEIGHT` 录制指定区域，以点为单位、从屏幕左上角算起（其他屏幕用 `--display N`），不用拖动鼠标。
- `screenshot` 把屏幕、窗口或区域保存为 PNG（`--output` 以 `.jpg`/`.jpeg` 结尾时保存为 JPEG），并打印文件路径。它用的是 TinyRecorder 的屏幕录制权限，终端不需要单独授权（需要 macOS 14 及以上版本）。
- `--output PATH` 把录制保存为指定的文件名。`config --format mp4|mov --codec h264|h265` 设置文件格式和编码。
- `--quiet` 立即开始录制，结束后也不显示预览，不会挡住录制内容或下一张截图（`--no-countdown` 和 `--no-preview` 各只做其中一项）。
- `frames FILE` 从录制中保存静态画面（`--every 2`、`--count 8`，或用 `--sheet` 生成一张带时间的缩略图总览），智能体不用播放视频就能检查录到了什么。
- `doctor` 检查所需的一切是否就绪：屏幕录制权限、控制 TinyRecorder 的权限、PATH 中的命令，以及保存文件夹。`config --show` 打印当前设置。
- `skill` 直接输出给 AI 编程智能体使用的指南（加 `--json` 返回 JSON）。`completion zsh` 和 `completion bash` 输出 Shell 自动补全脚本。

运行 `tinyrecorder help` 查看所有命令和选项。`list`、`screenshot`、`record area X,Y,WIDTH,HEIGHT`、`--id`、`--output`、`--format` 和 `--codec` 需要 1.8.25 及以上版本；`doctor`、`frames`、`config --show`、`--quiet`、`--no-countdown` 和 `--no-preview` 需要 1.8.26 及以上版本；`skill` 和 `completion` 需要 1.8.57 及以上版本。

### 配合 AI 智能体使用

Claude Code、Codex、Cursor 等编程智能体能执行终端命令，所以可以用 `tinyrecorder` 录屏，比如录下它复现的 bug，或它刚做好的功能的演示。可直接运行 `tinyrecorder skill` 获取最新说明，或把下面这段加到项目的 `CLAUDE.md` 或 `AGENTS.md` 里：

```markdown
## 录屏
本机已安装 TinyRecorder，可以用 `tinyrecorder` 命令录屏：
- 如果命令出错，运行 `tinyrecorder doctor`，并把结果告诉我。
- `tinyrecorder record screen 1 --duration 15 --quiet --json`：录主屏幕 15 秒，输出 {"file": "<路径>"}。
- `tinyrecorder frames <路径> --sheet --json`：把录制中的画面保存成一张图；看这张图来检查录到了什么。
- `tinyrecorder list windows --json`：列出窗口及其 ID；`tinyrecorder record window --id <ID>` 开始录制其中一个窗口，`tinyrecorder stop --json` 停止并输出文件路径。
- `tinyrecorder screenshot window --id <ID> --json`（或 `screenshot screen 1`）：保存 PNG，输出 {"file": "<路径>"}。
- `--output <路径>`：用在 `record` 上，指定录制保存的位置。
- `tinyrecorder status --json`：查看是否正在录制。
出错时错误信息写到 stderr，退出码不为 0。运行 `tinyrecorder help` 查看所有选项。
```

macOS 仍会请你授权一次屏幕录制，以及允许终端控制 TinyRecorder；录制时菜单栏会显示正在录制，所以不会在你不知情的情况下录屏。

## URL Scheme

针对 Raycast、Alfred、快捷指令和 Stream Deck，TinyRecorder 支持通过 `tinyrecorder://` 链接快速控制（1.8.57 及以上版本）。使用前请先在 **偏好设置 → 一般设置** 中开启 **允许 URL Scheme 自动化**（默认关闭，防止网页链接意外触发录屏）。

- `tinyrecorder://toggle` — 开始录制上次选中（或当前鼠标所在）的屏幕，或停止正在进行的录制
- `tinyrecorder://toggle-copy` — 开始/停止录制，并在保存完成后将文件复制到剪贴板
- `tinyrecorder://record/screen`、`record/area`、`record/window`、`record/app`、`record/audio` — 开始录制或打开对应选择器（`?display=N` 适用于 `screen`/`toggle`，`?copy=1` 与 `?quiet=1` 适用于 `screen`/`area`/`audio`/`toggle`）
- `tinyrecorder://stop`、`pause`、`resume`、`mute`、`discard`、`open-folder` — 控制当前录制或打开保存文件夹

## 录后自动操作

在 **偏好设置 → 录制设置 → 录制完成后** 中（1.8.57 及以上版本），可按需配置每次保存完成后在后台运行一个 **macOS 快捷指令** 或可执行 **自定义脚本**（`--quiet` / `?quiet=1` 静默录制时自动跳过）。TinyRecorder 会把成片路径作为快捷指令输入，或通过 `$1` 和 `TINYRECORDER_FILE`（以及 `TINYRECORDER_TYPE`）传给脚本。

## 自动化（AppleScript）

TinyRecorder 支持 AppleScript，可以在终端、快捷指令（**运行 AppleScript** 操作）、Raycast、Alfred、Keyboard Maestro 或你自己的脚本里开始和停止录制。

在终端里：

```bash
osascript -e 'tell application "TinyRecorder" to record screen numbered 1'
osascript -e 'tell application "TinyRecorder" to stop recording'
```

第一次运行时，macOS 会询问运行脚本的 App（比如“终端”）能否控制 TinyRecorder，点 **好**。以后可以在 **系统设置 → 隐私与安全性 → 自动化** 里修改。

| 命令 | 作用 |
|---|---|
| `record screen numbered 1` | 录制第 1 块屏幕（从 1 开始编号）。不带 `numbered` 时打开屏幕选择 |
| `record application named "Safari"` | 按名称录制某个 App。不带 `named` 时打开 App 选择 |
| `record window titled "标题" in application "Safari"` | 按完整标题录制一个窗口，`in application` 可省略。不带 `titled` 时打开窗口选择 |
| `record window identified by 1234` | 录制该 ID 的窗口（ID 可用 `list targets` 查看） |
| `record screen area` | 打开区域选择，用鼠标拖出要录的区域 |
| `record screen area rectangle "0,0,1280,720"` | 录制指定区域：x、y、宽、高，以点为单位，从屏幕左上角算起。加上 `display number 2` 可录其他屏幕 |
| `record system audio` | 只录系统声音。加上 `microphone true` 时本次同时录麦克风 |
| `pause recording` / `resume recording` | 暂停 / 继续录制 |
| `stop recording` | 停止并保存 |
| `stop recording with waiting until saved` | 停止录制，等文件保存完成（包括混音或转换）后返回文件路径；保存失败时返回错误。 |
| `recording status` | 返回当前状态（idle、countdown、starting、recording 或 paused），录制中还会返回录制类型和已录秒数。 |
| `discard recording` | 停止录制并永久丢弃未保存的文件 |
| `list targets showing "windows"` | 列出可以录制的窗口及其 ID，每行一个。也可以用 `"displays"` 和 `"apps"`；加上 `in application "Safari"` 缩小范围，或加上 `json true` 输出 JSON |
| `diagnose` | 检查屏幕录制和麦克风权限以及保存文件夹，并列出各项设置：每项一行（类别、状态、名称、值），或加上 `json true` 输出 JSON |
| `extract frames from file "/path/demo.mp4"` | 从录制中保存静态画面并返回文件路径。可以加上 `interval 2`、`frame count 8`、`contact sheet true`、`maximum width 640` 或 `saving to "/folder"` |
| `take screenshot` | 保存第 1 块屏幕的 PNG 截图并返回文件路径（需要 macOS 14 及以上版本）。可以加上 `display number 2`、`window identified by 1234`、`window titled "标题"` 或 `rectangle "x,y,w,h"`，以及 `saving to "~/shot.png"` |
| `configure …` | 修改录制设置（见下表） |

`configure` 可以带下面任意参数。修改会被保存，和在偏好设置里改是一样的；录制过程中不能使用。

| 参数 | 取值 |
|---|---|
| `fps` | 10、15、24、30、60、90、120、144 或 240 |
| `quality` | 1 = 低，2 = 中，3 = 高 |
| `hires` | `true` 为 Retina 分辨率 |
| `cursor` | 是否录制鼠标指针 |
| `sound` | 是否录制系统 / App 声音 |
| `microphone` | 是否录制麦克风 |
| `mic device` | 输入设备名称，或 `"default"` |
| `hdr` | HDR 录制（macOS 15 及以上） |
| `save folder` | 保存录制的文件夹，必须已存在，可以用 `~` |
| `file format` | `"mp4"` 或 `"mov"` |
| `video codec` | `"h264"` 或 `"h265"` |
| `countdown` | 开始录制前倒数，单位为秒（0 到 99） |
| `show preview` | 保存后是否显示预览缩略图 |

示例：录制第 1 块屏幕 1 分钟。

```applescript
tell application "TinyRecorder"
    configure fps 30 quality 2 cursor true save folder "~/Movies"
    record screen numbered 1
end tell
delay 60
tell application "TinyRecorder" to stop recording
```

注意：
- 录制命令会立即返回。如果设置了 **开始录制前倒数**（偏好设置 → 录制设置），录制会在倒数结束后才开始，`delay` 要把这段时间加上。
- 倒数期间发送 `stop recording` 或 `discard recording` 会取消这次录制；再发录制命令会被当作“已在录制”拒绝。
- 除了会打开选择窗口的命令，所有录制命令都可以带 `showing preview false`（结束后不显示预览、修剪器和通知）以及 `countdown 0`（立即开始），只对这一次录制有效。
- 除了会打开选择窗口的命令，所有录制命令都可以带 `saving to "/path/name"`：录制会保存到这里，并加上当前格式的扩展名。文件夹必须已存在，已有的文件不会被覆盖。
- 标题匹配到多个窗口时，命令会返回错误，请改用窗口 ID。App 的窗口分布在多块屏幕上时，TinyRecorder 会打开选择窗口让你手动选，此时命令也会返回错误。
- 出错时（已经在录制、没有在录制、没有屏幕录制权限）会把错误返回给脚本，`osascript` 会以出错状态退出。屏幕编号无效、找不到应用或窗口时也一样，不会弹出对话框。
- 录制 iPhone / iPad 时不支持 `pause`、`resume` 和 `discard`，`stop recording` 可以用。

## 从源码构建

依赖：Xcode 15+（含 macOS SDK）。

```bash
git clone https://github.com/33to9/TinyRecorder.git
cd TinyRecorder
open TinyRecorder.xcodeproj
# 选择 TinyRecorder scheme 后构建（⌘B / ⌘R）
```

CI 通过 GitHub Actions 构建（`.github/workflows/build.yml`）——推送 `v*` 标签即可发布 Release。

## 支持 TinyRecorder

TinyRecorder 100% 免费开源，无账号、无水印、无广告。如果它帮到了你，欢迎通过 [Buy Me a Coffee](https://buymeacoffee.com/tinyrecorder) 请作者喝杯咖啡，帮助覆盖每年 $99 的 Apple 公证费与新版 macOS 兼容维护成本。

Bug 反馈与功能建议请优先提交至 [GitHub Issues](https://github.com/33to9/TinyRecorder/issues)；如无 GitHub 账号，或涉及隐私、安全与合作事宜，请发邮件至 [hi@tinyrecorder.app](mailto:hi@tinyrecorder.app)。

## 许可证与致谢

本项目基于 **AGPL-3.0** 许可证（见 [LICENSE](../LICENSE)）。

TinyRecorder 是由社区持续维护的 [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder)（原作者 [lihaoyun6](https://github.com/lihaoyun6)，2025 年年中起停更）的延续版本，包含对 macOS 27 菜单栏控制失灵（上游 [#295](https://github.com/lihaoyun6/QuickRecorder/issues/295) / [#296](https://github.com/lihaoyun6/QuickRecorder/issues/296)）的修复及后续功能与系统兼容更新。

- 原项目：[QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) — Copyright © 2024 [lihaoyun6](https://github.com/lihaoyun6)
- 录屏引擎部分代码来自 [Azayaka](https://github.com/Mnpn/Azayaka)（@Mnpn）
- 维护者：[33to9](https://github.com/33to9) — Copyright © 2026–2027
