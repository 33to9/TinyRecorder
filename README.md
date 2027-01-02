<p align="center">
<img src="img/tinyrecorder-header.png" alt="TinyRecorder" width="800">
</p>
<h3 align="center">Free, lightweight, open-source screen &amp; system-audio recorder for macOS (12.3–27)</h3>
<p align="center">
<a href="https://github.com/33to9/TinyRecorder/releases/latest"><img src="https://img.shields.io/github/v/release/33to9/TinyRecorder?style=flat" alt="Latest release"></a> <a href="https://github.com/33to9/TinyRecorder/releases"><img src="https://img.shields.io/github/downloads/33to9/TinyRecorder/total?style=flat" alt="Total downloads"></a> <a href="https://github.com/33to9/TinyRecorder/releases/latest"><img src="https://img.shields.io/github/downloads/33to9/TinyRecorder/latest/total?style=flat" alt="Downloads of the latest release"></a> <a href="https://github.com/33to9/TinyRecorder/blob/main/LICENSE"><img src="https://img.shields.io/github/license/33to9/TinyRecorder?style=flat" alt="License"></a> <a href="https://buymeacoffee.com/tinyrecorder"><img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Support-FFDD00?style=flat&logo=buy-me-a-coffee&logoColor=black" alt="Buy Me a Coffee"></a>
</p>
<p align="center">
<a href="https://www.tinyrecorder.app/"><b>Website: www.tinyrecorder.app</b></a> · <a href="https://x.com/TinyRecorderapp"><b>X: @TinyRecorderapp</b></a> · <a href="https://www.tinyrecorder.app/#video"><b>▶ Quick start video</b></a>
</p>
<p align="center">
<b>English</b> · <a href="docs/README.zh-Hans.md">简体中文</a> · <a href="docs/README.zh-Hant.md">繁體中文</a> · <a href="docs/README.it.md">Italiano</a> · <a href="docs/README.ja.md">日本語</a> · <a href="docs/README.de.md">Deutsch</a> · <a href="docs/README.es.md">Español</a>
</p>

> **TinyRecorder** is a free, open-source (~3.3 MB download) native macOS screen recorder built on ScreenCaptureKit for daily demos, meetings, lectures, and interviews — with internal system audio (no BlackHole), audio-only recording, live mic level meters & 200% gain with disconnect fallback, drag-to-share floating preview, built-in GIF export, one-click `<10 MB` compression, privacy app hiding, crash-safe 10-second segments, separate audio tracks for video editors, plus CLI, opt-in `tinyrecorder://` URL links, post-recording Shortcuts/scripts, and AppleScript for launchers and AI agents. No bot joins your call, no account, no watermark, no ads.


https://github.com/user-attachments/assets/bf8c2512-a823-40e2-bb89-748e7202bd74

## Highlights

- **Native system audio & fail-safe mic**: Record Mac audio and your microphone out of the box on macOS 13+ with no BlackHole, or capture audio-only as AAC, MP3, Opus, ALAC, or FLAC. Check live mic levels before starting and in the menu bar so you never narrate in silence, boost quiet voices up to 200% with soft-knee limiting, and stay recording if an external mic unplugs via automatic fallback to the default mic. System audio and mic mix into one track by default for everyday playback; turn off **Preferences → Output → Record Microphone to Main Track** for separate tracks in Final Cut Pro, Premiere, DaVinci Resolve, or CapCut.
- **Meeting, lecture & interview recording**: Record the meeting app, its window, or audio only (AAC, MP3, Opus, ALAC, or FLAC) with separate mic and system-audio tracks, privacy shield for notifications and chosen apps, 10-second crash-safe segments for long calls, and post-recording Shortcuts/scripts to upload or transcribe automatically. No bot joins your call and nothing is uploaded — the recording stays a file on your Mac.
- **Drag to share, built-in GIF & compact MP4**: Drag finished recordings straight from the non-activating floating preview into Slack, GitHub, WeChat, Finder, or your video editor — export animated GIFs with no extra app, or compress under 10 MB in one click while keeping the original file untouched.
- **Privacy shield**: Automatically exclude sensitive apps (even apps launched mid-recording), system notification banners (and macOS 14+ desktop widgets), desktop files, Control Center icons, and TinyRecorder itself.
- **Crash-safe & editing-ready**: Writes fragmented MP4/MOV in 10-second segments with low-disk-space protection so crashes or power loss never ruin a take, with H.265, H.264, HDR (macOS 15+), and alpha-channel output.
- **Launchers, post-record hooks & AI agents**: Trigger one-tap recordings from Raycast, Alfred, Shortcuts, or Stream Deck via opt-in `tinyrecorder://` links (`tinyrecorder://toggle-copy`), run a macOS Shortcut or custom script automatically after each recording saves (upload, transcribe, archive), or use the bundled `tinyrecorder` CLI (`tinyrecorder skill`, `completion zsh|bash`, `frames --sheet`) and AppleScript with Claude Code or Codex.
- **Light, native & built for daily demos and meetings (macOS 12.3–27)**: ~3.3 MB universal download for Apple silicon and Intel — remembers your last external display and per-display screen area, snaps app windows to clean 1080p / 720p presets in one click, records USB-connected iPhones/iPads, and is actively maintained for macOS 27 ("Golden Gate").

## What it records

- Full screen (remembers last display), a selected area (remembered per display), one or more windows (with 1280×720 / 1440×900 / 1600×900 / 1920×1080 / 800×600 window resize presets), or a single app
- System audio only, with or without the microphone
- **A connected iPhone or iPad** — see below
- Camera overlay and Presenter Overlay (macOS 14+) while recording
- Control recordings from the menu bar, the **Recording** menu (`⌘.` to stop), the Dock right-click menu, or the floating Recording Controller

### Recording an iPhone / iPad

TinyRecorder can record the screen of an iPhone or iPad connected to your Mac. It runs on the Mac; it is not an iOS app.

1. Connect the device with a USB cable, unlock it and tap **Trust** if asked.
2. In TinyRecorder's recording toolbar, click **Mobile Device**. Connected devices are listed.
3. Turn on **Mute** if needed and pick a **Preset** (quality), then click the device name to start recording.

The device appears to macOS as an external camera, so this needs the **Camera** permission (not Screen Recording). If no device is listed, reconnect the cable and make sure the device is unlocked.

## System Requirements

- macOS 12.3 and later

## Install

### Option 1: one-line install (recommended, no Gatekeeper warning)

Open Terminal, paste this and press Return:

```bash
curl -fsSL https://dl.tinyrecorder.app/install.sh | bash
```

The script downloads the latest release directly (no GitHub account required, falling back to GitHub automatically), verifies its SHA-256 and code signature, installs it to Applications and opens it. Files downloaded with curl carry no quarantine flag, so macOS doesn't block the first launch. The script is short — feel free to [read it](install.sh) first.

### Option 2: Homebrew

```bash
brew install --cask 33to9/tap/tinyrecorder
```

If you added the tap separately with `brew tap 33to9/tap`, Homebrew 7 and later only read its casks after `brew trust 33to9/tap`. The command above trusts it for you.

### Option 3: DMG

Download the latest `TinyRecorder_vX.Y.Z.dmg` directly from [tinyrecorder.app](https://www.tinyrecorder.app/download) (no GitHub account required) or from [GitHub Releases](https://github.com/33to9/TinyRecorder/releases/latest), open it and drag TinyRecorder into your Applications folder.

The app is not notarized by Apple, so macOS blocks the first launch once:
- **macOS 15 and later**: double-click (a warning appears), then open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**
- **macOS 12–14**: right-click the app → **Open**

### Updating

Use **Check for Updates…** inside the app: no download, no Gatekeeper warning, and permissions are kept.

## Required permissions

| Permission | Needed for |
|---|---|
| Screen Recording | Recording screen / window / app / system audio |
| Microphone | Recording your voice |
| Camera | Camera overlay / Presenter Overlay / recording an iPhone or iPad |
| Accessibility (optional) | Only needed if you use the window resize presets (e.g. 720p / 1080p) in Window Selector |

### First-launch setup

On first launch a short step-by-step guide opens:

1. **Screen Recording**: click **Grant Permission**, then turn on **TinyRecorder** in **System Settings → Privacy & Security → Screen & System Audio Recording**. Once the guide shows a green checkmark, TinyRecorder restarts automatically after 3 seconds (or restart right away).
2. **Microphone** (optional): allow it now if you narrate, so your first recording isn't interrupted by a system prompt.
3. **Default format**: H.265 / H.264 and MP4 / MOV — changeable later in Preferences.
4. **Get started**: shows where recording starts (menu bar icon / Dock) and opens the recording toolbar.

### The permission guide keeps appearing after an update

Since v1.7.15 the app is signed with a fixed certificate, so in-app updates keep the permission. You will normally only see this when updating from an older version.

If TinyRecorder's toggle is already on, won't stay on, or every button still opens the permission guide, the permission record in macOS belongs to an older build (macOS ties the permission to the app's code signature, and that signature changed). Fix it in any one of these ways:

- In the permission guide, click **Reset Permission & Relaunch**, then grant the permission again; or
- **Preferences → General → Permissions → Screen Recording Permission → Repair…**; or
- Quit TinyRecorder, run `tccutil reset ScreenCapture com.33to9.TinyRecorder` in Terminal, reopen TinyRecorder and grant the permission again.

## Privacy

Your recordings never leave your Mac. To help improve the app, TinyRecorder sends anonymous usage statistics through [TelemetryDeck](https://telemetrydeck.com/privacy/): the app and macOS version, language and Mac model, and for each recording its type (screen, window, area, audio and so on), format, encoder, frame rate, whether the microphone was on, its gain level, whether Hide System Notifications was on, its length, whether it was saved and, if it failed, an error code. Each recording gets its own random ID so these can be linked; it isn't tied to you or the file. Opening a recording picker, selecting a target or closing it without starting is also recorded with its own random selection ID, and if the app quits or crashes while recording or saving, the next launch reports that the attempt did not finish (using only that random ID, type, source and last phase). It also reports which steps of the first-launch setup you reached or skipped, whether screen recording and microphone access were requested and granted, which floating-preview action you used (such as drag, copy, trim or share, plus file kind), whether built-in GIF or compact MP4 exports succeeded (including duration, size-ratio range, or a failure reason and error code), whether an external mic disconnected and fell back to the default mic, which window resize preset was used, and whether a post-recording Shortcut or script ran and succeeded. For each recording it also notes where you started it (toolbar, menu bar, shortcut, script, URL link or command-line tool) and whether it was your first. It never sends your recordings, file names, folders, window or app titles, or error messages. There is no account or user ID: the app creates a random identifier that is hashed before it is sent, and TelemetryDeck doesn't store IP addresses. To turn this off, open Preferences › General › Privacy and switch off “Share Anonymous Usage Data”.

Usage statistics are on by default. Full details: [privacy page](https://www.tinyrecorder.app/privacy).

## Command-line tool

TinyRecorder includes a `tinyrecorder` command. Homebrew sets it up when it installs the app, and the one-line installer links it when that needs no password. Otherwise, choose **TinyRecorder › Install Command-Line Tool…** (also in Preferences › General, version 1.8.22 and later), or run this once:

```bash
sudo mkdir -p /usr/local/bin && sudo ln -sfn /Applications/TinyRecorder.app/Contents/Resources/tinyrecorder /usr/local/bin/tinyrecorder
```

Then, for example:

```bash
tinyrecorder record screen 1 --duration 10
tinyrecorder list windows --app TextEdit          # window IDs, titles and sizes
tinyrecorder record window --id 1234 --output ~/Desktop/demo.mp4
tinyrecorder status
tinyrecorder stop
tinyrecorder record area 0,0,1280,720 --duration 5 --quiet
tinyrecorder frames ~/Desktop/demo.mp4 --sheet    # one image showing what was recorded
tinyrecorder screenshot window --id 1234 --output shot.png
tinyrecorder doctor                               # checks permissions and the save folder
```

`record` waits until the recording has started, `stop` waits until the file is saved and prints its path, and with `--json` commands print JSON (a JSON object, or a JSON array for `list`).

- `list displays`, `list windows` and `list apps` show what can be recorded, with display numbers and window IDs.
- `record area X,Y,WIDTH,HEIGHT` records an area given in points from the display's top-left corner (`--display N` for another display), with no dragging.
- `screenshot` saves a PNG (or JPEG when `--output` ends in `.jpg`/`.jpeg`) of a display, a window or an area and prints its path. It uses TinyRecorder's Screen Recording permission, so your terminal doesn't need one (macOS 14 and later).
- `--output PATH` saves the recording under that name. `config --format mp4|mov --codec h264|h265` sets the file format and codec.
- `--quiet` starts right away and shows no preview afterwards, so nothing gets in the way of the recording or the next screenshot (`--no-countdown` and `--no-preview` do one each).
- `frames FILE` saves still images from a recording (`--every 2`, `--count 8`, or `--sheet` for one contact sheet with times), so an agent can check what it recorded without playing the video.
- `doctor` checks that everything needed is in place: the Screen Recording permission, permission to control TinyRecorder, the command on the PATH and the save folder. `config --show` prints the current settings.
- `skill` prints a ready-to-paste usage guide for AI coding agents (`--json` wraps it in JSON). `completion zsh` and `completion bash` print shell completion scripts.

Run `tinyrecorder help` for all commands and options. `list`, `screenshot`, `record area X,Y,WIDTH,HEIGHT`, `--id`, `--output`, `--format` and `--codec` need version 1.8.25 or later; `doctor`, `frames`, `config --show`, `--quiet`, `--no-countdown` and `--no-preview` need 1.8.26 or later; `skill` and `completion` need 1.8.57 or later.

### Use with AI agents

Coding agents such as Claude Code, Codex or Cursor run terminal commands, so they can record your screen with `tinyrecorder`: for example a bug they reproduce, or a demo of a feature they just built. Run `tinyrecorder skill` to print the latest guide, or add this to your project's `CLAUDE.md` or `AGENTS.md`:

```markdown
## Screen recording
TinyRecorder is installed. Use the `tinyrecorder` command to record the screen:
- If a command fails, run `tinyrecorder doctor` and tell me what it reports.
- `tinyrecorder record screen 1 --duration 15 --quiet --json` records the main display for 15 seconds and prints {"file": "<PATH>"}.
- `tinyrecorder frames <PATH> --sheet --json` saves one image with frames from the recording; look at it to check what was recorded.
- `tinyrecorder list windows --json` lists the windows with their IDs; `tinyrecorder record window --id <ID>` starts recording one, and `tinyrecorder stop --json` stops it and prints the file.
- `tinyrecorder screenshot window --id <ID> --json` (or `screenshot screen 1`) saves a PNG and prints {"file": "<PATH>"}.
- `--output <PATH>` on `record` chooses where the recording is saved.
- `tinyrecorder status --json` tells whether a recording is running.
Errors go to stderr with a non-zero exit status. Run `tinyrecorder help` for all options.
```

macOS still asks you once for the Screen Recording permission and for permission to control TinyRecorder, and the menu bar shows while a recording runs, so nothing is recorded without you seeing it.

## URL Scheme

For Raycast, Alfred, Shortcuts, and Stream Deck, TinyRecorder also supports `tinyrecorder://` links (version 1.8.57 and later). Turn on **Allow URL Scheme Automation** in **Preferences → General** first (off by default so web links cannot trigger recordings).

- `tinyrecorder://toggle` — start recording the last used (or active) screen, or stop the current recording
- `tinyrecorder://toggle-copy` — toggle recording and copy the finished file to the clipboard
- `tinyrecorder://record/screen`, `record/area`, `record/window`, `record/app`, `record/audio` — start recording or open a picker (`?display=N` for `screen`/`toggle`, `?copy=1` and `?quiet=1` for `screen`/`area`/`audio`/`toggle`)
- `tinyrecorder://stop`, `pause`, `resume`, `mute`, `discard`, `open-folder` — control an active recording or open the save folder

## Post-Recording Actions

In **Preferences → Recorder → After Recording** (version 1.8.57 and later), you can optionally run a **macOS Shortcut** or an executable **Custom Script** in the background every time a recording finishes saving (skipped for `--quiet` / `?quiet=1` recordings). TinyRecorder passes the saved file path as Shortcut input or as `$1` and `TINYRECORDER_FILE` (with `TINYRECORDER_TYPE`) to your script.

## Automation (AppleScript)

TinyRecorder can be controlled with AppleScript, so you can start and stop recordings from Terminal, the Shortcuts app (**Run AppleScript** action), Raycast, Alfred, Keyboard Maestro or your own scripts.

From Terminal:

```bash
osascript -e 'tell application "TinyRecorder" to record screen numbered 1'
osascript -e 'tell application "TinyRecorder" to stop recording'
```

The first time, macOS asks whether the app running the script (for example Terminal) may control TinyRecorder. Click **OK**. You can change this later in **System Settings → Privacy & Security → Automation**.

| Command | What it does |
|---|---|
| `record screen numbered 1` | Records display 1 (numbering starts at 1). Without `numbered`, opens the screen picker |
| `record application named "Safari"` | Records an app by its name. Without `named`, opens the app picker |
| `record window titled "Title" in application "Safari"` | Records one window by its exact title; `in application` is optional. Without `titled`, opens the window picker |
| `record window identified by 1234` | Records the window with this ID (see `list targets`) |
| `record screen area` | Opens the area selector; you drag the area with the mouse |
| `record screen area rectangle "0,0,1280,720"` | Records this area: x, y, width and height in points from the display's top-left corner. Add `display number 2` for another display |
| `record system audio` | Records system audio only. Add `microphone true` to include the microphone in this recording |
| `pause recording` / `resume recording` | Pauses / resumes the recording |
| `stop recording` | Stops and saves the recording |
| `stop recording with waiting until saved` | Stops, waits until the file is saved (and its audio mixed or converted), then returns its path. Returns an error if saving failed. |
| `recording status` | Returns the state (idle, countdown, starting, recording or paused) and, while recording, its kind and the seconds recorded. |
| `discard recording` | Stops the recording and permanently discards the unfinished file |
| `list targets showing "windows"` | Lists the windows that can be recorded, with their IDs, one per line. Also `"displays"` and `"apps"`; add `in application "Safari"` to narrow it, or `json true` for JSON |
| `diagnose` | Checks the Screen Recording and microphone permissions and the save folder, and lists the settings: one line per item (kind, status, name, value), or JSON with `json true` |
| `extract frames from file "/path/demo.mp4"` | Saves still images from a recording and returns their paths. Add `interval 2`, `frame count 8`, `contact sheet true`, `maximum width 640` or `saving to "/folder"` |
| `take screenshot` | Saves a PNG of display 1 and returns its path (macOS 14 and later). Add `display number 2`, `window identified by 1234`, `window titled "Title"` or `rectangle "x,y,w,h"`, and `saving to "~/shot.png"` |
| `configure …` | Changes recording settings (see below) |

`configure` takes any of these parameters. The changes are saved, just like changing them in Preferences, and it can't be used while recording.

| Parameter | Value |
|---|---|
| `fps` | 10, 15, 24, 30, 60, 90, 120, 144 or 240 |
| `quality` | 1 = low, 2 = medium, 3 = high |
| `hires` | `true` records at Retina resolution |
| `cursor` | Record the mouse pointer |
| `sound` | Record system / app sound |
| `microphone` | Record the microphone |
| `mic device` | Name of the input device, or `"default"` |
| `hdr` | Record in HDR (macOS 15 and later) |
| `save folder` | Folder to save recordings to; it must exist, `~` is allowed |
| `file format` | `"mp4"` or `"mov"` |
| `video codec` | `"h264"` or `"h265"` |
| `countdown` | Delay Before Recording, in seconds (0 to 99) |
| `show preview` | Show the preview thumbnail after saving |

Example: record display 1 for one minute.

```applescript
tell application "TinyRecorder"
    configure fps 30 quality 2 cursor true save folder "~/Movies"
    record screen numbered 1
end tell
delay 60
tell application "TinyRecorder" to stop recording
```

Good to know:
- The record commands return right away. If **Delay Before Recording** is set (Preferences → Recorder), recording starts after the countdown, so add that time to `delay`.
- During the countdown, `stop recording` or `discard recording` cancels the recording before it starts, and another record command is refused as already recording.
- Every non-picker record command takes `showing preview false` to show no preview, trimmer or notification afterwards, and `countdown 0` to start right away, for this recording only.
- Every record command (except the pickers) takes `saving to "/path/name"`: the recording is saved there, with the extension of the current format added. The folder must exist, and an existing file is never replaced.
- If a title matches several windows, the command returns an error; use the window's ID instead. If an app has windows on more than one screen, TinyRecorder opens the picker so you can choose, and the command returns an error.
- Errors (already recording, not recording, no Screen Recording permission) are returned to the script, so `osascript` exits with an error. So are an invalid screen number and an app or window that can't be found; no dialog is shown.
- `pause`, `resume` and `discard` don't work for iPhone / iPad recordings; `stop recording` does.

## Building from source

Requirements: Xcode 15+ with macOS SDK.

```bash
git clone https://github.com/33to9/TinyRecorder.git
cd TinyRecorder
open TinyRecorder.xcodeproj
# Select the TinyRecorder scheme, then build (⌘B / ⌘R)
```

CI builds via GitHub Actions (`.github/workflows/build.yml`) — push a `v*` tag to publish a Release.

## Support TinyRecorder

TinyRecorder is 100% free and open source — no accounts, no watermarks, no ads. If it saves you time, you can [buy me a coffee](https://buymeacoffee.com/tinyrecorder) to help cover the $99/year Apple notarization fee and ongoing macOS compatibility maintenance.

For bug reports and feature requests, please open an issue on [GitHub Issues](https://github.com/33to9/TinyRecorder/issues). For privacy, security, press, or non-GitHub inquiries, email [hi@tinyrecorder.app](mailto:hi@tinyrecorder.app).

## License & attribution

This project is licensed under **AGPL-3.0** (see [LICENSE](LICENSE)).

TinyRecorder is a community-maintained continuation of [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) by [lihaoyun6](https://github.com/lihaoyun6) (whose development stopped in mid-2025), including fixes for macOS 27 menu bar controls (upstream [#295](https://github.com/lihaoyun6/QuickRecorder/issues/295) / [#296](https://github.com/lihaoyun6/QuickRecorder/issues/296)) and ongoing feature & compatibility updates.

- Original project: [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) — Copyright © 2024 [lihaoyun6](https://github.com/lihaoyun6)
- Screen recording engine partially derived from [Azayaka](https://github.com/Mnpn/Azayaka) by @Mnpn
- Maintained by [33to9](https://github.com/33to9) — Copyright © 2026–2027
