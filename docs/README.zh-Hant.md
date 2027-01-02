<p align="center">
<img src="../img/tinyrecorder-header.png" alt="TinyRecorder" width="800">
</p>
<h3 align="center">免費開源的 macOS 原生輕量錄影與系統內錄工具（macOS 12.3–27）</h3>
<p align="center">
<a href="https://github.com/33to9/TinyRecorder/releases/latest"><img src="https://img.shields.io/github/v/release/33to9/TinyRecorder?style=flat" alt="Latest release"></a> <a href="https://github.com/33to9/TinyRecorder/releases"><img src="https://img.shields.io/github/downloads/33to9/TinyRecorder/total?style=flat" alt="Total downloads"></a> <a href="https://github.com/33to9/TinyRecorder/releases/latest"><img src="https://img.shields.io/github/downloads/33to9/TinyRecorder/latest/total?style=flat" alt="Downloads of the latest release"></a> <a href="https://github.com/33to9/TinyRecorder/blob/main/LICENSE"><img src="https://img.shields.io/github/license/33to9/TinyRecorder?style=flat" alt="License"></a> <a href="https://buymeacoffee.com/tinyrecorder"><img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Support-FFDD00?style=flat&logo=buy-me-a-coffee&logoColor=black" alt="Buy Me a Coffee"></a>
</p>
<p align="center">
<a href="https://www.tinyrecorder.app/zh-Hant/"><b>官方網站：www.tinyrecorder.app</b></a> · <a href="https://x.com/TinyRecorderapp"><b>X：@TinyRecorderapp</b></a> · <a href="https://www.tinyrecorder.app/zh-Hant/#video"><b>▶ 快速上手影片（英文）</b></a>
</p>
<p align="center">
<a href="../README.md">English</a> · <a href="README.zh-Hans.md">简体中文</a> · <b>繁體中文</b> · <a href="README.it.md">Italiano</a> · <a href="README.ja.md">日本語</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a>
</p>

> **TinyRecorder** 是一款免費開源（約 3.3 MB 安裝檔）的 macOS 原生螢幕錄影工具，基於 ScreenCaptureKit 打造，適用於日常示範、會議、課程與訪談——原生內錄系統聲音（免裝 BlackHole）、支援純音訊錄製、錄前與選單列即時麥克風音量表／200% 增益與中斷自動回退、浮動預覽直接拖曳分享、內建零依賴 GIF 匯出、一鍵壓縮至 `<10 MB`、錄影隱私隱藏保護、每 10 秒分段防崩寫入、剪輯友善獨立雙音軌，以及面向啟動器、指令碼與 AI Agent 的 `tinyrecorder` CLI、可選 `tinyrecorder://` URL Scheme、錄後捷徑／指令碼與完整 AppleScript 介面。無機器人入會、無帳號、無浮水印、無廣告。


https://github.com/user-attachments/assets/bf8c2512-a823-40e2-bb89-748e7202bd74

## 核心亮點

- **免驅動內錄系統聲 · 麥克風防翻車**：macOS 13+ 免裝 BlackHole 直接同時錄製系統聲音與麥克風，也能純錄音訊（AAC、MP3、Opus、ALAC、FLAC）。開錄前與選單列即時顯示麥克風音量表，不再講完 15 分鐘才發現沒收到聲音；人聲偏小可開最高 200% 軟限幅增益，外接麥克風中斷時自動切回預設麥克風繼續錄。預設合併主音軌確保一般播放器正常播放，關閉 **偏好設定 → 輸出設定 → 將麥克風錄製到主音軌** 即可存為獨立雙音軌，方便 Final Cut Pro、Premiere、DaVinci Resolve 或 CapCut 後期調音。
- **本機錄製會議、課程與訪談**：直接錄製會議應用程式、指定視窗或純音訊（AAC / MP3 / Opus / ALAC / FLAC），支援系統聲與麥克風分軌、通知與敏感 App 隱私遮蔽、10 秒防當機分段守護長通話，以及錄後捷徑／指令碼自動上傳或轉逐字稿。不會有機器人加入你的會議，也不會上傳雲端，檔案永遠留在你的 Mac 本機。
- **浮窗拖曳即傳 · 內建 GIF 與一鍵壓縮**：錄完直接從不搶焦點的浮動預覽拖進 Slack、GitHub、LINE、Finder 或剪輯軟體；內建無需第三方軟體的一鍵轉 GIF，或一鍵壓成 10 MB 以內 MP4 便於分享，原始錄影檔案維持不動。
- **錄影隱私隱藏保護**：自動排除指定的敏感應用程式（包含錄影中途新開啟的視窗）、系統通知橫幅（macOS 14+ 含桌面小工具）、桌面檔案、控制中心圖示與 TinyRecorder 本身。
- **斷電防崩 & 剪輯友善輸出**：每 10 秒分段寫入並持續監測可用磁碟空間，當機或斷電也不會整段報廢；支援 H.265 / H.264、HDR（macOS 15+）與透明 Alpha 通道輸出。
- **啟動器一鍵錄傳 · 錄後指令碼 · AI Agent**：支援手動啟用的 `tinyrecorder://` 連結（在 Raycast、Alfred、捷徑或 Stream Deck 綁定 `tinyrecorder://toggle-copy` 一鍵錄完貼上）；支援每次儲存後於背景自動執行 macOS 捷徑或自訂指令碼（上傳／轉逐字稿／歸檔）；內建 `tinyrecorder` CLI（含 `skill` 指南輸出與 zsh／bash 自動補全）與完整 AppleScript，方便 Claude Code 或 Codex 自主錄影與抽幀。
- **輕量原生 · 專為日常示範與會議打造（macOS 12.3–27）**：僅約 3.3 MB 通用安裝檔（Apple Silicon 與 Intel），自動記住上次選用的外接螢幕與各螢幕選區，視窗選擇器一鍵對齊 1080p／720p 等標準尺寸，並支援 USB 錄製 iPhone/iPad，持續維護包含 macOS 27（Golden Gate）在內的最新系統。

## 可以錄製什麼

- 整個螢幕（自動記住上次螢幕）、選取的區域（依螢幕記憶）、一個或多個視窗（內建 1280×720 / 1440×900 / 1600×900 / 1920×1080 / 800×600 一鍵尺寸預設），或單一應用程式
- 只錄系統聲音，可選擇是否同時收錄麥克風
- **連接的 iPhone 或 iPad**：詳見下方說明
- 錄影時顯示攝影機懸浮視窗與「發表人置前」（macOS 14 以上版本）
- 錄製期間可透過選單列、頂部 **錄製** 選單（`⌘.` 停止）、Dock 右鍵選單或懸浮控制條停止、暫停與靜音

### 錄製 iPhone／iPad

TinyRecorder 可以錄製連接到 Mac 的 iPhone 或 iPad 螢幕。它是在 Mac 上執行的應用程式，並非 iOS App。

1. 以 USB 傳輸線連接裝置，解鎖後若出現提示，請點一下「**信任**」。
2. 在 TinyRecorder 的錄製工具列中，按一下**錄製行動裝置**，即會列出已連接的裝置。
3. 視需要開啟**靜音**並選擇**預設**（畫質），然後按一下裝置名稱即可開始錄影。

macOS 會將裝置視為外接攝影機，因此需要的是**相機**權限（而非螢幕錄製權限）。如果清單中沒有出現裝置，請重新連接傳輸線，並確認裝置已解鎖。

## 系統需求

- macOS 12.3 或以上版本

## 安裝

### 方式一：一行指令安裝（推薦，不會出現 Gatekeeper 警告）

打開「終端機」，貼上以下指令並按下 Return 鍵：

```bash
curl -fsSL https://dl.tinyrecorder.app/install.sh | bash
```

此指令碼會直接下載最新版本（無需 GitHub 帳號，若直連失敗會自動回退至 GitHub），驗證其 SHA-256 與程式碼簽章，安裝到「應用程式」檔案夾並打開。以 curl 下載的檔案不帶隔離標記，因此 macOS 不會阻擋首次啟動。指令碼很短，歡迎先[閱讀內容](../install.sh)。

### 方式二：Homebrew

```bash
brew install --cask 33to9/tap/tinyrecorder
```

如果你先用 `brew tap 33to9/tap` 單獨加入了 tap，Homebrew 7 及以上版本要先執行 `brew trust 33to9/tap` 才會讀取其中的 cask。上面的指令會自動完成這一步。

### 方式三：DMG

從[官方網站直接下載](https://www.tinyrecorder.app/zh-Hant/download)（無需 GitHub 帳號）或從 [GitHub Releases](https://github.com/33to9/TinyRecorder/releases/latest) 下載最新的 `TinyRecorder_vX.Y.Z.dmg`，打開後將 TinyRecorder 拖移到「應用程式」檔案夾。

由於此應用程式未經 Apple 公證，macOS 會阻擋一次首次啟動：
- **macOS 15 及以上版本**：按兩下應用程式（會出現警告），接著打開「**系統設定**」→「**隱私權與安全性**」，向下捲動並按一下「**強制打開**」
- **macOS 12–14**：在應用程式上按右鍵 →「**打開**」

### 更新

在應用程式中使用**檢查程式更新…**即可：不必自行下載，不會出現 Gatekeeper 警告，權限也會保留。

## 所需權限

| 權限 | 用途 |
|---|---|
| 螢幕錄製 | 錄製螢幕／視窗／應用程式／系統聲音 |
| 麥克風 | 錄下你的聲音 |
| 相機 | 攝影機懸浮視窗／發表人置前／錄製 iPhone 或 iPad |
| 輔助使用（選用） | 僅在視窗選擇器中使用一鍵預設尺寸（例如 720p／1080p）時需要 |

### 首次啟動設定

首次啟動時，會出現簡短的逐步設定導引：

1. **螢幕錄製**：按一下**開始授權**，然後在「**系統設定**」→「**隱私權與安全性**」→「**螢幕與系統錄音**」中開啟 **TinyRecorder**。導引顯示綠色勾號後，TinyRecorder 會在 3 秒後自動重新啟動（也可以立即重新啟動）。
2. **麥克風**（選用）：如果需要旁白，建議現在就允許，以免第一次錄影被系統提示中斷。
3. **預設格式**：H.265／H.264 與 MP4／MOV，之後可在偏好設定中變更。
4. **開始**：告訴你從哪裡開始錄影（選單列圖示／Dock），並打開錄製工具列。

### 更新後權限導引一直出現

從 v1.7.15 起，應用程式改用固定憑證簽署，因此透過應用程式內更新會保留權限。通常只有從舊版本更新時才會遇到這個情況。

如果 TinyRecorder 的開關已經開啟、無法保持開啟，或是每個按鈕仍會打開權限導引，代表 macOS 中的權限紀錄屬於舊版本（macOS 會將權限與應用程式的程式碼簽章綁定，而簽章已經變更）。可用以下任一方式解決：

- 在權限導引中按一下**重設授權並重新啟動**，然後重新授予權限；或
- 「**偏好設定**」→「**一般設定**」→「**權限**」→「**螢幕錄製權限**」→「**修復…**」；或
- 結束 TinyRecorder，在「終端機」中執行 `tccutil reset ScreenCapture com.33to9.TinyRecorder`，再重新打開 TinyRecorder 並授予權限。

## 隱私權

錄影只保存在你的 Mac 上，不會上傳。為了改善應用程式，TinyRecorder 會透過 [TelemetryDeck](https://telemetrydeck.com/privacy/) 傳送匿名使用統計：應用程式與 macOS 版本、語言、Mac 機型，以及每次錄製的類型（全螢幕、視窗、區域、音訊等）、格式、編碼器、影格速率、是否開啟麥克風及其增益檔位、是否開啟隱藏系統通知、長度、是否儲存成功，錄製失敗時還有錯誤代碼。每次錄製會帶一個隨機 ID，用來關聯這些資料，它與你本人和檔案都無關。開啟錄製選擇器、選取目標或未開始錄製就關閉也會帶一個隨機選擇 ID；若應用程式在錄製或儲存途中結束或當機，下次啟動會補報該次未完成的嘗試（僅包含該隨機 ID、類型、來源與最後階段）。此外還會傳送首次引導走到了哪一步、是否中途關閉、是否請求並取得了螢幕錄製和麥克風權限、浮動預覽視窗的操作類型（如拖曳、複製、裁剪、分享與檔案種類）、內建 GIF 或 10 MB 壓縮匯出的結果（耗時、大小比例區間，或失敗原因與錯誤代碼）、外接麥克風中斷是否成功回退、視窗尺寸預設使用情況，以及錄後捷徑或指令碼的觸發方式與執行結果。每次錄製還會記錄是從哪裡開始的（工具列、選單列、快速鍵、指令碼、URL 連結或命令列工具），以及是不是第一次錄製。絕不傳送錄影內容、檔案名稱、檔案夾、視窗或應用程式標題，也不傳送錯誤訊息原文。沒有帳號或使用者 ID：應用程式會產生一個隨機識別碼，傳送前經過雜湊處理，TelemetryDeck 也不保存 IP 位址。如需關閉，請打開 偏好設定 › 一般設定 › 隱私，關閉「分享匿名使用資料」。

使用統計預設為開啟。詳細說明：[隱私權頁面](https://www.tinyrecorder.app/zh-Hant/privacy)。

## 命令列工具

TinyRecorder 內建 `tinyrecorder` 指令。用 Homebrew 安裝時會自動設定好；一鍵安裝指令碼在不需要密碼時也會自動連結。否則請選擇 **TinyRecorder › 安裝命令列工具…**（1.8.22 及以上版本，偏好設定 › 一般設定中也有），或執行一次下面的指令：

```bash
sudo mkdir -p /usr/local/bin && sudo ln -sfn /Applications/TinyRecorder.app/Contents/Resources/tinyrecorder /usr/local/bin/tinyrecorder
```

之後就可以這樣使用：

```bash
tinyrecorder record screen 1 --duration 10
tinyrecorder list windows --app TextEdit          # 視窗 ID、標題和尺寸
tinyrecorder record window --id 1234 --output ~/Desktop/demo.mp4
tinyrecorder status
tinyrecorder stop
tinyrecorder record area 0,0,1280,720 --duration 5 --quiet
tinyrecorder frames ~/Desktop/demo.mp4 --sheet    # 一張圖看清楚錄了什麼
tinyrecorder screenshot window --id 1234 --output shot.png
tinyrecorder doctor                               # 檢查權限和儲存檔案夾
```

`record` 會等錄製真正開始後才回傳，`stop` 會等檔案儲存完成後印出檔案路徑，加上 `--json` 時指令輸出 JSON（JSON 物件，`list` 輸出 JSON 陣列）。

- `list displays`、`list windows` 和 `list apps` 列出可以錄製的對象，並附上螢幕編號和視窗 ID。
- `record area X,Y,WIDTH,HEIGHT` 錄製指定區域，以點為單位、從螢幕左上角起算（其他螢幕用 `--display N`），不必用滑鼠拖曳。
- `screenshot` 將螢幕、視窗或區域儲存為 PNG（`--output` 以 `.jpg`/`.jpeg` 結尾時儲存為 JPEG），並印出檔案路徑。它使用 TinyRecorder 的螢幕錄製權限，終端機不需要另外授權（需要 macOS 14 及以上版本）。
- `--output PATH` 將錄製儲存為指定的檔案名稱。`config --format mp4|mov --codec h264|h265` 設定檔案格式和編碼。
- `--quiet` 立即開始錄製，結束後也不顯示預覽，不會擋住錄製內容或下一張截圖（`--no-countdown` 和 `--no-preview` 各只做其中一項）。
- `frames FILE` 從錄製中儲存靜態畫面（`--every 2`、`--count 8`，或用 `--sheet` 產生一張附時間的縮圖總覽），代理不必播放影片就能檢查錄到了什麼。
- `doctor` 檢查所需的一切是否就緒：螢幕錄製權限、控制 TinyRecorder 的權限、PATH 中的指令，以及儲存檔案夾。`config --show` 印出目前設定。
- `skill` 直接輸出給 AI 程式設計代理使用的指南（加 `--json` 回傳 JSON）。`completion zsh` 與 `completion bash` 輸出 Shell 自動補全指令碼。

執行 `tinyrecorder help` 查看所有指令和選項。`list`、`screenshot`、`record area X,Y,WIDTH,HEIGHT`、`--id`、`--output`、`--format` 和 `--codec` 需要 1.8.25 及以上版本；`doctor`、`frames`、`config --show`、`--quiet`、`--no-countdown` 和 `--no-preview` 需要 1.8.26 及以上版本；`skill` 與 `completion` 需要 1.8.57 及以上版本。

### 搭配 AI 代理使用

Claude Code、Codex、Cursor 等程式設計代理能執行終端機指令，所以可以用 `tinyrecorder` 錄製螢幕，例如錄下它重現的 bug，或它剛完成的功能的示範。可直接執行 `tinyrecorder skill` 取得最新指南，或把下面這段加到專案的 `CLAUDE.md` 或 `AGENTS.md` 裡：

```markdown
## 錄製螢幕
本機已安裝 TinyRecorder，可以用 `tinyrecorder` 指令錄製螢幕：
- 如果指令出錯，執行 `tinyrecorder doctor`，並把結果告訴我。
- `tinyrecorder record screen 1 --duration 15 --quiet --json`：錄製主螢幕 15 秒，輸出 {"file": "<路徑>"}。
- `tinyrecorder frames <路徑> --sheet --json`：把錄製中的畫面儲存成一張圖；查看這張圖來檢查錄到了什麼。
- `tinyrecorder list windows --json`：列出視窗及其 ID；`tinyrecorder record window --id <ID>` 開始錄製其中一個視窗，`tinyrecorder stop --json` 停止並輸出檔案路徑。
- `tinyrecorder screenshot window --id <ID> --json`（或 `screenshot screen 1`）：儲存 PNG，輸出 {"file": "<路徑>"}。
- `--output <路徑>`：用在 `record` 上，指定錄製儲存的位置。
- `tinyrecorder status --json`：查看是否正在錄製。
出錯時錯誤訊息寫到 stderr，結束代碼不為 0。執行 `tinyrecorder help` 查看所有選項。
```

macOS 仍會請你授權一次螢幕錄製，以及允許終端機控制 TinyRecorder；錄製時選單列會顯示正在錄製，所以不會在你不知情的情況下錄製螢幕。

## URL Scheme

針對 Raycast、Alfred、捷徑與 Stream Deck，TinyRecorder 支援透過 `tinyrecorder://` 連結快速控制（1.8.57 及以上版本）。使用前請先在 **偏好設定 → 一般設定** 中開啟 **允許 URL Scheme 自動化**（預設關閉，防止網頁連結意外觸發錄製）。

- `tinyrecorder://toggle` — 開始錄製上次選取（或目前游標所在）的螢幕，或停止進行中的錄製
- `tinyrecorder://toggle-copy` — 開始／停止錄製，並在儲存完成後將檔案複製到剪貼簿
- `tinyrecorder://record/screen`、`record/area`、`record/window`、`record/app`、`record/audio` — 開始錄製或打開對應選擇器（`?display=N` 適用於 `screen`/`toggle`，`?copy=1` 與 `?quiet=1` 適用於 `screen`/`area`/`audio`/`toggle`）
- `tinyrecorder://stop`、`pause`、`resume`、`mute`、`discard`、`open-folder` — 控制目前錄製或打開儲存檔案夾

## 錄製後自動動作

在 **偏好設定 → 錄製設定 → 錄製完成後** 中（1.8.57 及以上版本），可依需求設定每次儲存完成後在背景執行一個 **macOS 捷徑** 或可執行 **自訂指令碼**（`--quiet`／`?quiet=1` 靜默錄製時會自動略過）。TinyRecorder 會將儲存的檔案路徑作為捷徑輸入，或透過 `$1` 與 `TINYRECORDER_FILE`（及 `TINYRECORDER_TYPE`）傳入指令碼。

## 自動化（AppleScript）

TinyRecorder 支援 AppleScript，可以在終端機、捷徑（「**執行 AppleScript**」動作）、Raycast、Alfred、Keyboard Maestro 或你自己的腳本中開始和停止錄製。

在終端機中：

```bash
osascript -e 'tell application "TinyRecorder" to record screen numbered 1'
osascript -e 'tell application "TinyRecorder" to stop recording'
```

第一次執行時，macOS 會詢問執行腳本的應用程式（例如「終端機」）能否控制 TinyRecorder，按一下「**好**」。之後可以在「**系統設定**」→「**隱私權與安全性**」→「**自動化**」中修改。

| 指令 | 作用 |
|---|---|
| `record screen numbered 1` | 錄製第 1 個螢幕（從 1 開始編號）。不帶 `numbered` 時開啟螢幕選擇 |
| `record application named "Safari"` | 依名稱錄製某個應用程式。不帶 `named` 時開啟應用程式選擇 |
| `record window titled "標題" in application "Safari"` | 依完整標題錄製一個視窗，`in application` 可省略。不帶 `titled` 時開啟視窗選擇 |
| `record window identified by 1234` | 錄製該 ID 的視窗（ID 可用 `list targets` 查看） |
| `record screen area` | 開啟區域選擇，用滑鼠拖出要錄製的區域 |
| `record screen area rectangle "0,0,1280,720"` | 錄製指定區域：x、y、寬、高，以點為單位，從螢幕左上角起算。加上 `display number 2` 可錄製其他螢幕 |
| `record system audio` | 只錄製系統聲音。加上 `microphone true` 時本次同時錄製麥克風 |
| `pause recording` / `resume recording` | 暫停 / 繼續錄製 |
| `stop recording` | 停止並儲存 |
| `stop recording with waiting until saved` | 停止錄製，等檔案儲存完成（包括混音或轉換）後回傳檔案路徑；儲存失敗時回傳錯誤。 |
| `recording status` | 回傳目前狀態（idle、countdown、starting、recording 或 paused），錄製中還會回傳錄製類型和已錄秒數。 |
| `discard recording` | 停止錄製並永久捨棄未儲存的檔案 |
| `list targets showing "windows"` | 列出可以錄製的視窗及其 ID，每行一個。也可以用 `"displays"` 和 `"apps"`；加上 `in application "Safari"` 縮小範圍，或加上 `json true` 輸出 JSON |
| `diagnose` | 檢查螢幕錄製和麥克風權限以及儲存檔案夾，並列出各項設定：每項一行（類別、狀態、名稱、值），或加上 `json true` 輸出 JSON |
| `extract frames from file "/path/demo.mp4"` | 從錄製中儲存靜態畫面並回傳檔案路徑。可以加上 `interval 2`、`frame count 8`、`contact sheet true`、`maximum width 640` 或 `saving to "/folder"` |
| `take screenshot` | 儲存第 1 個螢幕的 PNG 截圖並回傳檔案路徑（需要 macOS 14 及以上版本）。可以加上 `display number 2`、`window identified by 1234`、`window titled "標題"` 或 `rectangle "x,y,w,h"`，以及 `saving to "~/shot.png"` |
| `configure …` | 修改錄製設定（見下表） |

`configure` 可以帶下列任意參數。修改會被儲存，和在偏好設定中修改相同；錄製過程中無法使用。

| 參數 | 取值 |
|---|---|
| `fps` | 10、15、24、30、60、90、120、144 或 240 |
| `quality` | 1 = 低，2 = 中，3 = 高 |
| `hires` | `true` 為 Retina 解析度 |
| `cursor` | 是否錄製滑鼠指標 |
| `sound` | 是否錄製系統 / 應用程式聲音 |
| `microphone` | 是否錄製麥克風 |
| `mic device` | 輸入裝置名稱，或 `"default"` |
| `hdr` | HDR 錄製（macOS 15 以上） |
| `save folder` | 儲存錄製的檔案夾，必須已存在，可以使用 `~` |
| `file format` | `"mp4"` 或 `"mov"` |
| `video codec` | `"h264"` 或 `"h265"` |
| `countdown` | 開始錄製前倒數，單位為秒（0 到 99） |
| `show preview` | 儲存後是否顯示預覽縮圖 |

範例：錄製第 1 個螢幕 1 分鐘。

```applescript
tell application "TinyRecorder"
    configure fps 30 quality 2 cursor true save folder "~/Movies"
    record screen numbered 1
end tell
delay 60
tell application "TinyRecorder" to stop recording
```

注意：
- 錄製指令會立即返回。如果設定了「**開始錄製前倒數**」（偏好設定 → 錄製設定），錄製會在倒數結束後才開始，`delay` 要加上這段時間。
- 倒數期間傳送 `stop recording` 或 `discard recording` 會取消這次錄製；再傳送錄製指令會被視為「已在錄製」而拒絕。
- 除了會開啟選擇視窗的指令，所有錄製指令都可以帶 `showing preview false`（結束後不顯示預覽、修剪器和通知）以及 `countdown 0`（立即開始），只對這一次錄製有效。
- 除了會開啟選擇視窗的指令，所有錄製指令都可以帶 `saving to "/path/name"`：錄製會儲存到這裡，並加上目前格式的副檔名。檔案夾必須已存在，既有檔案不會被覆蓋。
- 標題符合多個視窗時，命令會回傳錯誤，請改用視窗 ID。應用程式的視窗分布在多個螢幕上時，TinyRecorder 會開啟選擇視窗讓你手動選擇，此時命令也會回傳錯誤。
- 出錯時（已經在錄製、沒有在錄製、沒有螢幕錄製權限）會將錯誤傳回給腳本，`osascript` 會以錯誤狀態結束。螢幕編號無效、找不到應用程式或視窗時也一樣，不會跳出對話框。
- 錄製 iPhone / iPad 時不支援 `pause`、`resume` 和 `discard`，`stop recording` 可以使用。

## 從原始碼建置

需求：Xcode 15 以上版本（含 macOS SDK）。

```bash
git clone https://github.com/33to9/TinyRecorder.git
cd TinyRecorder
open TinyRecorder.xcodeproj
# 選擇 TinyRecorder scheme 後建置（⌘B / ⌘R）
```

CI 透過 GitHub Actions（`.github/workflows/build.yml`）建置：推送 `v*` 標籤即可發佈 Release。

## 支持 TinyRecorder

TinyRecorder 100% 免費開源，無帳號、無浮水印、無廣告。如果它對你有幫助，歡迎透過 [Buy Me a Coffee](https://buymeacoffee.com/tinyrecorder) 請作者喝杯咖啡，協助分攤每年 $99 的 Apple 公證費與新版 macOS 相容維護成本。

錯誤回報與功能建議請優先前往 [GitHub Issues](https://github.com/33to9/TinyRecorder/issues)；若沒有 GitHub 帳號，或涉及隱私、安全與合作聯繫，請寄信至 [hi@tinyrecorder.app](mailto:hi@tinyrecorder.app)。

## 授權與致謝

本專案採用 **AGPL-3.0** 授權（詳見 [LICENSE](../LICENSE)）。

TinyRecorder 是由社群持續維護的 [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder)（原作者 [lihaoyun6](https://github.com/lihaoyun6)，自 2025 年年中起停止更新）延續版本，包含 macOS 27 選單列控制項失效（原專案 [#295](https://github.com/lihaoyun6/QuickRecorder/issues/295)／[#296](https://github.com/lihaoyun6/QuickRecorder/issues/296)）的修正與後續功能及系統相容更新。

- 原始專案：[QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) — Copyright © 2024 [lihaoyun6](https://github.com/lihaoyun6)
- 螢幕錄製引擎部分源自 @Mnpn 開發的 [Azayaka](https://github.com/Mnpn/Azayaka)
- 維護者：[33to9](https://github.com/33to9) — Copyright © 2026–2027
