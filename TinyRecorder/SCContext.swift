//
//  SCContext.swift
//  TinyRecorder
//
//  Created by apple on 2024/4/16.
//

import AVFAudio
import AVFoundation
import CoreMediaIO
import Darwin
import Foundation
import QuartzCore
import ScreenCaptureKit
import UserNotifications
import SwiftLAME
import SwiftUI
import AECAudioStream

class SCContext {
    static var trimingList = [URL]()
    static var firstFrame: CMSampleBuffer?
    /// Most recent complete screen frame buffer (streamQueue-only) so "Save Current Frame"
    /// captures immediately even when the screen is completely static.
    static var latestScreenPixelBuffer: CVPixelBuffer?
    static var autoStop = 0
    static var recordCam = ""
    static var recordDevice = ""
    /// Temporarily remembers the active webcam overlay name while macOS Presenter Overlay owns the camera.
    static var suspendedCameraNameForPresenter: String?
    private static let stateLock = NSLock()
    private static let filePathLock = NSLock()
    private static var recentlyIssuedBases: [String: CFTimeInterval] = [:]
    static var cameraDisconnectObserver: NSObjectProtocol?
    private static var _captureSession: AVCaptureSession?
    static var captureSession: AVCaptureSession! {
        get { stateLock.lock(); defer { stateLock.unlock() }; return _captureSession }
        set { stateLock.lock(); _captureSession = newValue; stateLock.unlock() }
    }
    private static var _previewSession: AVCaptureSession?
    static var previewSession: AVCaptureSession! {
        get { stateLock.lock(); defer { stateLock.unlock() }; return _previewSession }
        set { stateLock.lock(); _previewSession = newValue; stateLock.unlock() }
    }
    static var frameCache: CMSampleBuffer?
    static var filter: SCContentFilter?
    static var isMagnifierEnabled = false
    static var saveFrame = false
    static var isPaused = false
    static var isResume = false
    static var isMicMuted = false
    /// 当前录制所用 SCStream 的标识（只在 streamQueue 上读写）。用来忽略已被放弃的旧 stream 的回调，
    /// 例如启动过程中就按了停止、之后才启动完成的那个 stream。
    static var activeStream: ObjectIdentifier?
    static var isSkipFrame = false
    static var lastPTS: CMTime?
    static var sessionStartTime: CMTime?
    static var lastVideoPTS: CMTime?
    static var lastAudioPTS: CMTime?
    static var lastMicPTS: CMTime?
    static var timeOffset = CMTime.zero
    /// Presenter Overlay state (read/written exclusively on `streamQueue`).
    static var isPresenterON = false
    static var isCameraReady = false
    static var presenterType = "OFF"
    /// 串行队列：SCStream 回调与麦克风写入都在这里执行，避免与停止流程/彼此之间产生竞争
    static let streamQueue = DispatchQueue(label: "com.33to9.TinyRecorder.stream")
    /// Serializes webcam overlay `AVCaptureSession` start/stop so quick stops never leave the
    /// hardware camera running while an async `startRunning()` is still initializing.
    static let cameraQueue = DispatchQueue(label: "com.33to9.TinyRecorder.camera")
    // 以下录制状态只在 streamQueue 上读写（主线程通过 streamQueue.sync 修改）
    static var isStopping = false
    static var sessionStarted = false
    static var writerFailureReported = false
    // 录制开始时的设置快照：停止时使用，避免录制中途修改设置导致清理不一致
    static var recMic = false {
        didSet {
            let value = recMic
            let update = {
                PopoverState.shared.hasMic = value
                refreshRecordingMainMenu()
            }
            if Thread.isMainThread { update() } else { DispatchQueue.main.async(execute: update) }
        }
    }
    static var recWinSound = false
    static var recRemuxAudio = false
    /// Recordings still mixing their audio tracks after stopping (main thread only). Quitting
    /// waits for them, otherwise the temporary "X.mp4.mp4.mp4" file is left behind.
    static var pendingMixes = 0
    static var onMixesFinished: (() -> Void)?
    static var recAudioFormat = ""
    // 实际启动了哪些麦克风采集组件，停止时据此清理
    static var micTapInstalled = false
    /// 录制开始时麦克风的格式；中途换设备后把新设备的音频转换成这个格式再写入
    private static var _micTapFormat: AVAudioFormat?
    static var micTapFormat: AVAudioFormat? {
        get { stateLock.lock(); defer { stateLock.unlock() }; return _micTapFormat }
        set { stateLock.lock(); _micTapFormat = newValue; stateLock.unlock() }
    }
    static var micConfigObserver: NSObjectProtocol?
    private static var micConfigGeneration = 0
    static var aecStarted = false
    /// Set by discardRecording(): the next stop throws the recording away (#64)
    static var discardRequested = false
    static var screenArea: NSRect?
    /// File path (without extension) a script asked the next recording to be saved to. Set
    /// right before prepRecord(), which moves it to recOutputBase.
    static var nextOutputBase: String?
    /// This recording's script-chosen path; getFilePath() uses it once, then clears it.
    static var recOutputBase: String?
    /// Target base path (without extension) for mixed audio output when recording via a staging `.qma`.
    static var recAudioOutputBase: String?
    /// One-shot mic override from AppleScript `record system audio` so `UserDefaults` is never mutated.
    static var nextMicOverride: Bool?
    /// Set by a script before prepRecord(): this recording shows no preview,
    /// trimmer or "completed" notification. prepRecord() moves it to recQuiet.
    static var nextQuiet = false
    static var recQuiet = false
    /// Set by AppleScript/CLI commands before prepRecord(): suppresses blocking NSAlert dialogs
    /// and captures synchronous start errors in `lastPrepError`.
    static var nextFromScript = false
    static var recFromScript = false
    static var lastPrepError: String?
    /// One-shot override to copy the finished recording to the clipboard (e.g.
    /// `tinyrecorder://toggle-copy` or `?copy=1`). prepRecord() moves `nextCopyToClipboard`
    /// to `recCopyToClipboard`; `stopRecording()` snapshots and clears it so later recordings
    /// are never affected.
    static var nextCopyToClipboard = false
    static var recCopyToClipboard = false
    static let audioEngine = AVAudioEngine()
    static let AECEngine = AECAudioStream(sampleRate: 48000)
    static var backgroundColor: CGColor = CGColor.black
    static var filePath: String!
    static var filePath1: String!
    static var filePath2: String!
    static var audioFile: AVAudioFile?
    static var audioFile2: AVAudioFile?
    static var vW: AVAssetWriter!
    static var vwInput, awInput, micInput: AVAssetWriterInput!
    private static var _startTime: Date?
    static var startTime: Date? {
        get { stateLock.lock(); defer { stateLock.unlock() }; return _startTime }
        set { stateLock.lock(); _startTime = newValue; stateLock.unlock() }
    }
    /// Monotonic uptime anchor matching `startTime` so NTP/clock steps never skew recording
    /// duration or trigger premature `autoStop`.
    private static var _startUptime: CFTimeInterval?
    static var startUptime: CFTimeInterval? {
        get { stateLock.lock(); defer { stateLock.unlock() }; return _startUptime }
        set { stateLock.lock(); _startUptime = newValue; stateLock.unlock() }
    }
    static var timePassed: TimeInterval = 0
    static var stream: SCStream!
    static var screen: SCDisplay?
    static var window: [SCWindow]?
    static var application: [SCRunningApplication]?
    private static var _streamType: StreamType?
    static var streamType: StreamType? {
        get { stateLock.lock(); defer { stateLock.unlock() }; return _streamType }
        set {
            stateLock.lock()
            _streamType = newValue
            stateLock.unlock()
            let value = newValue
            let update = {
                PopoverState.shared.streamType = value
                if value == nil {
                    PopoverState.shared.isControlPanelPinned = false
                }
                refreshRecordingMainMenu()
            }
            if Thread.isMainThread { update() } else { DispatchQueue.main.async(execute: update) }
        }
    }
    private static var _availableContent: SCShareableContent?
    static var availableContent: SCShareableContent? {
        get { stateLock.lock(); defer { stateLock.unlock() }; return _availableContent }
        set { stateLock.lock(); _availableContent = newValue; stateLock.unlock() }
    }
    /// Why the last refreshAvailableContent failed (for the statistics; nil when it succeeded).
    private static var _lastContentError: Error?
    static var lastContentError: Error? {
        get { stateLock.lock(); defer { stateLock.unlock() }; return _lastContentError }
        set { stateLock.lock(); _lastContentError = newValue; stateLock.unlock() }
    }
    static let excludedApps = ["", "com.apple.dock", "com.apple.screencaptureui", "com.apple.controlcenter", "com.apple.notificationcenterui", "com.apple.systemuiserver", "com.apple.WindowManager", "dev.mnpn.Azayaka", "com.gaosun.eul", "com.pointum.hazeover", "net.matthewpalmer.Vanilla", "com.dwarvesv.minimalbar", "com.bjango.istatmenus.status"]
    
    static func updateAvailableContent(completion: @escaping () -> Void) {
        refreshAvailableContent { ok in if ok { completion() } }
    }

    /// Like updateAvailableContent(completion:), but also calls back (with false) when the
    /// content can't be read, for callers that must answer either way (AppleScript).
    static func refreshAvailableContent(_ completion: @escaping (Bool) -> Void) {
        // 无权限时直接引导用户去授权，而不是调用 SCK（会再次触发系统授权框）
        guard CGPreflightScreenCaptureAccess() else {
            lastContentError = nil
            requestPermissions()
            completion(false)
            return
        }
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: false) { content, error in
            DispatchQueue.main.async {
                lastContentError = error
                if let error = error {
                    switch error {
                    case SCStreamError.userDeclined: requestPermissions()
                    default: print("Error: failed to fetch available content: ".local, error.localizedDescription)
                    }
                    completion(false)
                    return
                }
                availableContent = content
                assert(availableContent?.displays.isEmpty != nil, "There needs to be at least one display connected!".local)
                completion(true)
            }
        }
    }

    /// Callbacks waiting for a recording's file, by recording ID
    /// (AppleScript "stop recording with waiting until saved"). Main thread only.
    private static var saveWaiters: [String: [(_ file: URL?, _ error: String?) -> Void]] = [:]
    /// Recently completed outcomes so a waiter arriving just after `savingFinished` resolves immediately.
    private static var recentSaveResults: [String: (file: URL?, error: String?)] = [:]
    private static var recentSaveOrder: [String] = []

    /// Calls `done` once the recording with this ID is saved (with its file) or has failed
    /// (with an error message). Call on the main thread, before stopping the recording.
    static func whenSaved(recordingID: String, _ done: @escaping (_ file: URL?, _ error: String?) -> Void) {
        if let cached = recentSaveResults[recordingID] {
            DispatchQueue.main.async { done(cached.file, cached.error) }
            return
        }
        // Two scripts may stop the same recording; both get the answer.
        saveWaiters[recordingID, default: []].append(done)
    }

    /// Reports the outcome of saving a recording to whoever waits for it. Any thread.
    /// Pass `onlyIfUnreported: true` for fallback errors so a late fallback never overwrites
    /// an already-recorded save outcome for the same recording ID.
    static func savingFinished(recordingID: String?, file: URL?, error: String?, onlyIfUnreported: Bool = false) {
        guard let id = recordingID else { return }
        DispatchQueue.main.async {
            if onlyIfUnreported && recentSaveResults[id] != nil { return }
            let isNew = (recentSaveResults[id] == nil)
            recentSaveResults[id] = (file, error)
            if isNew {
                recentSaveOrder.append(id)
                if recentSaveOrder.count > 16 {
                    let evicted = recentSaveOrder.removeFirst()
                    recentSaveResults.removeValue(forKey: evicted)
                }
            }
            for done in saveWaiters.removeValue(forKey: id) ?? [] { done(file, error) }
        }
    }
    
    static func getSelf() -> SCRunningApplication? {
        guard let content = SCContext.availableContent else { return nil }
        return content.applications.first(where: { Bundle.main.bundleIdentifier == $0.bundleIdentifier })
    }
    
    static func getSelfWindows() -> [SCWindow]? {
        guard let content = SCContext.availableContent else { return nil }
        return content.windows.filter( {
            guard let title = $0.title else { return false }
            return $0.owningApplication?.bundleIdentifier == Bundle.main.bundleIdentifier
            && title != "Mouse Pointer".local
            && title != "Screen Magnifier".local
            && title != "Camera Overlayer".local
            && title != "iDevice Overlayer".local
        })
    }
    
    static func getApps(isOnScreen: Bool = true, hideSelf: Bool = true) -> [SCRunningApplication] {
        var apps = [SCRunningApplication]()
        for app in getWindows(isOnScreen: isOnScreen, hideSelf: hideSelf).compactMap({ $0.owningApplication }) {
            if !apps.contains(app) { apps.append(app) }
        }
        if hideSelf && ud.bool(forKey: "hideSelf") { apps = apps.filter({$0.bundleIdentifier != Bundle.main.bundleIdentifier}) }
        return apps
    }
    
    static func getWindows(isOnScreen: Bool = true, hideSelf: Bool = true) -> [SCWindow] {
        var windows = [SCWindow]()
        guard let content = availableContent else { return windows }
        windows = content.windows.filter {
            guard let app =  $0.owningApplication,
                  let title = $0.title else {//, !title.isEmpty else {
                return false
            }
            return !excludedApps.contains(app.bundleIdentifier)
            && !title.contains("Item-0")
            && title != "Window"
            && $0.frame.width > 40
            && $0.frame.height > 40
        }
        if isOnScreen {
            // A full-screen app lives in its own Space, so its window is not "on screen" while
            // you are on the desktop; keep such windows (normal layer, display-sized) so
            // full-screen apps can still be picked (#258)
            let displaySizes = content.displays.map { $0.frame.size }
            windows = windows.filter { $0.isOnScreen || ($0.windowLayer == 0 && displaySizes.contains($0.frame.size)) }
        }
        if hideSelf && ud.bool(forKey: "hideSelf") { windows = windows.filter({$0.owningApplication?.bundleIdentifier != Bundle.main.bundleIdentifier}) }
        return windows
    }
    
    static func getAppIcon(_ app: SCRunningApplication) -> NSImage? {
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleIdentifier) {
            let icon = NSWorkspace.shared.icon(forFile: appURL.path)
            icon.size = NSSize(width: 69, height: 69)
            return icon
        }
        let icon = NSImage(systemSymbolName: "questionmark.app.dashed", accessibilityDescription: "blank icon")
        icon!.size = NSSize(width: 69, height: 69)
        return icon
    }
    
    static func getScreenWithMouse() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) {
            return screen
        }
        if let screen = NSScreen.screens.first(where: { $0.frame.insetBy(dx: -1, dy: -1).contains(mouseLocation) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens.first
    }
    
    static func getSCDisplayWithMouse() -> SCDisplay? {
        guard let displays = availableContent?.displays, !displays.isEmpty else { return nil }
        if let currentDisplayID = getScreenWithMouse()?.displayID,
           let match = displays.first(where: { $0.displayID == currentDisplayID }) {
            return match
        }
        return displays.first
    }
    
    static var defaultSaveDirectory: String {
        (NSSearchPathForDirectoriesInDomains(.desktopDirectory, .userDomainMask, true) as [String]).first ?? NSHomeDirectory()
    }

    static var resolvedSaveDirectory: String {
        ud.string(forKey: "saveDirectory") ?? defaultSaveDirectory
    }

    static func getFilePath(capture: Bool = false) -> String {
        if !capture, let base = recOutputBase {
            recOutputBase = nil
            return base
        }
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "y-MM-dd HH.mm.ss"
        return resolvedSaveDirectory + (capture ? "/Capturing at ".local : "/Recording at ".local) + dateFormatter.string(from: Date())
    }

    /// Returns a collision-free output base path (without extension) so rapid same-second
    /// recordings or frame captures never overwrite or delete an existing file/package.
    static func uniqueFilePath(capture: Bool = false, extensions: [String]) -> String {
        if !capture, let base = recOutputBase {
            recOutputBase = nil
            return base
        }
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "y-MM-dd HH.mm.ss"
        let base = resolvedSaveDirectory + (capture ? "/Capturing at ".local : "/Recording at ".local) + dateFormatter.string(from: Date())
        let checkExts = extensions.isEmpty ? [""] : extensions

        filePathLock.lock()
        defer { filePathLock.unlock() }
        let now = CACurrentMediaTime()
        recentlyIssuedBases = recentlyIssuedBases.filter { (now - $0.value) < 5.0 }

        func isTaken(_ candidate: String) -> Bool {
            if recentlyIssuedBases[candidate] != nil { return true }
            for ext in checkExts {
                let full = ext.isEmpty ? candidate : "\(candidate).\(ext)"
                if fd.fileExists(atPath: full) { return true }
            }
            return false
        }

        var candidate = base
        var n = 2
        while isTaken(candidate) {
            candidate = "\(base) (\(n))"
            n += 1
        }
        recentlyIssuedBases[candidate] = now
        return candidate
    }
    
    static func updateAudioSettings(format: String = ud.string(forKey: "audioFormat") ?? "", rate: Int = 48000, forVideo: Bool = false) -> [String : Any] {
        var effectiveRate = rate > 0 ? rate : 48000
        var audioSettings: [String : Any] = [AVSampleRateKey : effectiveRate, AVNumberOfChannelsKey : 2] // reset audioSettings
        var bitRate = ud.integer(forKey: "audioQuality") * 1000
        if effectiveRate < 44100 { bitRate = min(64000, bitRate / 2) }
        let isMOVVideo = forVideo && ud.string(forKey: "videoFormat") == VideoFormat.mov.rawValue
        let applyAAC = {
            // CoreAudio AAC encoding caps at 48 kHz; clamp 96/192 kHz interfaces so setup never fails.
            if effectiveRate > 48000 {
                effectiveRate = 48000
                audioSettings[AVSampleRateKey] = effectiveRate
            }
            audioSettings[AVFormatIDKey] = kAudioFormatMPEG4AAC
            audioSettings[AVEncoderBitRateKey] = bitRate
        }
        switch format {
        case AudioFormat.mp3.rawValue: fallthrough
        case AudioFormat.aac.rawValue:
            applyAAC()
        case AudioFormat.alac.rawValue:
            // AVAssetWriter accepts ALAC in MOV containers (and standalone M4A), not MP4 video.
            if forVideo && !isMOVVideo {
                applyAAC()
            } else {
                audioSettings[AVFormatIDKey] = kAudioFormatAppleLossless
                audioSettings[AVEncoderBitDepthHintKey] = 16
            }
        case AudioFormat.flac.rawValue:
            // AVAssetWriter does not support FLAC in MP4 or MOV video containers.
            if forVideo {
                applyAAC()
            } else {
                audioSettings[AVFormatIDKey] = kAudioFormatFLAC
            }
        case AudioFormat.opus.rawValue:
            // AVAssetWriter does not support Opus in MP4 or MOV video containers.
            if forVideo {
                applyAAC()
            } else {
                // Opus only supports 8/12/16/24/48 kHz; snap unsupported rates (e.g. 44.1 kHz) to 48 kHz.
                let supportedOpusRates = [8000, 12000, 16000, 24000, 48000]
                if !supportedOpusRates.contains(effectiveRate) {
                    effectiveRate = 48000
                    audioSettings[AVSampleRateKey] = effectiveRate
                }
                audioSettings[AVFormatIDKey] = kAudioFormatOpus
                audioSettings[AVEncoderBitRateKey] = bitRate
            }
        default:
            assertionFailure("unknown audio format while setting audio settings: ".local + (ud.string(forKey: "audioFormat") ?? "[no defaults]".local))
        }
        return audioSettings
    }
    
    static func getBackgroundColor() -> CGColor {
        guard let color = ud.string(forKey: "background") else { return CGColor.black  }
        if color == BackgroundType.wallpaper.rawValue { return CGColor.black }
        switch color {
            case "clear": backgroundColor = CGColor.clear
            case "black": backgroundColor = CGColor.black
            case "white": backgroundColor = CGColor.white
            case "gray": backgroundColor = NSColor.systemGray.cgColor
            case "yellow": backgroundColor = NSColor.systemYellow.cgColor
            case "orange": backgroundColor = NSColor.systemOrange.cgColor
            case "green": backgroundColor = NSColor.systemGreen.cgColor
            case "blue": backgroundColor = NSColor.systemBlue.cgColor
            case "red": backgroundColor = NSColor.systemRed.cgColor
            default: backgroundColor = ud.cgColor(forKey: "userColor") ?? CGColor.black
        }
        return backgroundColor
    }
    
    private static var isMicPermissionAlertShowing = false

    static func performMicCheck() async {
        guard ud.bool(forKey: "recordMic") == true else { return }
        // Report only a real system prompt or a refusal, not every recording with access already granted
        let prompted = AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined
        let granted = await AVCaptureDevice.requestAccess(for: .audio)
        if prompted || !granted { Analytics.microphonePermission(granted: granted, context: "recording") }
        if granted {
            MicPreviewMonitor.shared.refreshDevice()
            return
        }

        ud.setValue(false, forKey: "recordMic")
        DispatchQueue.main.async {
            guard !isMicPermissionAlertShowing else { return }
            isMicPermissionAlertShowing = true
            defer { isMicPermissionAlertShowing = false }
            let alert = createAlert(title: "Permission Required",
                                                       message: "TinyRecorder needs permission to record your microphone.",
                                                       button1: "Open Settings",
                                                       button2: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
            }
        }
    }
    
    private static func requestPermissions() {
        // 弹出统一的权限引导窗（内部幂等，不会叠多个窗口）。
        // 旧实现：自定义 Alert + NSApp.terminate——强制退出后重启又会自动请求权限，
        // 与 SCShareableContent 的系统授权框一起形成「弹窗-退出-重开-再弹窗」死循环。
        DispatchQueue.main.async {
            AppDelegate.shared.showScreenPermissionGuide()
        }
    }
    
    static func requestCameraPermission() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized, .restricted, .notDetermined:
            break
        case .denied:
            DispatchQueue.main.async {
                let alert = createAlert(title: "Permission Required",
                                                           message: "TinyRecorder needs this permission to record your camera or mobile device.",
                                                           button1: "Open Settings",
                                                           button2: "Cancel")
                if alert.runModal() == .alertFirstButtonReturn {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
                }
            }
        @unknown default:
            break
        }
    }
    
    static func getWallpaper(_ display: SCDisplay) -> NSImage? {
        guard let screen = display.nsScreen else { return nil }
        guard let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
        do {
            var wallpaper: NSImage?
            try wallpaper = NSImage(data: Data(contentsOf: url))
            if let w = wallpaper { return w }
        } catch {
            print("load wallpaper error: \(error)")
        }
        return nil
    }
    
    static func getRecordingSize() -> String {
        guard let path = filePath, !path.isEmpty else { return "Unknown".local }
        do {
            let fileAttr = try fd.attributesOfItem(atPath: path)
            guard let size = fileAttr[FileAttributeKey.size] as? Int64 else { return "Unknown".local }
            let byteFormat = ByteCountFormatter()
            byteFormat.allowedUnits = [.useMB]
            byteFormat.countStyle = .file
            return byteFormat.string(fromByteCount: size)
        } catch {
            print(String(format: "failed to fetch file for size indicator: %@".local, error.localizedDescription))
        }
        return "Unknown".local
    }
    
    static func elapsedRecordingSeconds(startedAtUptime: CFTimeInterval? = nil) -> TimeInterval {
        if startedAtUptime == nil && isPaused {
            return max(0, timePassed)
        }
        guard let anchor = startedAtUptime ?? startUptime else { return 0 }
        return max(0, CACurrentMediaTime() - anchor)
    }

    static func getRecordingLength() -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.minute, .second]
        formatter.zeroFormattingBehavior = .pad
        formatter.unitsStyle = .positional
        if isPaused { return formatter.string(from: max(0, timePassed)) ?? "Unknown".local }
        timePassed = elapsedRecordingSeconds()
        return formatter.string(from: timePassed) ?? "Unknown".local
    }
    
    static func isCameraRunning() -> Bool {
        var preview = false
        var capture = false
        if let session = previewSession { preview = session.isRunning }
        if let session = captureSession { capture = session.isRunning }
        return (preview || capture)
    }

    static func syncCameraRunningState() {
        let running = isCameraRunning() || !recordCam.isEmpty || !recordDevice.isEmpty
        let update = { PopoverState.shared.isCameraRunning = running }
        if Thread.isMainThread { update() } else { DispatchQueue.main.async(execute: update) }
    }
    
    static func pauseRecording() {
        guard stream != nil else { return }
        let paused: Bool = streamQueue.sync { () -> Bool in
            isPaused.toggle()
            if !isPaused { isResume = true }
            return isPaused
        }
        PopoverState.shared.isPaused = paused
        refreshRecordingMainMenu()
        if paused {
            AudioLevelMonitor.shared.resetLive()
            AudioLevelMonitor.shared.resetSystem()
            // 暂停时精确记下已录时长（界面计时器 0.5 秒刷新一次，不能用它最后一次的值）
            timePassed = elapsedRecordingSeconds(startedAtUptime: startUptime)
        } else {
            // 继续时把开始时间后移暂停的时长；不再额外减 1 秒，否则每继续一次计时就多 1 秒
            startUptime = CACurrentMediaTime() - timePassed
            startTime = Date.now - timePassed
        }
    }
    
    static func toggleMicrophoneMute() {
        guard streamType != nil, recMic, streamType != .idevice else { return }
        let muted: Bool = streamQueue.sync {
            isMicMuted.toggle()
            return isMicMuted
        }
        DispatchQueue.main.async {
            PopoverState.shared.isMicMuted = muted
            refreshRecordingMainMenu()
        }
    }

    /// Records a system-audio `AVAudioFile.write` failure on `streamQueue` so `stopRecording`
    /// never reports false success or triggers post-record actions on corrupt audio.
    private static var systemAudioWriteError: Error?

    static func recordSystemAudioWriteError(_ error: Error) {
        if systemAudioWriteError == nil {
            systemAudioWriteError = error
        }
    }

    /// 新录制开始前重置录制状态（主线程调用）
    static func resetForNewRecording() {
        streamQueue.sync {
            isStopping = false
            sessionStarted = false
            writerFailureReported = false
            systemAudioWriteError = nil
            isPaused = false
            isResume = false
            isMicMuted = false
            saveFrame = false
            activeStream = nil
            lastPTS = nil
            sessionStartTime = nil
            lastVideoPTS = nil
            lastAudioPTS = nil
            lastMicPTS = nil
            timeOffset = CMTime.zero
            isPresenterON = false
            isCameraReady = false
            presenterType = "OFF"
            firstFrame = nil
            latestScreenPixelBuffer = nil
            micTapFormat = nil
        }
        micConfigGeneration += 1
        AudioLevelMonitor.shared.resetLive()
        AudioLevelMonitor.shared.resetSystem()
        discardRequested = false
        isMagnifierEnabled = false
        filePath = nil
        filePath1 = nil
        filePath2 = nil
        recAudioOutputBase = nil
        vW = nil
        vwInput = nil
        awInput = nil
        micInput = nil
        audioFile = nil
        audioFile2 = nil
        startTime = nil
        startUptime = nil
        timePassed = 0
        suspendedCameraNameForPresenter = nil
        PopoverState.shared.isPaused = false
        PopoverState.shared.isMicMuted = false
    }
    
    /// 会话已开始（在 streamQueue 上调用），开始时间在主线程记录
    static func markSessionStarted() {
        sessionStarted = true
        let uptime = CACurrentMediaTime()
        DispatchQueue.main.async {
            if streamType != nil && startUptime == nil {
                startUptime = uptime
                startTime = Date.now
            }
        }
    }
    
    /// 录制中写入失败：只处理一次，通知用户并停止录制（须在 streamQueue 上调用）
    static func handleWriterFailure(_ error: Error?) {
        if writerFailureReported || isStopping { return }
        writerFailureReported = true
        Analytics.recordingFailed(stage: "writing", step: "encoding", type: streamType, error: error)
        let err = error?.localizedDescription ?? "Unknown Error".local
        print("Writer failed during recording: \(err)")
        showNotification(title: "Recording Failed".local, body: err, id: "quickrecorder.error.\(UUID().uuidString)")
        DispatchQueue.main.async { stopRecording(reason: "writeError", error: error) }
    }
    
    /// 追加一段麦克风音频（须在 streamQueue 上调用）
    static func appendMicSample(_ sample: CMSampleBuffer) {
        if isStopping || isPaused || !sessionStarted { return }
        guard let writer = vW, let input = micInput else { return }
        if writer.status == .failed { handleWriterFailure(writer.error); return }
        guard writer.status == .writing else { return }
        // 继续录制后画面可能一直不变（屏幕帧不来），麦克风样本也要能结算暂停偏移，
        // 否则在下一帧画面到来前，讲解声音全部被丢弃
        if !consumeResume(sample) { return }
        var buffer = sample
        if CMTimeCompare(timeOffset, CMTime.zero) > 0 {
            guard let adjusted = adjustTime(sample: sample, by: timeOffset) else { return }
            buffer = adjusted
        }
        let pts = CMSampleBufferGetPresentationTimeStamp(buffer)
        guard pts.isNumeric else { return }
        if let start = sessionStartTime, CMTimeCompare(pts, start) < 0 { return }
        if let prev = lastMicPTS, CMTimeCompare(pts, prev) <= 0 { return }
        if isMicMuted {
            AudioLevelMonitor.shared.pushLiveLevel(0)
            guard let silent = makeSilentSampleBuffer(matching: buffer) else { return }
            buffer = silent
        } else {
            let gain = AudioLevelMonitor.shared.currentGain
            if gain > 1.001 {
                buffer = MicGainProcessor.applyGain(gain, to: buffer)
            }
            AudioLevelMonitor.shared.pushLiveLevel(AudioMeter.measureLevel(from: buffer))
        }
        if input.isReadyForMoreMediaData {
            if input.append(buffer) {
                lastMicPTS = pts
                var end = pts
                let dur = CMSampleBufferGetDuration(buffer)
                if dur.isNumeric && dur.value > 0 { end = CMTimeAdd(end, dur) }
                updateLastPTS(end)
            } else {
                handleWriterFailure(writer.error)
            }
        }
    }

    /// 继续录制后到达的第一段样本（屏幕帧、系统声音或麦克风，谁先到都行）用来结算暂停造成的
    /// 时间偏移，之后所有轨道统一减去 timeOffset。返回 false 表示这段样本应丢弃。
    /// 须在 streamQueue 上调用。
    static func consumeResume(_ sample: CMSampleBuffer) -> Bool {
        guard isResume else { return true }
        let rawPTS = CMSampleBufferGetPresentationTimeStamp(sample)
        guard rawPTS.isNumeric else { return false }
        isResume = false
        guard let last = lastPTS, last.isNumeric else { return false }
        let pts = CMTimeSubtract(rawPTS, timeOffset)
        let off = CMTimeSubtract(pts, last)
        if CMTimeCompare(off, CMTime.zero) > 0 { timeOffset = CMTimeAdd(timeOffset, off) }
        return true
    }
    
    /// 记录已写入媒体的结束时间（须在 streamQueue 上调用）
    static func updateLastPTS(_ end: CMTime) {
        if let last = lastPTS, last.flags.contains(CMTimeFlags.valid), CMTimeCompare(last, end) >= 0 { return }
        lastPTS = end
    }
    
    /// 停止麦克风采集（只清理实际启动过的组件，可重复调用，未启用麦克风时不触发 AVAudioEngine 初始化）
    static func stopMicCapture() {
        AudioLevelMonitor.shared.resetLive()
        let tearDown = {
            micConfigGeneration += 1
            AudioRecorder.shared.stop()
            if let o = micConfigObserver { NotificationCenter.default.removeObserver(o); micConfigObserver = nil }
            micTapFormat = nil
            if micTapInstalled {
                audioEngine.inputNode.removeTap(onBus: 0)
                micTapInstalled = false
                if audioEngine.isRunning { audioEngine.stop() }
            }
            if aecStarted {
                try? AECEngine.stopAudioUnit()
                aecStarted = false
            }
        }
        if Thread.isMainThread { tearDown() } else { DispatchQueue.main.async(execute: tearDown) }
    }
    
    /// 在默认麦克风上安装采集 tap 并启动音频引擎。录制开始时调用一次；之后输入设备变化
    /// （插拔耳机、换默认麦克风）时 AVAudioEngine 会自动停止，这里会自动重新安装并继续采集，
    /// 新设备的音频被转换成录制开始时的格式，写入器不受影响。
    static func startMicTap() throws {
        if !micTapInstalled && !audioEngine.isRunning {
            audioEngine.reset()
        }
        let input = audioEngine.inputNode
        let format = input.inputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else {
            throw RecordingError("No available microphone input.", code: "noMicInput")
        }
        // The microphone track is at most stereo: convert interfaces with more inputs to their
        // first two channels, otherwise appending failed and stopped the recording (#133)
        if micTapFormat == nil {
            micTapFormat = format.channelCount > 2
                ? (AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 2) ?? format)
                : format
        }
        let target = micTapFormat ?? format
        let converter: AVAudioConverter?
        if format == target {
            converter = nil
        } else {
            guard let conv = AVAudioConverter(from: format, to: target) else {
                throw RecordingError("Unable to convert microphone audio format.", code: "micConverter")
            }
            if format.channelCount > target.channelCount {
                conv.channelMap = (0..<Int(target.channelCount)).map { NSNumber(value: $0) }
            }
            converter = conv
        }
        if micTapInstalled { input.removeTap(onBus: 0) }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, when in
            let hostTime: UInt64? = when.isHostTimeValid ? when.hostTime : nil
            var out = buffer
            if let converter = converter {
                let capacity = AVAudioFrameCount(Double(buffer.frameLength) * target.sampleRate / format.sampleRate) + 32
                guard let converted = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
                var fed = false
                var error: NSError?
                _ = converter.convert(to: converted, error: &error) { _, status in
                    if fed { status.pointee = .noDataNow; return nil }
                    fed = true
                    status.pointee = .haveData
                    return buffer
                }
                if error != nil || converted.frameLength == 0 { return }
                out = converted
            }
            // 在回调线程上立即转换（会拷贝数据），再交给串行队列写入
            guard let sample = out.sampleBuffer(hostTime: hostTime) else { return }
            streamQueue.async { appendMicSample(sample) }
        }
        micTapInstalled = true
        do {
            try audioEngine.start()
        } catch {
            input.removeTap(onBus: 0)
            micTapInstalled = false
            throw error
        }
        if micConfigObserver == nil {
            micConfigObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: audioEngine, queue: .main) { _ in
                guard streamType != nil, recMic, streamQueue.sync(execute: { !isStopping }) else { return }
                micConfigGeneration += 1
                let gen = micConfigGeneration
                if micTapInstalled {
                    audioEngine.inputNode.removeTap(onBus: 0)
                    micTapInstalled = false
                }
                audioEngine.reset()
                AudioLevelMonitor.shared.resetLive()
                attemptMicTapRecovery(generation: gen, attempt: 1)
            }
        }
    }

    /// Gives CoreAudio a brief moment to settle the new default input device after plugging or
    /// unplugging Bluetooth/USB audio devices mid-recording, retrying once more before giving up.
    private static func attemptMicTapRecovery(generation: Int, attempt: Int) {
        let delay: TimeInterval = (attempt == 1) ? 0.25 : 0.5
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard micConfigGeneration == generation else { return }
            let stillRecording = streamType != nil && recMic && streamQueue.sync(execute: { !isStopping })
            guard stillRecording else { return }
            do {
                try startMicTap()
                Analytics.micFallback(trigger: "configChange", result: "ok")
            } catch {
                if attempt < 2 {
                    attemptMicTapRecovery(generation: generation, attempt: attempt + 1)
                } else {
                    Analytics.micFallback(trigger: "configChange", result: "failed")
                    AudioLevelMonitor.shared.resetLive()
                    showNotification(title: "Microphone Unavailable".local,
                                     body: "The microphone changed during recording and could not be resumed. The rest of this recording has no microphone audio.".local,
                                     id: "quickrecorder.error.\(UUID().uuidString)")
                }
            }
        }
    }

    /// Stops any active webcam overlay session (leaving iPhone/iPad `.idevice` capture untouched).
    static func stopWebcamOverlaySession() {
        let closeUI = {
            if let obs = cameraDisconnectObserver {
                NotificationCenter.default.removeObserver(obs)
                cameraDisconnectObserver = nil
            }
            if camWindow.isVisible { camWindow.close() }
            camWindow.contentView = nil
            hideMousePointer = false
            hideScreenMagnifier = false
        }
        if Thread.isMainThread { closeUI() } else { DispatchQueue.main.async(execute: closeUI) }
        recordCam = ""
        let session = captureSession
        captureSession = nil
        if let session {
            cameraQueue.async {
                if session.isRunning { session.stopRunning() }
                syncCameraRunningState()
            }
        }
        syncCameraRunningState()
    }

    /// Cancels an in-flight recording startup before `SCContext.stream` is assigned (for example
    /// if the user presses Stop or double-taps `tinyrecorder://toggle` right after starting).
    static func cancelPendingStart(reason: String = "user") {
        let work = {
            guard streamType != nil, streamType != .idevice, stream == nil else { return }
            let recordingID = Analytics.recordingID ?? Analytics.pendingRequestID
            let failedType = streamType
            let path = filePath
            let path1 = filePath1
            streamQueue.sync {
                isStopping = true
                activeStream = nil
                saveFrame = false
                isPresenterON = false
                isCameraReady = false
                presenterType = "OFF"
                latestScreenPixelBuffer = nil
            }
            recOutputBase = nil
            recAudioOutputBase = nil
            nextMicOverride = nil
            recQuiet = false
            nextFromScript = false
            recFromScript = false
            recCopyToClipboard = false
            discardRequested = false
            autoStop = 0
            AudioLevelMonitor.shared.resetLive()
            AudioLevelMonitor.shared.resetSystem()
            MicPreviewMonitor.shared.setRecordingSuspended(false)
            Analytics.recordingCancelled(step: "starting", reason: reason, id: recordingID)
            savingFinished(recordingID: recordingID, file: nil, error: nil)
            Analytics.recordingID = nil
            HiddenAppsWatcher.stop()
            if let writer = vW, writer.status == .writing { writer.cancelWriting() }
            vW = nil
            vwInput = nil
            awInput = nil
            micInput = nil
            audioFile = nil
            audioFile2 = nil
            filePath = nil
            filePath1 = nil
            filePath2 = nil
            if failedType == .systemaudio {
                for p in [path, path1].compactMap({ $0 }) where !p.isEmpty && fd.fileExists(atPath: p) {
                    try? fd.removeItem(atPath: p)
                }
            }
            DiskSpace.stopMonitoring()
            SleepPreventer.shared.allowSleep()
            stopMicCapture()
            stopWebcamOverlaySession()
            suspendedCameraNameForPresenter = nil
            AVOutputClass.shared.closePreview()
            closeRecordingController()
            closeAreaOverlayers()
            PopoverState.shared.isPaused = false
            PopoverState.shared.isMicMuted = false
            isMagnifierEnabled = false
            window = nil
            screen = nil
            application = nil
            startTime = nil
            startUptime = nil
            timePassed = 0
            firstFrame = nil
            streamType = nil
            updateStatusBar()
        }
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }

    /// 安全地结束写入器，completion 在后台线程回调，参数表示文件是否成功写完
    static func finishWriter(_ writer: AVAssetWriter, sessionStarted hadSession: Bool = SCContext.sessionStarted, completion: @escaping (Bool) -> Void) {
        guard writer.status == .writing else {
            completion(writer.status == .completed)
            return
        }
        guard hadSession else {
            // 一帧都没收到：没有可保存的内容
            writer.cancelWriting()
            completion(false)
            return
        }
        for input in writer.inputs { input.markAsFinished() }
        writer.finishWriting {
            completion(writer.status == .completed)
        }
    }
    
    /// Creation date and software tags written into recorded movies, like the system
    /// screenshot / screen recording tools do (#131)
    static func recordingMetadata() -> [AVMetadataItem] {
        let date = AVMutableMetadataItem()
        date.identifier = .commonIdentifierCreationDate
        date.value = ISO8601DateFormatter().string(from: Date()) as NSString
        let software = AVMutableMetadataItem()
        software.identifier = .commonIdentifierSoftware
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        software.value = "TinyRecorder \(version)" as NSString
        return [date, software]
    }

    static func reportSaveFailure(_ error: Error?, type: StreamType? = nil, recordingID: String?, notify: Bool = true) {
        let err = error?.localizedDescription ?? "No content was captured.".local
        print("Failed to save recording: \(err)")
        // No error: not a single frame arrived before the stop
        Analytics.recordingFailed(stage: "saving", step: "saving", type: type ?? streamType, error: error,
                                  reason: error == nil ? "noContentCaptured" : nil, id: recordingID)
        savingFinished(recordingID: recordingID, file: nil, error: err)
        if notify {
            showNotification(title: "Failed to save file".local, body: err, id: "quickrecorder.error.\(UUID().uuidString)")
        }
    }
    
    /// Converts a staging triple-extension recording URL (either hidden `.Name.mp4.mp4.mp4`
    /// or legacy `Name.mp4.mp4.mp4`) back to its visible final URL (`Name.mp4`).
    static func finalOutputURL(fromStagingURL stagingURL: URL) -> URL {
        let stripped = stagingURL.deletingPathExtension().deletingPathExtension()
        let name = stripped.lastPathComponent
        if name.hasPrefix(".") && name.count > 1 {
            return stripped.deletingLastPathComponent().appendingPathComponent(String(name.dropFirst()))
        }
        return stripped
    }

    /// 混音失败（或只有一条音轨无需混音）时，把中间文件改回正常文件名，避免录制丢失
    static func recoverUnmixedRecording(videoURL: URL) -> URL {
        let partialAudioURL = videoURL.deletingPathExtension()
        let targetURL = finalOutputURL(fromStagingURL: videoURL)
        guard fd.fileExists(atPath: videoURL.path) else { return targetURL }
        if fd.fileExists(atPath: partialAudioURL.path) { try? fd.removeItem(at: partialAudioURL) }
        if fd.fileExists(atPath: targetURL.path) { try? fd.removeItem(at: targetURL) }
        do {
            try fd.moveItem(at: videoURL, to: targetURL)
            return targetURL
        } catch {
            print("Failed to rename unmixed recording: \(error.localizedDescription)")
            return videoURL
        }
    }
    
    static func beginFinalization() {
        let work: () -> Void = {
            pendingMixes += 1
        }
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }

    static func endFinalization() {
        let work: () -> Void = {
            pendingMixes = max(0, pendingMixes - 1)
            if pendingMixes == 0, let done = onMixesFinished {
                onMixesFinished = nil
                done()
            }
        }
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }

    /// A quit or crash while mixing leaves the temporary hidden ".X.mp4.mp4.mp4" (or legacy
    /// "X.mp4.mp4.mp4") in the save folder. Restores its real visible name at launch.
    static func recoverLeftoverMixFiles() {
        // Never touch mix temp files while another TinyRecorder instance is running.
        guard AppDelegate.otherRunningInstances().isEmpty else { return }
        let dir = resolvedSaveDirectory
        guard let names = try? fd.contentsOfDirectory(atPath: dir) else { return }
        for name in names {
            guard let ext = ["mp4", "mov"].first(where: { name.hasSuffix(".\($0).\($0).\($0)") }) else { continue }
            let url = URL(fileURLWithPath: dir).appendingPathComponent(name)
            let partialAudioURL = url.deletingPathExtension()
            let targetURL = finalOutputURL(fromStagingURL: url)
            guard targetURL.pathExtension == ext, !fd.fileExists(atPath: targetURL.path) else { continue }
            if fd.fileExists(atPath: partialAudioURL.path) { try? fd.removeItem(at: partialAudioURL) }
            try? fd.moveItem(at: url, to: targetURL)
        }
    }

    /// Stops the recording and moves what was recorded to the Trash instead of saving it (#64)
    static func discardRecording() {
        guard streamType != nil, streamType != .idevice else { return }
        stopRecording(reason: "discard", discard: true)
    }

    /// Called once a recording file is saved: reports it and optionally copies it to the
    /// clipboard (#289). `recordingID` is the one captured when the recording stopped.
    static func recordingSaved(_ url: URL, type: StreamType?, recordingID: String?, copyToClipboard: Bool = false, quiet: Bool = false, deferPostActions: Bool = false) {
        let exists = fd.fileExists(atPath: url.path)
        // Counted as saved only once the file is really there
        if exists {
            Analytics.recordingSaved(type, id: recordingID)
        } else {
            Analytics.recordingFailed(stage: "saving", step: "saving", type: type, error: nil, reason: "fileMissing", id: recordingID)
        }
        savingFinished(recordingID: recordingID, file: url, error: nil)
        guard !deferPostActions else { return }
        copyRecordingToClipboard(url, force: copyToClipboard)
        if exists && !quiet {
            PostRecordAction.runIfConfigured(for: url, type: type)
        }
    }

    static func copyRecordingToClipboard(_ url: URL, force: Bool = false) {
        guard force || ud.bool(forKey: "copyToClipboard") else { return }
        DispatchQueue.main.async {
            guard fd.fileExists(atPath: url.path) else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([url as NSURL])
        }
    }

    /// `reason` and `error` only go to the statistics (Recording.finished's stopReason, see
    /// Analytics.recordingFinished).
    static func stopRecording(reason: String = "user", error stopError: Error? = nil, discard: Bool = false) {
        guard streamType != nil else { return }
        // 防重入；并在串行队列上置位同时快照 sessionStarted 和音频写入错误，保证此后的回调都不会再写入
        let (firstCall, hadSession, sysAudioError): (Bool, Bool, Error?) = streamQueue.sync {
            if isStopping { return (false, false, nil) }
            isStopping = true
            return (true, sessionStarted, systemAudioWriteError)
        }
        guard firstCall else { return }
        let shouldDiscard = discard || discardRequested
        discardRequested = false
        
        DiskSpace.stopMonitoring()
        SleepPreventer.shared.allowSleep()
        autoStop = 0
        recordCam = ""
        recordDevice = ""
        suspendedCameraNameForPresenter = nil
        isMagnifierEnabled = false
        mousePointer.orderOut(nil)
        screenMagnifier.orderOut(nil)
        AppDelegate.shared.stopGlobalMouseMonitor()
        HiddenAppsWatcher.stop()

        closeAreaOverlayers()
        
        if stream != nil { stream.stopCapture() }
        stream = nil
        stopMicCapture()
        
        let currentType = streamType
        let writer = vW
        let path: String = filePath ?? ""
        let path1: String = filePath1 ?? path
        let remuxVideo = recMic && recWinSound && recRemuxAudio
        let remuxQma = recMic && recRemuxAudio
        let audioOutputBase = recAudioOutputBase
        recAudioOutputBase = nil
        let hadMic = recMic
        let audioFmt = recAudioFormat
        let trimAfter = ud.bool(forKey: "trimAfterRecord")
        let quiet = recQuiet
        recQuiet = false
        recFromScript = false
        let copyOnSave = recCopyToClipboard
        recCopyToClipboard = false
        let needsPreviewImage = !shouldDiscard && !quiet && currentType != .systemaudio && ud.bool(forKey: "showPreview") && !(remuxVideo && trimAfter)
        let previewImage: NSImage? = needsPreviewImage ? firstFrame?.nsImage : nil
        // Saving finishes asynchronously, after the recording state is reset below
        let recordingID = Analytics.recordingID
        // Stopped while the capture was still starting: nothing was recorded. Cancelled by
        // the user, or a start failure when an error stopped it. (Its writer then fails to
        // save, which isn't reported: there is no recording ID.)
        if recordingID == nil {
            if reason == "system" || reason == "writeError" {
                Analytics.startFailed(step: reason == "writeError" ? "encoding" : "capture", type: currentType, error: stopError)
            } else {
                Analytics.recordingCancelled(step: "starting", reason: shouldDiscard ? "discard" : reason)
            }
        }
        if shouldDiscard {
            Analytics.recordingDiscarded(currentType)
            savingFinished(recordingID: recordingID, file: nil, error: "The recording was discarded.")
            Analytics.recordingID = nil
        } else {
            // Must run before isPaused / startTime / startUptime are reset below so duration is accurate.
            Analytics.recordingFinished(currentType, startedAt: startTime, duration: elapsedRecordingSeconds(), reason: reason, error: stopError)
            Analytics.recordingID = nil
        }

        // Release capture/writer references & reset UI immediately so stopRecording never blocks the main thread.
        filePath = nil
        filePath1 = nil
        filePath2 = nil
        vW = nil
        vwInput = nil
        awInput = nil
        micInput = nil
        filter = nil
        audioFile = nil
        audioFile2 = nil
        streamQueue.sync {
            isPaused = false
            isResume = false
            isMicMuted = false
            saveFrame = false
            activeStream = nil
            sessionStarted = false
            lastPTS = nil
            sessionStartTime = nil
            lastVideoPTS = nil
            lastAudioPTS = nil
            lastMicPTS = nil
            isPresenterON = false
            isCameraReady = false
            presenterType = "OFF"
            latestScreenPixelBuffer = nil
        }
        PopoverState.shared.isPaused = false
        PopoverState.shared.isMicMuted = false
        hideMousePointer = false
        hideScreenMagnifier = false
        window = nil
        screen = nil
        application = nil
        startTime = nil
        startUptime = nil
        timePassed = 0
        streamType = nil
        firstFrame = nil
        AudioLevelMonitor.shared.resetLive()
        AudioLevelMonitor.shared.resetSystem()
        MicPreviewMonitor.shared.setRecordingSuspended(false)
        let closeOverlays = {
            closeRecordingController()
            stopWebcamOverlaySession()
            AVOutputClass.shared.closePreview()
        }
        if Thread.isMainThread { closeOverlays() } else { DispatchQueue.main.async(execute: closeOverlays) }
        updateStatusBar()

        if shouldDiscard {
            if let writer, writer.status == .writing { writer.cancelWriting() }
            // Delete unfinalized / staging files directly instead of putting partial or corrupt
            // packages (e.g. a `.qma` whose mic writer was cancelled) into the user's Trash.
            var paths = [path]
            if currentType == .systemaudio { paths.append(path1) }
            for p in paths where !p.isEmpty && fd.fileExists(atPath: p) {
                try? fd.removeItem(atPath: p)
            }
            if !quiet {
                showNotification(title: "Recording Discarded".local, body: "The recording was discarded.".local, id: "quickrecorder.completed.\(UUID().uuidString)")
            }
            return
        }
        let alreadyNotifiedWriteError = (reason == "writeError")
        let willOpenTrimmer = !quiet && trimAfter
        
        if currentType != .systemaudio {
            if let writer {
                beginFinalization()
                finishWriter(writer, sessionStarted: hadSession) { ok in
                    if !ok {
                        print("Video writing failed with status: \(writer.status.rawValue), error: \(String(describing: writer.error))")
                        reportSaveFailure(writer.error, type: currentType, recordingID: recordingID, notify: !alreadyNotifiedWriteError)
                        endFinalization()
                    } else if remuxVideo {
                        if !hasSpaceToMix(at: path) {
                            let finalURL = recoverUnmixedRecording(videoURL: path.url)
                            Analytics.recordingFailed(stage: "mixing", step: "mixing", type: currentType, error: nil, reason: "lowDiskSpace", id: recordingID)
                            recordingSaved(finalURL, type: currentType, recordingID: recordingID, copyToClipboard: copyOnSave, quiet: quiet, deferPostActions: willOpenTrimmer)
                            let body = "Not enough free disk space to mix the audio tracks.".local + " " + String(format: "The recording was saved with separate audio tracks to: %@".local, finalURL.path)
                            showNotification(title: "Audio Not Mixed".local, body: body, id: "quickrecorder.error.\(UUID().uuidString)")
                            DispatchQueue.main.async {
                                endFinalization()
                                if quiet {
                                    // A script asked for no preview or trimmer.
                                } else if trimAfter {
                                    AppDelegate.shared.openVideoTrimmer(url: finalURL, fromAutoTrim: true, recordingType: currentType, copyToClipboardOverride: copyOnSave)
                                } else {
                                    showPreview(path: finalURL.path, image: previewImage)
                                }
                            }
                        } else {
                            mixAudioTracks(videoURL: path.url, quiet: quiet) { result in
                                let finalURL: URL
                                switch result {
                                case .success(let url):
                                    finalURL = url
                                    recordingSaved(url, type: currentType, recordingID: recordingID, copyToClipboard: copyOnSave, quiet: quiet, deferPostActions: willOpenTrimmer)
                                    print("Exported video to \(String(describing: url.path))")
                                    if !quiet && !trimAfter && !ud.bool(forKey: "showPreview") {
                                        showNotification(title: "Recording Completed".local, body: String(format: "File saved to: %@".local, url.path), id: "quickrecorder.completed.\(UUID().uuidString)")
                                    }
                                case .failure(let error):
                                    print("Failed to export video: \(error.localizedDescription)")
                                    finalURL = recoverUnmixedRecording(videoURL: path.url)
                                    // The recording is kept, only without the mixed audio
                                    Analytics.recordingFailed(stage: "mixing", step: "mixing", type: currentType, error: error, id: recordingID)
                                    recordingSaved(finalURL, type: currentType, recordingID: recordingID, copyToClipboard: copyOnSave, quiet: quiet, deferPostActions: willOpenTrimmer)
                                    let body = String(format: "File saved to: %@".local, finalURL.path) + "\n" + error.localizedDescription
                                    showNotification(title: "Failed to mix audio tracks".local, body: body, id: "quickrecorder.error.\(UUID().uuidString)")
                                }
                                DispatchQueue.main.async {
                                    endFinalization()
                                    if quiet {
                                        // A script asked for no preview or trimmer.
                                    } else if trimAfter {
                                        AppDelegate.shared.openVideoTrimmer(url: finalURL, fromAutoTrim: true, recordingType: currentType, copyToClipboardOverride: copyOnSave)
                                    } else {
                                        showPreview(path: finalURL.path, image: previewImage)
                                    }
                                }
                            }
                        }
                    } else {
                        recordingSaved(path.url, type: currentType, recordingID: recordingID, copyToClipboard: copyOnSave, quiet: quiet, deferPostActions: willOpenTrimmer)
                        DispatchQueue.main.async {
                            endFinalization()
                            if quiet {
                                // A script asked for no preview or trimmer.
                            } else if trimAfter {
                                AppDelegate.shared.openVideoTrimmer(url: path.url, fromAutoTrim: true, recordingType: currentType, copyToClipboardOverride: copyOnSave)
                            } else if !ud.bool(forKey: "showPreview") {
                                let title = "Recording Completed".local
                                let body = String(format: "File saved to: %@".local, path)
                                let id = "quickrecorder.completed.\(UUID().uuidString)"
                                showNotification(title: title, body: body, id: id)
                            } else {
                                showPreview(path: path, image: previewImage)
                            }
                        }
                    }
                }
            } else {
                reportSaveFailure(nil, type: currentType, recordingID: recordingID, notify: !alreadyNotifiedWriteError)
            }
        } else {
            if hadMic {
                if let writer {
                    beginFinalization()
                    finishWriter(writer, sessionStarted: hadSession) { ok in
                        let error = writer.error
                        DispatchQueue.main.async {
                            finalizeQmaRecording(path: path, outputBase: audioOutputBase, micSaved: ok, hadSession: hadSession, sysAudioError: sysAudioError, error: error, remux: remuxQma, recordingID: recordingID, quiet: quiet, copyToClipboard: copyOnSave, notifyOnFailure: !alreadyNotifiedWriteError) {
                                endFinalization()
                            }
                        }
                    }
                } else {
                    finalizeQmaRecording(path: path, outputBase: audioOutputBase, micSaved: false, hadSession: hadSession, sysAudioError: sysAudioError, error: nil, remux: remuxQma, recordingID: recordingID, quiet: quiet, copyToClipboard: copyOnSave, notifyOnFailure: !alreadyNotifiedWriteError)
                }
            } else if audioFmt == AudioFormat.mp3.rawValue {
                guard hadSession && sysAudioError == nil else {
                    if !hadSession && !path1.isEmpty { try? fd.removeItem(atPath: path1) }
                    reportSaveFailure(sysAudioError, type: currentType, recordingID: recordingID, notify: !alreadyNotifiedWriteError)
                    return
                }
                beginFinalization()
                Task {
                    defer { endFinalization() }
                    let outPutUrl = path.hasSuffix(".mp3") ? path.url : (String(path.dropLast(4)) + ".mp3").url
                    do {
                        try await m4a2mp3(inputUrl: path1.url, outputUrl: outPutUrl)
                        try? fd.removeItem(atPath: path1)
                        recordingSaved(outPutUrl, type: currentType, recordingID: recordingID, copyToClipboard: copyOnSave, quiet: quiet)
                        if !quiet && !ud.bool(forKey: "showPreview") {
                            let title = "Recording Completed".local
                            let body = String(format: "File saved to: %@".local, outPutUrl.path)
                            let id = "quickrecorder.completed.\(UUID().uuidString)"
                            showNotification(title: title, body: body, id: id)
                        } else if !quiet {
                            DispatchQueue.main.async { showPreview(path: outPutUrl.path, image: NSImage(named: "audioIcon")) }
                        }
                    } catch {
                        // Clean up partial MP3 and preserve the recorded M4A so conversion errors never lose audio.
                        try? fd.removeItem(at: outPutUrl)
                        var fallbackURL = outPutUrl.deletingPathExtension().appendingPathExtension("m4a")
                        if fd.fileExists(atPath: fallbackURL.path) {
                            let stem = outPutUrl.deletingPathExtension().lastPathComponent
                            let dir = outPutUrl.deletingLastPathComponent()
                            var n = 2
                            repeat {
                                fallbackURL = dir.appendingPathComponent("\(stem) (\(n)).m4a")
                                n += 1
                            } while fd.fileExists(atPath: fallbackURL.path)
                        }
                        var rescuedURL: URL? = nil
                        if fd.fileExists(atPath: path1) {
                            do {
                                try fd.moveItem(at: path1.url, to: fallbackURL)
                                rescuedURL = fallbackURL
                            } catch {
                                try? fd.copyItem(at: path1.url, to: fallbackURL)
                                if fd.fileExists(atPath: fallbackURL.path) {
                                    try? fd.removeItem(atPath: path1)
                                    rescuedURL = fallbackURL
                                }
                            }
                        }
                        Analytics.recordingFailed(stage: "converting", step: "converting", type: currentType, error: error, id: recordingID)
                        if let rescuedURL {
                            recordingSaved(rescuedURL, type: currentType, recordingID: recordingID, copyToClipboard: copyOnSave, quiet: quiet)
                            let body = String(format: "File saved to: %@".local, rescuedURL.path) + "\n" + error.localizedDescription
                            showNotification(title: "Failed to save file".local, body: body, id: "quickrecorder.error.\(UUID().uuidString)")
                            if !quiet && ud.bool(forKey: "showPreview") {
                                DispatchQueue.main.async { showPreview(path: rescuedURL.path, image: NSImage(named: "audioIcon")) }
                            }
                        } else {
                            savingFinished(recordingID: recordingID, file: nil, error: error.localizedDescription)
                            showNotification(title: "Failed to save file".local, body: "\(error.localizedDescription)", id: "quickrecorder.error.\(UUID().uuidString)")
                        }
                    }
                }
            } else {
                guard hadSession && sysAudioError == nil else {
                    if !hadSession && !path.isEmpty { try? fd.removeItem(atPath: path) }
                    reportSaveFailure(sysAudioError, type: currentType, recordingID: recordingID, notify: !alreadyNotifiedWriteError)
                    return
                }
                recordingSaved(path.url, type: currentType, recordingID: recordingID, copyToClipboard: copyOnSave, quiet: quiet)
                if !quiet && !ud.bool(forKey: "showPreview") {
                    let title = "Recording Completed".local
                    let body = String(format: "File saved to: %@".local, path)
                    let id = "quickrecorder.completed.\(UUID().uuidString)"
                    showNotification(title: title, body: body, id: id)
                } else if !quiet {
                    showPreview(path: path, image: NSImage(named: "audioIcon"))
                }
            }
        }
    }
    
    /// qma（系统声音 + 麦克风分轨）录制收尾：必须在麦克风写入器完成之后调用（主线程）
    private static func finalizeQmaRecording(path: String, outputBase: String? = nil, micSaved: Bool, hadSession: Bool, sysAudioError: Error?, error: Error?, remux: Bool, recordingID: String?, quiet: Bool, copyToClipboard: Bool = false, notifyOnFailure: Bool = true, onComplete: (() -> Void)? = nil) {
        guard micSaved && sysAudioError == nil else {
            let effectiveError = sysAudioError ?? error
            Analytics.recordingFailed(stage: "saving", step: "saving", type: .systemaudio, error: effectiveError,
                                      reason: effectiveError == nil ? "noContentCaptured" : nil, id: recordingID)
            let err = effectiveError?.localizedDescription ?? "No content was captured.".local
            savingFinished(recordingID: recordingID, file: nil, error: err)
            if !hadSession && !path.isEmpty {
                try? fd.removeItem(atPath: path)
            }
            if notifyOnFailure {
                let body: String
                if hadSession && !path.isEmpty && fd.fileExists(atPath: path) {
                    body = String(format: "File saved to: %@".local, path) + "\n" + err
                } else {
                    body = err
                }
                showNotification(title: "Failed to save file".local, body: body, id: "quickrecorder.error.\(UUID().uuidString)")
            }
            onComplete?()
            return
        }
        // When remux is on, mix the staging `.qma` package into a single audio file and delete
        // the staging `.qma` once the exported file is verified on disk (matching video remux).
        // On low disk space or mix failure, fall back to keeping the `.qma` package intact.
        if remux {
            let fileURL = path.url
            if !hasSpaceToMix(at: path) {
                Analytics.recordingFailed(stage: "mixing", step: "mixing", type: .systemaudio, error: nil, reason: "lowDiskSpace", id: recordingID)
                recordingSaved(fileURL, type: .systemaudio, recordingID: recordingID, copyToClipboard: copyToClipboard, quiet: quiet)
                let body = "Not enough free disk space to mix the audio tracks.".local + " " + String(format: "The recording was saved with separate audio tracks to: %@".local, fileURL.path)
                showNotification(title: "Audio Not Mixed".local, body: body, id: "quickrecorder.error.\(UUID().uuidString)")
                if !quiet && ud.bool(forKey: "showPreview") {
                    showPreview(path: fileURL.path, image: NSImage(named: "qmaIcon"))
                }
                onComplete?()
                return
            }
            do {
                let info = try qmaPackageHandle.loadInfo(from: fileURL)
                let audioPlayerManager = AudioPlayerManager()
                audioPlayerManager.loadAudioFiles(format: info.format, package: fileURL, encoder: info.encoder, saveMP3: info.exportMP3)
                audioPlayerManager.sysVol = info.sysVol
                audioPlayerManager.micVol = info.micVol
                let exportMP3 = info.exportMP3
                let format = exportMP3 ? "mp3" : info.format
                let targetBaseURL = outputBase.map { URL(fileURLWithPath: $0) } ?? fileURL.deletingPathExtension()
                // Avoid silently overwriting a pre-existing sibling file when mixing from .qma
                var saveURL = targetBaseURL.appendingPathExtension(format)
                if fd.fileExists(atPath: saveURL.path) {
                    let base = targetBaseURL.lastPathComponent
                    let dir = targetBaseURL.deletingLastPathComponent()
                    var n = 2
                    repeat {
                        saveURL = dir.appendingPathComponent("\(base) (\(n)).\(format)")
                        n += 1
                    } while fd.fileExists(atPath: saveURL.path)
                }
                audioPlayerManager.saveFile(saveURL, saveAsMP3: exportMP3, quiet: quiet, notifyOnCompletion: false) { exportedURL, exportError in
                    if let exportedURL {
                        if exportedURL.standardizedFileURL != fileURL.standardizedFileURL,
                           fd.fileExists(atPath: exportedURL.path),
                           (DiskSpace.fileSize(at: exportedURL.path) ?? 0) > 0 {
                            try? fd.removeItem(at: fileURL)
                        }
                        recordingSaved(exportedURL, type: .systemaudio, recordingID: recordingID, copyToClipboard: copyToClipboard, quiet: quiet)
                        if !quiet && !ud.bool(forKey: "showPreview") {
                            let title = "Recording Completed".local
                            let body = String(format: "File saved to: %@".local, exportedURL.path)
                            let id = "quickrecorder.completed.\(UUID().uuidString)"
                            showNotification(title: title, body: body, id: id)
                        } else if !quiet {
                            showPreview(path: exportedURL.path, image: NSImage(named: "audioIcon"))
                        }
                    } else {
                        // Fall back to keeping the .qma package if mixing failed
                        Analytics.recordingFailed(stage: "mixing", step: "mixing", type: .systemaudio, error: exportError, id: recordingID)
                        recordingSaved(fileURL, type: .systemaudio, recordingID: recordingID, copyToClipboard: copyToClipboard, quiet: quiet)
                        if !quiet {
                            let detail = exportError.map { "\n" + $0.localizedDescription } ?? ""
                            let body = String(format: "File saved to: %@".local, fileURL.path) + detail
                            showNotification(title: "Failed to mix audio tracks".local, body: body, id: "quickrecorder.error.\(UUID().uuidString)")
                            if ud.bool(forKey: "showPreview") {
                                showPreview(path: fileURL.path, image: NSImage(named: "qmaIcon"))
                            }
                        }
                        if let exportError {
                            print("Failed to mix .qma audio tracks: \(exportError.localizedDescription)")
                        }
                    }
                    onComplete?()
                }
            } catch {
                Analytics.recordingFailed(stage: "mixing", step: "mixing", type: .systemaudio, error: error, id: recordingID)
                recordingSaved(fileURL, type: .systemaudio, recordingID: recordingID, copyToClipboard: copyToClipboard, quiet: quiet)
                let body = String(format: "File saved to: %@".local, path) + "\n" + error.localizedDescription
                showNotification(title: "Failed to mix audio tracks".local, body: body, id: "quickrecorder.error.\(UUID().uuidString)")
                if !quiet && ud.bool(forKey: "showPreview") {
                    showPreview(path: path, image: NSImage(named: "qmaIcon"))
                }
                onComplete?()
            }
        } else {
            recordingSaved(path.url, type: .systemaudio, recordingID: recordingID, copyToClipboard: copyToClipboard, quiet: quiet)
            if !quiet && !ud.bool(forKey: "showPreview") {
                let title = "Recording Completed".local
                let body = String(format: "File saved to: %@".local, path)
                let id = "quickrecorder.completed.\(UUID().uuidString)"
                showNotification(title: title, body: body, id: id)
            } else if !quiet {
                showPreview(path: path, image: NSImage(named: "qmaIcon"))
            }
            onComplete?()
        }
    }
    
    static func showPreview(path: String, image: NSImage? = nil) {
        if !ud.bool(forKey: "showPreview") { return }
        let start = {
            PreviewView.activeGeneration += 1
            let targetGeneration = PreviewView.activeGeneration
            let present: (NSImage) -> Void = { previewImage in
                guard targetGeneration == PreviewView.activeGeneration,
                      let screen = getScreenWithMouse() else { return }
                let contentView = NSHostingView(rootView: PreviewView(frame: previewImage, filePath: path, generation: targetGeneration))
                previewWindow.setContentSize(NSSize(width: 292, height: 210))
                previewWindow.contentView = contentView
                let vf = screen.visibleFrame
                previewWindow.setFrameOrigin(NSPoint(x: vf.maxX - 292 - 16, y: vf.minY + 20))
                previewWindow.orderFrontRegardless()
            }

            if let provided = image {
                present(provided)
                return
            }
            if streamType == nil, path == filePath, let first = firstFrame?.nsImage {
                present(first)
                return
            }
            MediaExporter.loadThumbnail(for: path.url) { loaded in
                let fallback = loaded ?? NSWorkspace.shared.icon(forFile: path)
                present(fallback)
            }
        }
        if Thread.isMainThread { start() } else { DispatchQueue.main.async(execute: start) }
    }
    
    static func m4a2mp3(inputUrl: URL, outputUrl: URL) async throws {
        let progress = Progress()
        let lameEncoder = try SwiftLameEncoder(
            sourceUrl: inputUrl,
            configuration: .init(
                sampleRate: .custom(48000),
                bitrateMode: .constant(Int32(ud.integer(forKey: "audioQuality"))),
                quality: .nearBest
            ),
            destinationUrl: outputUrl,
            progress: progress // optional
        )
        try await lameEncoder.encode(priority: .userInitiated)
    }
    
    static func trimVideo() {
        guard ud.bool(forKey: "trimAfterRecord"), let path = filePath, !path.isEmpty else { return }
        AppDelegate.shared.openVideoTrimmer(url: path.url)
    }
    
    static func getCameras() -> [AVCaptureDevice] {
        let deviceTypes: [AVCaptureDevice.DeviceType]
        if #available(macOS 14.0, *) {
            deviceTypes = [.builtInWideAngleCamera, .external, .continuityCamera]
        } else {
            deviceTypes = [.builtInWideAngleCamera, .externalUnknown]
        }
        let discoverySession = AVCaptureDevice.DiscoverySession(deviceTypes: deviceTypes, mediaType: .video, position: .unspecified)
        return discoverySession.devices
    }
    
    static func getMicrophone() -> [AVCaptureDevice] {
        let deviceTypes: [AVCaptureDevice.DeviceType]
        if #available(macOS 14.0, *) {
            deviceTypes = [.microphone]
        } else {
            deviceTypes = [.builtInMicrophone, .externalUnknown]
        }
        let discoverySession = AVCaptureDevice.DiscoverySession(deviceTypes: deviceTypes, mediaType: .audio, position: .unspecified)
        return discoverySession.devices.filter({ !$0.localizedName.contains("CADefaultDeviceAggregate") })
    }
    
    /// Set once the system has been asked to list iPhones/iPads as capture devices.
    private static var screenCaptureDevicesAllowed = false

    /// Asks the system to list connected iPhones/iPads as capture devices. Done on first use
    /// instead of at launch, so an idle TinyRecorder leaves them alone (#7: video playback in
    /// other apps paused now and then while TinyRecorder was open). The devices then show up
    /// a moment later, announced by AVCaptureDeviceWasConnectedNotification.
    static func allowScreenCaptureDevices() {
        if screenCaptureDevicesAllowed { return }
        screenCaptureDevicesAllowed = true
        var allow: UInt32 = 1
        var prop = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyAllowScreenCaptureDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        CMIOObjectSetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &prop, 0, nil, UInt32(MemoryLayout<UInt32>.size), &allow)
    }

    static func getiDevice() -> [AVCaptureDevice] {
        allowScreenCaptureDevices()
        // `.externalUnknown` is deprecated since macOS 14 in favour of `.external`; query both
        // so connected iPhones/iPads are found whichever type the running macOS reports.
        var types: [AVCaptureDevice.DeviceType] = [.externalUnknown]
        if #available(macOS 14.0, *) { types.insert(.external, at: 0) }
        let discoverySession = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .muxed, position: .unspecified)
        return discoverySession.devices
    }

    /// Runs `granted` on the main thread once camera access is available. Asks first when the
    /// user hasn't decided yet, so a recording never starts while the system prompt is still
    /// open (which used to record black frames); shows the Open Settings alert when denied.
    /// `denied` runs (on any thread) when access isn't granted.
    static func withCameraAccess(denied: (() -> Void)? = nil, _ granted: @escaping () -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            DispatchQueue.main.async(execute: granted)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                if ok { DispatchQueue.main.async(execute: granted) } else { denied?() }
            }
        default:
            requestCameraPermission()
            denied?()
        }
    }
    
    static func getCurrentMic() -> AVCaptureDevice? {
        let deviceName = ud.string(forKey: "micDevice")
        return getMicrophone().first(where: { $0.localizedName == deviceName })
    }
    
    /*static func getChannelCount() -> Int? {
        if let device = getCurrentMic() {
            if let channels = device.formats.first?.formatDescription.audioChannelLayout?.numberOfChannels {
                return channels
            }
            
            let activeFormat = device.activeFormat
            let description = activeFormat.formatDescription
            if let audioStreamBasicDescription = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee {
                let channelCount = audioStreamBasicDescription.mChannelsPerFrame
                return max(2, Int(channelCount))
            }
        }
        return getDefaultChannelCount()
    }
    
    static func getDefaultChannelCount() -> Int? {
        var deviceID = AudioObjectID(0)
        var propertySize = UInt32(MemoryLayout.size(ofValue: deviceID))
        
        // 获取默认音频输入设备
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &propertySize,
            &deviceID
        )
        
        guard status == noErr else {
            print("Failed to get default audio input device")
            return nil
        }
        
        // 获取通道数
        address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        
        // 查询流配置信息
        var streamConfig: UnsafeMutableAudioBufferListPointer?
        propertySize = 0
        
        // 先获取属性大小
        let sizeStatus = AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &propertySize)
        guard sizeStatus == noErr else {
            print("Failed to get size for stream configuration")
            return nil
        }
        
        // 分配内存以存储音频流配置
        let bufferList = UnsafeMutablePointer<AudioBufferList>.allocate(capacity: Int(propertySize))
        defer { bufferList.deallocate() }
        
        let configStatus = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &propertySize, bufferList)
        guard configStatus == noErr else {
            print("Failed to get stream configuration")
            return nil
        }
        
        streamConfig = UnsafeMutableAudioBufferListPointer(bufferList)
        
        // 计算通道总数
        var totalChannels = 0
        for buffer in streamConfig! {
            totalChannels += Int(buffer.mNumberChannels)
        }
        return max(2, totalChannels)
    }*/
    
    static func getSampleRate() -> Int? {
        if let device = getCurrentMic() {
            let activeFormat = device.activeFormat
            let description = activeFormat.formatDescription
            
            if let audioStreamBasicDescription = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee {
                let sampleRate = audioStreamBasicDescription.mSampleRate
                if sampleRate.isFinite && sampleRate > 0 {
                    return Int(sampleRate)
                }
            }
        }
        return getDefaultSampleRate()
    }
    
    static func getDefaultSampleRate() -> Int? {
        var deviceID = AudioObjectID(0)
        var propertySize = UInt32(MemoryLayout.size(ofValue: deviceID))
        
        // 获取默认音频输入设备
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &propertySize,
            &deviceID
        )
        
        guard status == noErr else {
            print("Failed to get default audio input device")
            return nil
        }
        
        // 获取采样率
        var sampleRate: Double = 0
        propertySize = UInt32(MemoryLayout.size(ofValue: sampleRate))
        
        address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        
        let sampleRateStatus = AudioObjectGetPropertyData(
            deviceID,
            &address,
            0,
            nil,
            &propertySize,
            &sampleRate
        )
        
        guard sampleRateStatus == noErr, sampleRate.isFinite, sampleRate > 0 else {
            print("Failed to get sample rate for the default input device")
            return nil
        }
        
        return Int(sampleRate)
    }
    
    static func adjustTime(sample: CMSampleBuffer, by offset: CMTime) -> CMSampleBuffer? {
        guard CMSampleBufferGetFormatDescription(sample) != nil else { return nil }
        
        // 先查询实际的 timing 条目数（音频 buffer 通常只有 1 条，而不是每个采样一条）
        var entryCount: CMItemCount = 0
        guard CMSampleBufferGetSampleTimingInfoArray(sample, entryCount: 0, arrayToFill: nil, entriesNeededOut: &entryCount) == noErr,
              entryCount > 0 else { return nil }
        var timingInfo = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: entryCount)
        guard CMSampleBufferGetSampleTimingInfoArray(sample, entryCount: entryCount, arrayToFill: &timingInfo, entriesNeededOut: &entryCount) == noErr else { return nil }
        
        for i in 0..<timingInfo.count {
            timingInfo[i].decodeTimeStamp = CMTimeSubtract(timingInfo[i].decodeTimeStamp, offset)
            timingInfo[i].presentationTimeStamp = CMTimeSubtract(timingInfo[i].presentationTimeStamp, offset)
        }
        
        var outSampleBuffer: CMSampleBuffer?
        guard CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: sample, sampleTimingEntryCount: timingInfo.count, sampleTimingArray: &timingInfo, sampleBufferOut: &outSampleBuffer) == noErr else { return nil }
        
        return outSampleBuffer
    }
    
    /// Checks whether the output volume has enough free space to write a remuxed copy
    /// alongside the source recording plus a safety buffer.
    private static func hasSpaceToMix(at path: String) -> Bool {
        guard let size = DiskSpace.fileSize(at: path),
              let free = DiskSpace.availableBytes(at: path) else { return true }
        return free > size + DiskSpace.stopThreshold
    }

    /// Creates a zero-filled copy of a linear PCM `CMSampleBuffer`, preserving its exact
    /// format description, sample count, sample sizes, and presentation/decode timestamps.
    static func makeSilentSampleBuffer(matching sample: CMSampleBuffer) -> CMSampleBuffer? {
        guard let formatDesc = CMSampleBufferGetFormatDescription(sample),
              let srcBlock = CMSampleBufferGetDataBuffer(sample) else { return nil }
        let length = CMBlockBufferGetDataLength(srcBlock)
        guard length > 0 else { return nil }
        let sampleCount = CMSampleBufferGetNumSamples(sample)
        guard sampleCount > 0 else { return nil }

        var timingCount: CMItemCount = 0
        guard CMSampleBufferGetSampleTimingInfoArray(sample, entryCount: 0, arrayToFill: nil, entriesNeededOut: &timingCount) == noErr,
              timingCount > 0 else { return nil }
        var timingInfo = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: timingCount)
        guard CMSampleBufferGetSampleTimingInfoArray(sample, entryCount: timingCount, arrayToFill: &timingInfo, entriesNeededOut: &timingCount) == noErr else { return nil }

        var sizeCount: CMItemCount = 0
        let sizeStatus = CMSampleBufferGetSampleSizeArray(sample, entryCount: 0, arrayToFill: nil, entriesNeededOut: &sizeCount)
        var sampleSizes = [Int]()
        if sizeStatus == noErr && sizeCount > 0 {
            sampleSizes = [Int](repeating: 0, count: sizeCount)
            guard CMSampleBufferGetSampleSizeArray(sample, entryCount: sizeCount, arrayToFill: &sampleSizes, entriesNeededOut: &sizeCount) == noErr else { return nil }
        }

        var zeroBlock: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: length,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: length,
            flags: kCMBlockBufferAssureMemoryNowFlag,
            blockBufferOut: &zeroBlock
        ) == kCMBlockBufferNoErr, let zeroBlock = zeroBlock else { return nil }

        guard CMBlockBufferFillDataBytes(with: 0, blockBuffer: zeroBlock, offsetIntoDestination: 0, dataLength: length) == kCMBlockBufferNoErr else { return nil }

        var silentSample: CMSampleBuffer?
        let status: OSStatus
        if sampleSizes.isEmpty {
            status = CMSampleBufferCreateReady(
                allocator: kCFAllocatorDefault,
                dataBuffer: zeroBlock,
                formatDescription: formatDesc,
                sampleCount: sampleCount,
                sampleTimingEntryCount: timingInfo.count,
                sampleTimingArray: timingInfo,
                sampleSizeEntryCount: 0,
                sampleSizeArray: nil,
                sampleBufferOut: &silentSample
            )
        } else {
            status = CMSampleBufferCreateReady(
                allocator: kCFAllocatorDefault,
                dataBuffer: zeroBlock,
                formatDescription: formatDesc,
                sampleCount: sampleCount,
                sampleTimingEntryCount: timingInfo.count,
                sampleTimingArray: timingInfo,
                sampleSizeEntryCount: sampleSizes.count,
                sampleSizeArray: sampleSizes,
                sampleBufferOut: &silentSample
            )
        }
        guard status == noErr else { return nil }
        return silentSample
    }

    static func showNotification(title: String, body: String, id: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = UNNotificationSound.default
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error { print("Notification failed to send：\(error.localizedDescription)") }
        }
    }
    
    static func mixAudioTracks(videoURL: URL, quiet: Bool = false, completion: @escaping (Result<URL, Error>) -> Void) {
        let asset = AVAsset(url: videoURL)
        let audioOutputURL = videoURL.deletingPathExtension()
        let outputURL = finalOutputURL(fromStagingURL: videoURL)
        let audioOnlyComposition = AVMutableComposition()
        
        let fileEnding = videoURL.pathExtension.lowercased()
        let fileType: AVFileType = (fileEnding == VideoFormat.mov.rawValue) ? .mov : .mp4
        
        let audioTracks = asset.tracks(withMediaType: .audio)
        guard audioTracks.count > 1 else {
            // 只有一条（或没有）音轨，无需混音：直接把中间文件改回正常文件名
            completion(.success(recoverUnmixedRecording(videoURL: videoURL)))
            return
        }
        // Only show "Still Processing" if mixing takes longer than 1.5s, and dismiss it
        // immediately once mixing finishes so short clips never get a stale late banner.
        let processingNotifID = "quickrecorder.processing.\(UUID().uuidString)"
        let processingWorkItem = DispatchWorkItem {
            showNotification(title: "Still Processing".local, body: "Mixing audio track...".local, id: processingNotifID)
        }
        if !quiet {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: processingWorkItem)
        }
        let finishMix: (Result<URL, Error>) -> Void = { result in
            processingWorkItem.cancel()
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [processingNotifID])
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [processingNotifID])
            completion(result)
        }
        
        var compositionAudioTracks = [AVMutableCompositionTrack]()
        for audioTrack in audioTracks {
            let start = CMTimeCompare(audioTrack.timeRange.start, .zero) > 0 ? audioTrack.timeRange.start : .zero
            let end = CMTimeMinimum(asset.duration, CMTimeRangeGetEnd(audioTrack.timeRange))
            let dur = CMTimeSubtract(end, start)
            guard start.isNumeric, dur.isNumeric, CMTimeCompare(dur, .zero) > 0 else { continue }
            if let compositionAudioTrack = audioOnlyComposition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                do {
                    try compositionAudioTrack.insertTimeRange(CMTimeRange(start: start, duration: dur), of: audioTrack, at: start)
                    compositionAudioTracks.append(compositionAudioTrack)
                } catch {
                    finishMix(.failure(NSError(domain: "AudioTrackInsertionError", code: -1, userInfo: [NSLocalizedDescriptionKey: String(format: "Failed to insert audio track: %@".local, error.localizedDescription)])))
                    return
                }
            }
        }
        guard compositionAudioTracks.count > 1 else {
            finishMix(.success(recoverUnmixedRecording(videoURL: videoURL)))
            return
        }
        
        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = compositionAudioTracks.map { track in
            let parameters = AVMutableAudioMixInputParameters(track: track)
            parameters.trackID = track.trackID
            return parameters
        }
        
        if fd.fileExists(atPath: audioOutputURL.path) { try? fd.removeItem(at: audioOutputURL) }
        guard let audioExportSession = AVAssetExportSession(asset: audioOnlyComposition, presetName: AVAssetExportPresetHighestQuality) else {
            finishMix(.failure(NSError(domain: "AudioExportSessionError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to create audio export session.".local])))
            return
        }
        audioExportSession.outputURL = audioOutputURL
        audioExportSession.outputFileType = fileType
        audioExportSession.audioMix = audioMix
        
        audioExportSession.exportAsynchronously {
            switch audioExportSession.status {
            case .completed:
                let audioAsset = AVAsset(url: audioOutputURL)
                let composition = AVMutableComposition()
                
                guard let videoTrack = asset.tracks(withMediaType: .video).first,
                      let compositionVideoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
                    try? fd.removeItem(atPath: audioOutputURL.path)
                    finishMix(.failure(NSError(domain: "VideoTrackError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to get video track.".local])))
                    return
                }
                
                let videoStart = CMTimeCompare(videoTrack.timeRange.start, .zero) > 0 ? videoTrack.timeRange.start : .zero
                let videoEnd = CMTimeMinimum(asset.duration, CMTimeRangeGetEnd(videoTrack.timeRange))
                let videoDur = CMTimeSubtract(videoEnd, videoStart)
                guard videoStart.isNumeric, videoDur.isNumeric, CMTimeCompare(videoDur, .zero) > 0 else {
                    try? fd.removeItem(atPath: audioOutputURL.path)
                    finishMix(.failure(NSError(domain: "VideoTrackError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to get video track.".local])))
                    return
                }
                do {
                    try compositionVideoTrack.insertTimeRange(CMTimeRange(start: videoStart, duration: videoDur), of: videoTrack, at: videoStart)
                } catch {
                    try? fd.removeItem(atPath: audioOutputURL.path)
                    finishMix(.failure(NSError(domain: "VideoTrackInsertionError", code: -1, userInfo: [NSLocalizedDescriptionKey: String(format: "Failed to insert video track: %@".local, error.localizedDescription)])))
                    return
                }
                
                let mixedAudioTracks = audioAsset.tracks(withMediaType: .audio)
                guard !mixedAudioTracks.isEmpty else {
                    try? fd.removeItem(atPath: audioOutputURL.path)
                    finishMix(.failure(NSError(domain: "AudioTrackError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Not enough audio tracks found.".local])))
                    return
                }
                
                for audioTrack in mixedAudioTracks {
                    let start = CMTimeCompare(audioTrack.timeRange.start, .zero) > 0 ? audioTrack.timeRange.start : .zero
                    let end = CMTimeMinimum(asset.duration, CMTimeRangeGetEnd(audioTrack.timeRange))
                    let audioDur = CMTimeSubtract(end, start)
                    guard start.isNumeric, audioDur.isNumeric, CMTimeCompare(audioDur, .zero) > 0 else { continue }
                    if let compositionAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                        do {
                            try compositionAudioTrack.insertTimeRange(CMTimeRange(start: start, duration: audioDur), of: audioTrack, at: start)
                        } catch {
                            try? fd.removeItem(atPath: audioOutputURL.path)
                            finishMix(.failure(NSError(domain: "AudioTrackInsertionError", code: -1, userInfo: [NSLocalizedDescriptionKey: String(format: "Failed to insert audio track: %@".local, error.localizedDescription)])))
                            return
                        }
                    }
                }
                
                if fd.fileExists(atPath: outputURL.path) { try? fd.removeItem(at: outputURL) }
                guard let exportSession = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough) else {
                    try? fd.removeItem(atPath: audioOutputURL.path)
                    finishMix(.failure(NSError(domain: "ExportSessionError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to create export session.".local])))
                    return
                }
                
                exportSession.outputURL = outputURL
                exportSession.outputFileType = fileType
                exportSession.metadata = recordingMetadata()
                
                exportSession.exportAsynchronously {
                    switch exportSession.status {
                    case .completed:
                        try? fd.removeItem(at: videoURL)
                        try? fd.removeItem(atPath: audioOutputURL.path)
                        finishMix(.success(outputURL))
                    case .failed:
                        try? fd.removeItem(atPath: audioOutputURL.path)
                        finishMix(.failure(exportSession.error ?? NSError(domain: "ExportError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Export failed for an unknown reason.".local])))
                    case .cancelled:
                        try? fd.removeItem(atPath: audioOutputURL.path)
                        finishMix(.failure(NSError(domain: "ExportCancelled", code: -1, userInfo: [NSLocalizedDescriptionKey: "Export was cancelled.".local])))
                    default:
                        try? fd.removeItem(atPath: audioOutputURL.path)
                        finishMix(.failure(exportSession.error ?? NSError(domain: "ExportError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Export finished with unexpected status.".local])))
                    }
                }
            case .failed:
                try? fd.removeItem(atPath: audioOutputURL.path)
                finishMix(.failure(audioExportSession.error ?? NSError(domain: "ExportError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Export failed for an unknown reason.".local])))
            case .cancelled:
                try? fd.removeItem(atPath: audioOutputURL.path)
                finishMix(.failure(NSError(domain: "ExportCancelled", code: -1, userInfo: [NSLocalizedDescriptionKey: "Export was cancelled.".local])))
            default:
                try? fd.removeItem(atPath: audioOutputURL.path)
                finishMix(.failure(audioExportSession.error ?? NSError(domain: "ExportError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Export finished with unexpected status.".local])))
            }
        }
    }
}

/// Asynchronous post-recording automation hook: optionally invokes a macOS Shortcut
/// (`/usr/bin/shortcuts run -i <file> -- <name>`) or an executable user script (`script <file>`)
/// after a non-quiet recording finishes saving. Never blocks the UI or affects the saved file.
enum PostRecordAction {
    private static let queue = DispatchQueue(label: "com.33to9.TinyRecorder.postRecord", qos: .utility, attributes: .concurrent)
    private static let concurrencyLimit = DispatchSemaphore(value: 4)

    /// Returns true only for regular executable files (never directories, `.app` bundles, or
    /// symlinks resolving to directories, where POSIX `access(X_OK)` returns true for search bit).
    static func isValidScript(at path: String) -> Bool {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        var isDir: ObjCBool = false
        return fd.fileExists(atPath: trimmed, isDirectory: &isDir) && !isDir.boolValue && fd.isExecutableFile(atPath: trimmed)
    }

    static func listShortcuts(completion: @escaping ([String]) -> Void) {
        queue.async {
            guard isValidScript(at: "/usr/bin/shortcuts") else {
                DispatchQueue.main.async { completion([]) }
                return
            }
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            task.arguments = ["list"]
            task.standardInput = FileHandle.nullDevice
            task.standardError = FileHandle.nullDevice
            let outPipe = Pipe()
            task.standardOutput = outPipe
            defer { outPipe.fileHandleForReading.closeFile() }
            do {
                try task.run()
            } catch {
                DispatchQueue.main.async { completion([]) }
                return
            }
            let data = outPipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            guard task.terminationStatus == 0 else {
                DispatchQueue.main.async { completion([]) }
                return
            }
            let unique = Set(
                String(decoding: data, as: UTF8.self)
                    .components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            )
            let names = unique.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            DispatchQueue.main.async { completion(names) }
        }
    }

    static func runIfConfigured(for url: URL, type: StreamType?) {
        let mode = ud.string(forKey: postRecordActionKey) ?? "none"
        guard mode == "shortcut" || mode == "script" else { return }
        let shortcutName = (ud.string(forKey: postRecordShortcutKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let scriptPath = (ud.string(forKey: postRecordScriptKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let typeLabel = type.map { String(describing: $0) } ?? "unknown"

        queue.async {
            concurrencyLimit.wait()
            defer { concurrencyLimit.signal() }

            let task = Process()
            task.standardInput = FileHandle.nullDevice
            task.standardOutput = FileHandle.nullDevice
            let errPipe = Pipe()
            task.standardError = errPipe
            let errHandle = errPipe.fileHandleForReading

            if mode == "shortcut" {
                guard !shortcutName.isEmpty else {
                    try? errHandle.close()
                    return
                }
                guard isValidScript(at: "/usr/bin/shortcuts") else {
                    try? errHandle.close()
                    Analytics.postRecordAction(mode: mode, result: "missing")
                    SCContext.showNotification(
                        title: "Post-Recording Action Failed".local,
                        body: "The macOS Shortcuts command-line tool is unavailable.".local,
                        id: "quickrecorder.postaction.error"
                    )
                    return
                }
                task.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
                task.arguments = ["run", "-i", url.path, "--", shortcutName]
            } else {
                guard !scriptPath.isEmpty else {
                    try? errHandle.close()
                    return
                }
                guard isValidScript(at: scriptPath) else {
                    try? errHandle.close()
                    Analytics.postRecordAction(mode: mode, result: "missing")
                    SCContext.showNotification(
                        title: "Post-Recording Action Failed".local,
                        body: "The selected script is missing or not executable.".local,
                        id: "quickrecorder.postaction.error"
                    )
                    return
                }
                task.executableURL = URL(fileURLWithPath: scriptPath)
                task.arguments = [url.path]
                task.currentDirectoryURL = url.deletingLastPathComponent()
                var env = ProcessInfo.processInfo.environment
                let basePath = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
                let extras = ["/opt/homebrew/bin", "/usr/local/bin"].filter { !basePath.split(separator: ":").contains(Substring($0)) }
                env["PATH"] = extras.isEmpty ? basePath : (basePath + ":" + extras.joined(separator: ":"))
                env["TINYRECORDER_FILE"] = url.path
                env["TINYRECORDER_TYPE"] = typeLabel
                task.environment = env
            }

            // Read stderr non-blockingly via DispatchSource + POSIX read so closing the FD only
            // happens inside setCancelHandler (never racing with availableData / EBADF exceptions).
            let errLock = NSLock()
            var capturedErr = Data()
            let readQueue = DispatchQueue(label: "com.33to9.TinyRecorder.postRecord.stderr", qos: .utility)
            let readFD = errHandle.fileDescriptor
            let flags = fcntl(readFD, F_GETFL)
            if flags >= 0 { _ = fcntl(readFD, F_SETFL, flags | O_NONBLOCK) }
            let eofGroup = DispatchGroup()
            eofGroup.enter()
            let readSource = DispatchSource.makeReadSource(fileDescriptor: readFD, queue: readQueue)
            readSource.setEventHandler {
                var buf = [UInt8](repeating: 0, count: 1024)
                while true {
                    let n = Darwin.read(readFD, &buf, buf.count)
                    if n > 0 {
                        errLock.lock()
                        if capturedErr.count < 4096 {
                            capturedErr.append(contentsOf: buf[0..<min(n, 4096 - capturedErr.count)])
                        }
                        errLock.unlock()
                    } else if n == 0 {
                        readSource.cancel()
                        break
                    } else {
                        if errno == EINTR { continue }
                        if errno != EAGAIN { readSource.cancel() }
                        break
                    }
                }
            }
            readSource.setCancelHandler {
                try? errHandle.close()
                eofGroup.leave()
            }
            readSource.resume()

            do {
                try task.run()
            } catch {
                try? errPipe.fileHandleForWriting.close()
                readSource.cancel()
                _ = eofGroup.wait(timeout: .now() + 0.5)
                Analytics.postRecordAction(mode: mode, result: "failed")
                SCContext.showNotification(
                    title: "Post-Recording Action Failed".local,
                    body: error.localizedDescription,
                    id: "quickrecorder.postaction.error"
                )
                return
            }

            // Close the parent's write end so EOF arrives promptly when the direct child exits;
            // wait briefly after waitUntilExit() so buffered stderr from fast-exiting failures is
            // drained without hanging forever on detached grandchild processes.
            try? errPipe.fileHandleForWriting.close()
            task.waitUntilExit()
            if eofGroup.wait(timeout: .now() + 0.25) == .timedOut {
                readSource.cancel()
                _ = eofGroup.wait(timeout: .now() + 0.25)
            }
            errLock.lock()
            let errData = capturedErr
            errLock.unlock()

            if task.terminationStatus != 0 {
                Analytics.postRecordAction(mode: mode, result: "failed")
                let firstLine = String(decoding: errData, as: UTF8.self)
                    .components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .first(where: { !$0.isEmpty })
                let detail = firstLine.map { String($0.prefix(180)) }
                    ?? String(format: "Exit code %d".local, task.terminationStatus)
                SCContext.showNotification(
                    title: "Post-Recording Action Failed".local,
                    body: detail,
                    id: "quickrecorder.postaction.error"
                )
            } else {
                Analytics.postRecordAction(mode: mode, result: "ok")
            }
        }
    }
}