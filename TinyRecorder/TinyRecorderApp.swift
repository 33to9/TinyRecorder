//
//  TinyRecorderApp.swift
//  TinyRecorder
//
//  Created by apple on 2024/4/16.
//

import AppKit
import SwiftUI
import AVFAudio
import AVFoundation
import ScreenCaptureKit
import UserNotifications
import KeyboardShortcuts
import ServiceManagement
import CoreMediaIO
import Sparkle
import VideoToolbox

let isMacOS12 = ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 12
let isMacOS14 = ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 14
let isMacOS15 = ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 15
var scPerm = false
let fd = FileManager.default
// Show the menu bar icon by default (new-user friendly).
// Users can still turn it off in Settings at any time.
let ud: UserDefaults = {
    let defaults = UserDefaults.standard
    defaults.register(defaults: ["showMenubar": true])
    return defaults
}()
var statusBarItem: NSStatusItem!
var mouseMonitor: Any?
var keyMonitor: Any?
/// Global monitor that follows the pointer across displays while the area selector is shown.
/// Kept separate from `mouseMonitor` (mouse highlight / magnifier during recording).
var areaSelectorScreenMonitor: Any?
/// True while the area selector is being moved to another display. Window-close handlers
/// of the old "Start Recording" panel check it so they don't tear down the new selector.
var isSwitchingAreaSelectorScreen = false
/// The display the area selector is on; the screen monitor moves the selector when the
/// pointer's display differs from it.
var areaSelectorDisplay: SCDisplay?
var hideMousePointer = false
var hideScreenMagnifier = false
let updateTimer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
let mousePointer = NSWindow(contentRect: NSRect(x: -70, y: -70, width: 70, height: 70), styleMask: [.borderless], backing: .buffered, defer: false)
let screenMagnifier = NSWindow(contentRect: NSRect(x: -402, y: -402, width: 402, height: 348), styleMask: [.borderless], backing: .buffered, defer: false)
let camWindow = NSPanel(contentRect: NSRect(x: 200, y: 200, width: 200, height: 200), styleMask: [.fullSizeContentView, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
let deviceWindow = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 200, height: 200), styleMask: [.fullSizeContentView, .resizable], backing: .buffered, defer: false)
let controlPanel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: [.fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
let countdownPanel = AppDelegate.CountdownPanel(contentRect: NSRect(x: 0, y: 0, width: 120, height: 120), styleMask: [.fullSizeContentView], backing: .buffered, defer: false)
let previewWindow = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 292, height: 210), styleMask: [.fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
var updaterController: SPUStandardUpdaterController!

@main
struct TinyRecorderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    //private let updaterController: SPUStandardUpdaterController
        
    init() {
        // Start the updater in finishSingleInstanceLaunch() so a duplicate instance never runs
        // a background update check while the primary instance is recording.
        updaterController = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: SparkleUpdaterDelegate.shared,
            userDriverDelegate: SparkleUpdaterDelegate.shared
        )
        Analytics.start()
    }
    
    var body: some Scene {
        Settings {
            SettingsView()
                .background(
                    WindowAccessor(
                        onWindowOpen: { w in
                            if let w = w {
                                //w.level = .floating
                                w.titlebarSeparatorStyle = .none
                                if #unavailable(macOS 13) {
                                    // Legacy NavigationView on macOS 12: pin the sidebar width
                                    // through the underlying NSSplitViewController.
                                    if let nsSplitView = findNSSplitVIew(view: w.contentView),
                                       let controller = nsSplitView.delegate as? NSSplitViewController {
                                        controller.splitViewItems.first?.canCollapse = false
                                        controller.splitViewItems.first?.minimumThickness = 180
                                        controller.splitViewItems.first?.maximumThickness = 180
                                    }
                                }
                                w.orderFront(nil)
                                AppDelegate.shared.refreshRecordingMenu()
                            }
                        })
                )
        }
        .handlesExternalEvents(matching: [])
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .help) {}
            CommandGroup(after: .appInfo) {
                CheckForUpdatesView(updater: updaterController.updater)
                Button("Install Command-Line Tool…") { CommandLineTool.install() }
            }
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation, UNUserNotificationCenterDelegate, SCStreamDelegate, SCStreamOutput, AVCaptureVideoDataOutputSampleBufferDelegate  {
    private static var _shared: AppDelegate?
    static var shared: AppDelegate {
        if let existing = _shared { return existing }
        let fallback = AppDelegate()
        _shared = fallback
        return fallback
    }
    private var recordingMainMenuItem: NSMenuItem?
    private var recordingSubmenu: NSMenu?
    private var recordingPauseMenuItem: NSMenuItem?
    private var recordingMicMenuItem: NSMenuItem?
    private var recordingControllerMenuItem: NSMenuItem?
    private var helpMainMenuItem: NSMenuItem?
    private var singleInstanceStarted = false
    private var isMagnifierCaptureInFlight = false
    private var pendingMagnifierEvent: NSEvent?
    private let magnifierQueue = DispatchQueue(label: "com.33to9.TinyRecorder.magnifier", qos: .userInteractive)
    private var mainPanel: EscPanel?
    private var mainPanelCloseObserver: NSObjectProtocol?
    private var openedDocumentOnLaunch = false
    private var qmaWindows: [URL: NSWindow] = [:]
    private var qmaWindowCloseObservers: [URL: NSObjectProtocol] = [:]
    private var pendingSchemeURLs: [URL] = []
    private var urlSchemeGeneration = 0
    private var urlSchemeStartInFlight = false
    var areaSelectionCopyToClipboard = false
    var areaSelectionQuiet = false
    var filter: SCContentFilter?
    var isResizing = false

    override init() {
        super.init()
        if AppDelegate._shared == nil {
            AppDelegate._shared = self
        }
    }
    
    @AppStorage("showOnDock")       var showOnDock: Bool = true
    @AppStorage("showMenubar")      var showMenubar: Bool = true
    @AppStorage("enableAEC")        var enableAEC: Bool = false
    @AppStorage("recordMic")        var recordMic: Bool = false
    @AppStorage("micDevice")        var micDevice: String = "default"
    @AppStorage("remuxAudio")       var remuxAudio: Bool = true
    @AppStorage("recordWinSound")   var recordWinSound: Bool = true
    @AppStorage("recordHDR")        var recordHDR: Bool = false
    @AppStorage("encoder")          var encoder: Encoder = .h264
    @AppStorage("highRes")          var highRes: Int = 2
    @AppStorage("AECLevel")         var AECLevel: String = "mid"
    @AppStorage("withAlpha")        var withAlpha: Bool = false
    @AppStorage("saveDirectory")    var saveDirectory: String?
    @AppStorage("countdown")        var countdown: Int = 0
    @AppStorage("poSafeDelay")      var poSafeDelay: Int = 1
    @AppStorage("highlightMouse")   var highlightMouse: Bool = false
    @AppStorage("includeMenuBar")   var includeMenuBar: Bool = true
    @AppStorage("hideDesktopFiles") var hideDesktopFiles: Bool = false
    @AppStorage("trimAfterRecord")  var trimAfterRecord: Bool = false
    @AppStorage("miniStatusBar")    var miniStatusBar: Bool = false
    @AppStorage("hideSelf")         var hideSelf: Bool = true
    @AppStorage("preventSleep")     var preventSleep: Bool = true
    @AppStorage("showPreview")      var showPreview: Bool = true
    @AppStorage("background")       var background: BackgroundType = .wallpaper
    @AppStorage("showMouse")        var showMouse: Bool = true
    @AppStorage("frameRate")        var frameRate: Int = 60
    @AppStorage("videoQuality")     var videoQuality: Double = 1.0
    @AppStorage("videoFormat")      var videoFormat: VideoFormat = .mp4
    @AppStorage("audioFormat")      var audioFormat: AudioFormat = .aac
    @AppStorage("audioQuality")     var audioQuality: AudioQuality = .high
    @AppStorage("pixelFormat")      var pixelFormat: PixFormat = .delault
    @AppStorage("hideCCenter")      var hideCCenter: Bool = false
    @AppStorage("hideNotifications") var hideNotifications: Bool = false
    
    func mousePointerReLocation(event: NSEvent) {
        if event.type == .scrollWheel { return }
        if !highlightMouse || hideMousePointer || SCContext.stream == nil || SCContext.streamType == .window {
            mousePointer.orderOut(nil)
            return
        }
        let mouseLocation = event.locationInWindow
        var windowFrame = mousePointer.frame
        windowFrame.origin = NSPoint(x: mouseLocation.x - windowFrame.width / 2, y: mouseLocation.y - windowFrame.height / 2)
        let pointerView = MousePointerView(event: event)
        if let host = mousePointer.contentView as? NSHostingView<MousePointerView> {
            host.rootView = pointerView
        } else {
            mousePointer.contentView = NSHostingView(rootView: pointerView)
        }
        mousePointer.setFrameOrigin(windowFrame.origin)
        mousePointer.orderFront(nil)
    }
    
    func screenMagnifierReLocation(event: NSEvent) {
        if !SCContext.isMagnifierEnabled || hideScreenMagnifier
            || SCContext.streamType == .window
            || SCContext.streamType == .windows
            || SCContext.streamType == .systemaudio {
            pendingMagnifierEvent = nil
            screenMagnifier.orderOut(nil)
            return
        }
        let mouseLocation = event.locationInWindow
        var windowFrame = screenMagnifier.frame
        windowFrame.origin = NSPoint(x: mouseLocation.x - windowFrame.width / 2, y: mouseLocation.y - windowFrame.height / 2)
        screenMagnifier.setFrameOrigin(windowFrame.origin)
        // Coalesce rapid pointer moves so only one screenshot capture runs at a time, while
        // remembering the latest event so the final pointer position is never left stale.
        if isMagnifierCaptureInFlight {
            pendingMagnifierEvent = event
            return
        }
        // Capture only the small area around the cursor (Cocoa global coordinates),
        // which also works across multiple displays.
        let rect = NSRect(x: mouseLocation.x - 67, y: mouseLocation.y - 58, width: 134, height: 116)
        if #available(macOS 14.0, *) {
            guard let display = SCContext.getSCDisplayWithMouse(), let nsScreen = display.nsScreen else { return }
            let idealRect = CGRect(
                x: rect.origin.x - nsScreen.frame.minX,
                y: nsScreen.frame.maxY - rect.maxY,
                width: rect.width,
                height: rect.height
            )
            let localRect = idealRect.intersection(CGRect(origin: .zero, size: nsScreen.frame.size))
            guard !localRect.isNull, localRect.width >= 2, localRect.height >= 2 else { return }
            let offset = CGSize(
                width: (localRect.midX - idealRect.midX) * 3,
                height: (localRect.midY - idealRect.midY) * 3
            )
            // Exclude the entire TinyRecorder app (including the magnifier window itself and
            // cursor highlight) so SCScreenshotManager never captures a recursive hall-of-mirrors.
            let excludedApps = SCContext.getSelf().map { [$0] } ?? []
            let filter = SCContentFilter(display: display, excludingApplications: excludedApps, exceptingWindows: [])
            let config = SCStreamConfiguration()
            config.sourceRect = localRect
            let scale = nsScreen.backingScaleFactor
            config.width = max(2, Int(localRect.width * scale))
            config.height = max(2, Int(localRect.height * scale))
            config.showsCursor = false
            config.captureResolution = .best
            isMagnifierCaptureInFlight = true
            SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) { [weak self] cgImage, _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isMagnifierCaptureInFlight = false
                    if SCContext.isMagnifierEnabled && !hideScreenMagnifier, let cgImage {
                        let image = NSImage(cgImage: cgImage, size: localRect.size)
                        let magnifierView = ScreenMagnifier(screenShot: image, offset: offset)
                        if let host = screenMagnifier.contentView as? NSHostingView<ScreenMagnifier> {
                            host.rootView = magnifierView
                        } else {
                            screenMagnifier.contentView = NSHostingView(rootView: magnifierView)
                        }
                        screenMagnifier.orderFront(nil)
                    }
                    if let next = self.pendingMagnifierEvent {
                        self.pendingMagnifierEvent = nil
                        self.screenMagnifierReLocation(event: next)
                    }
                }
            }
        } else {
            let primaryHeight = NSScreen.screens.first?.frame.height
            isMagnifierCaptureInFlight = true
            magnifierQueue.async { [weak self] in
                let croppedImage = NSImage.createScreenShot(cocoaRect: rect, primaryHeight: primaryHeight)
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isMagnifierCaptureInFlight = false
                    if SCContext.isMagnifierEnabled && !hideScreenMagnifier, let croppedImage {
                        let magnifierView = ScreenMagnifier(screenShot: croppedImage)
                        if let host = screenMagnifier.contentView as? NSHostingView<ScreenMagnifier> {
                            host.rootView = magnifierView
                        } else {
                            screenMagnifier.contentView = NSHostingView(rootView: magnifierView)
                        }
                        screenMagnifier.orderFront(nil)
                    }
                    if let next = self.pendingMagnifierEvent {
                        self.pendingMagnifierEvent = nil
                        self.screenMagnifierReLocation(event: next)
                    }
                }
            }
        }
    }
    
    func registerGlobalMouseMonitor() {
        let install = {
            if let monitor = mouseMonitor { NSEvent.removeMonitor(monitor); mouseMonitor = nil }
            mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.scrollWheel, .mouseMoved, .rightMouseUp, .rightMouseDown, .rightMouseDragged, .leftMouseUp,  .leftMouseDown, .leftMouseDragged, .otherMouseUp, .otherMouseDown, .otherMouseDragged]) { event in
                self.mousePointerReLocation(event: event)
                self.screenMagnifierReLocation(event: event)
            }
        }
        if Thread.isMainThread { install() } else { DispatchQueue.main.async(execute: install) }
    }
        
    func stopGlobalMouseMonitor() {
        let remove = {
            self.pendingMagnifierEvent = nil
            mousePointer.orderOut(nil)
            screenMagnifier.orderOut(nil)
            if let monitor = mouseMonitor { NSEvent.removeMonitor(monitor); mouseMonitor = nil }
        }
        if Thread.isMainThread { remove() } else { DispatchQueue.main.async(execute: remove) }
    }
    
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Stop here instead of only in applicationWillTerminate: with "Record Microphone to Main
        // Track" the audio is mixed asynchronously after stopping, and exiting before it ends
        // leaves the temporary "X.mp4.mp4.mp4" file behind. Wait for the mix (at most 60 s).
        Analytics.appWillQuit(countdownVisible: countdownPanel.isVisible)
        stopActiveRecording(reason: "appQuit")
        guard SCContext.pendingMixes > 0 else { return .terminateNow }
        var replied = false
        let reply = {
            guard !replied else { return }
            replied = true
            sender.reply(toApplicationShouldTerminate: true)
        }
        SCContext.onMixesFinished = reply
        DispatchQueue.main.asyncAfter(deadline: .now() + 60, execute: reply)
        return .terminateLater
    }

    func applicationWillTerminate(_ aNotification: Notification) {
        MicPreviewMonitor.shared.stopAll()
        stopActiveRecording(reason: "appQuit")
        Analytics.appWillTerminate()
    }
    
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if url.scheme?.lowercased() == "tinyrecorder" {
                if singleInstanceStarted {
                    handleSchemeURL(url)
                } else {
                    pendingSchemeURLs.append(url)
                }
                continue
            }
            guard url.isFileURL else { continue }
            openedDocumentOnLaunch = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.openedDocumentOnLaunch = false
            }
            if url.pathExtension.lowercased() == "qma" {
                openQmaPlayer(url: url)
                closeMainWindow()
                continue
            }
            openVideoTrimmer(url: url, random: true)
            closeMainWindow()
        }
    }

    /// Handles `tinyrecorder://` automation links (Raycast, Alfred, Shortcuts, Stream Deck).
    /// Gated behind an opt-in preference (`allowURLSchemeKey`, default off) so arbitrary web
    /// links can never silently trigger recordings.
    func handleSchemeURL(_ url: URL) {
        guard ud.bool(forKey: allowURLSchemeKey) else {
            SCContext.showNotification(
                title: "URL Scheme Automation Disabled".local,
                body: "Enable \"Allow URL Scheme Automation\" in Preferences → General to use tinyrecorder:// links.".local,
                id: "quickrecorder.urlscheme.disabled"
            )
            return
        }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let host = (components.host ?? "").lowercased()
        let pathParts = components.path.split(separator: "/").map { $0.lowercased() }
        let action = host.isEmpty ? (pathParts.first ?? "") : host
        let subtarget = host.isEmpty ? pathParts.dropFirst().first : pathParts.first

        var query: [String: String] = [:]
        for item in components.queryItems ?? [] {
            query[item.name.lowercased()] = item.value ?? "1"
        }
        let boolQuery: (String) -> Bool = { key in
            guard let raw = query[key]?.lowercased() else { return false }
            return raw.isEmpty || raw == "1" || raw == "true" || raw == "yes"
        }
        let wantCopy = boolQuery("copy")
        let wantQuiet = boolQuery("quiet")
        var displayNumber: Int? = nil
        if let rawDisplay = query["display"], !rawDisplay.isEmpty {
            guard let parsed = Int(rawDisplay), parsed >= 1 else { return }
            displayNumber = parsed
        }

        switch action {
        case "toggle", "toggle-copy":
            let copy = wantCopy || (action == "toggle-copy")
            if urlSchemeStartInFlight {
                urlSchemeGeneration += 1
                urlSchemeStartInFlight = false
                return
            }
            if SCContext.streamType != nil || countdownPanel.isVisible {
                if copy && SCContext.streamType != nil {
                    SCContext.recCopyToClipboard = true
                }
                dockStopRecording()
            } else {
                startSchemeScreenRecording(displayNumber: displayNumber, copy: copy, quiet: wantQuiet)
            }
        case "stop":
            if urlSchemeStartInFlight {
                urlSchemeGeneration += 1
                urlSchemeStartInFlight = false
            }
            if SCContext.streamType != nil || countdownPanel.isVisible {
                if wantCopy && SCContext.streamType != nil {
                    SCContext.recCopyToClipboard = true
                }
                dockStopRecording()
            }
        case "pause":
            if SCContext.stream != nil && !SCContext.isPaused {
                SCContext.pauseRecording()
            }
        case "resume":
            if SCContext.stream != nil && SCContext.isPaused {
                SCContext.pauseRecording()
            }
        case "pause-resume", "toggle-pause":
            if SCContext.stream != nil {
                SCContext.pauseRecording()
            }
        case "mute", "toggle-mic":
            SCContext.toggleMicrophoneMute()
        case "discard":
            if urlSchemeStartInFlight {
                urlSchemeGeneration += 1
                urlSchemeStartInFlight = false
            }
            discardActiveRecording()
        case "open-folder", "open-recordings":
            let dir = SCContext.resolvedSaveDirectory
            var isDir: ObjCBool = false
            if !fd.fileExists(atPath: dir, isDirectory: &isDir) {
                try? fd.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: nil)
                _ = fd.fileExists(atPath: dir, isDirectory: &isDir)
            }
            if isDir.boolValue {
                NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: dir)
            }
        case "record", "start":
            guard SCContext.streamType == nil && !countdownPanel.isVisible else { return }
            let target = subtarget ?? "screen"
            switch target {
            case "screen", "display":
                startSchemeScreenRecording(displayNumber: displayNumber, copy: wantCopy, quiet: wantQuiet)
            case "area":
                urlSchemeGeneration += 1
                urlSchemeStartInFlight = true
                let gen = urlSchemeGeneration
                withFreshScreenContent(onFailure: { _ in
                    if self.urlSchemeGeneration == gen { self.urlSchemeStartInFlight = false }
                }) {
                    guard self.urlSchemeGeneration == gen else { return }
                    self.urlSchemeStartInFlight = false
                    guard SCContext.streamType == nil && !countdownPanel.isVisible else { return }
                    closeAllWindow()
                    Analytics.recordingSource = "url"
                    AppDelegate.shared.startAreaSelection(copyToClipboard: wantCopy, quiet: wantQuiet)
                }
            case "window":
                urlSchemeGeneration += 1
                urlSchemeStartInFlight = false
                closeAllWindow()
                Analytics.recordingSource = "url"
                openPickerWindow(view: WinSelector(), title: "Window Selector".local)
                NSApp.activate(ignoringOtherApps: true)
            case "app", "application":
                urlSchemeGeneration += 1
                urlSchemeStartInFlight = false
                closeAllWindow()
                Analytics.recordingSource = "url"
                openPickerWindow(view: AppSelector(), title: "App Selector".local)
                NSApp.activate(ignoringOtherApps: true)
            case "audio", "system-audio":
                guard #available(macOS 13, *) else { return }
                startSchemeAudioRecording(copy: wantCopy, quiet: wantQuiet)
            default:
                break
            }
        default:
            break
        }
    }

    private func startSchemeScreenRecording(displayNumber: Int?, copy: Bool, quiet: Bool) {
        urlSchemeGeneration += 1
        urlSchemeStartInFlight = true
        let gen = urlSchemeGeneration
        Analytics.recordingSource = "url"
        let requestID = Analytics.recordingRequested(.screen)
        withFreshScreenContent(onFailure: { step in
            if self.urlSchemeGeneration == gen { self.urlSchemeStartInFlight = false }
            Analytics.startFailed(step: step, type: .screen, error: SCContext.lastContentError, id: requestID)
        }) {
            guard self.urlSchemeGeneration == gen else {
                Analytics.recordingCancelled(step: "starting", reason: "superseded", id: requestID)
                return
            }
            self.urlSchemeStartInFlight = false
            guard requestID == Analytics.pendingRequestID else { return }
            if SCContext.streamType != nil || countdownPanel.isVisible {
                Analytics.recordingCancelled(step: "starting", reason: "superseded", id: requestID)
                return
            }
            let targetDisplay: SCDisplay?
            if let displayNumber {
                targetDisplay = ScriptTargets.display(displayNumber)
            } else {
                let savedID = ud.integer(forKey: lastDisplayIDKey)
                let saved = savedID > 0
                    ? SCContext.availableContent?.displays.first(where: { Int($0.displayID) == savedID })
                    : nil
                targetDisplay = saved ?? SCContext.getSCDisplayWithMouse()
            }
            guard let display = targetDisplay else {
                Analytics.startFailed(step: "content", type: .screen, reason: "targetUnavailable", id: requestID)
                return
            }
            closeAllWindow()
            AppDelegate.shared.createCountdownPanel(screen: display, seconds: quiet ? 0 : nil) {
                SCContext.autoStop = 0
                SCContext.nextQuiet = quiet
                SCContext.nextCopyToClipboard = copy
                AppDelegate.shared.prepRecord(type: "display", screens: display, windows: nil, applications: nil)
            }
        }
    }

    @available(macOS 13, *)
    private func startSchemeAudioRecording(copy: Bool, quiet: Bool) {
        urlSchemeGeneration += 1
        urlSchemeStartInFlight = true
        let gen = urlSchemeGeneration
        Analytics.recordingSource = "url"
        let requestID = Analytics.recordingRequested(.systemaudio)
        withFreshScreenContent(onFailure: { step in
            if self.urlSchemeGeneration == gen { self.urlSchemeStartInFlight = false }
            Analytics.startFailed(step: step, type: .systemaudio, error: SCContext.lastContentError, id: requestID)
        }) {
            guard self.urlSchemeGeneration == gen else {
                Analytics.recordingCancelled(step: "starting", reason: "superseded", id: requestID)
                return
            }
            self.urlSchemeStartInFlight = false
            guard requestID == Analytics.pendingRequestID else { return }
            if SCContext.streamType != nil || countdownPanel.isVisible {
                Analytics.recordingCancelled(step: "starting", reason: "superseded", id: requestID)
                return
            }
            guard let display = SCContext.getSCDisplayWithMouse() else {
                Analytics.startFailed(step: "content", type: .systemaudio, reason: "targetUnavailable", id: requestID)
                return
            }
            closeAllWindow()
            AppDelegate.shared.createCountdownPanel(screen: display, seconds: quiet ? 0 : nil) {
                SCContext.autoStop = 0
                SCContext.nextQuiet = quiet
                SCContext.nextCopyToClipboard = copy
                AppDelegate.shared.prepRecord(type: "audio", screens: display, windows: nil, applications: nil)
            }
        }
    }

    @discardableResult
    func openVideoTrimmer(url: URL, random: Bool = false, fromAutoTrim: Bool = false, recordingType: StreamType? = nil, copyToClipboardOverride: Bool = false) -> Bool {
        let stdURL = url.standardizedFileURL
        if SCContext.trimingList.contains(stdURL) {
            if let existing = NSApp.windows.first(where: {
                ($0.isVisible || $0.isMiniaturized) && $0.representedURL?.standardizedFileURL == stdURL
            }) ?? NSApp.windows.first(where: {
                ($0.isVisible || $0.isMiniaturized) && $0.representedURL == nil && $0.title == stdURL.lastPathComponent
            }) {
                if existing.isMiniaturized { existing.deminiaturize(nil) }
                existing.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            }
            return false
        }
        SCContext.trimingList.append(stdURL)
        createNewWindow(
            view: VideoTrimmerView(
                videoURL: stdURL,
                fromAutoTrim: fromAutoTrim,
                recordingType: recordingType,
                copyToClipboardOverride: copyToClipboardOverride
            ),
            title: stdURL.lastPathComponent,
            random: random,
            only: false
        )
        return true
    }

    func openQmaPlayer(url: URL) {
        let targetURL = url.standardizedFileURL
        if let existing = qmaWindows[targetURL], existing.isVisible || existing.isMiniaturized {
            if existing.isMiniaturized { existing.deminiaturize(nil) }
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let info: qmaPackageHandle.Info
        do {
            info = try qmaPackageHandle.loadInfo(from: targetURL)
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            _ = createAlert(
                level: .warning,
                title: "Failed to open file",
                message: error.localizedDescription,
                button1: "OK"
            ).runModal()
            return
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 142),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = targetURL.lastPathComponent
        window.representedURL = targetURL
        window.isMovableByWindowBackground = true
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.contentMinSize = NSSize(width: 400, height: 142)
        window.contentMaxSize = NSSize(width: 1200, height: 142)
        window.contentView = NSHostingView(
            rootView: qmaPlayerView(info: info, fileURL: targetURL)
                .frame(minWidth: 400, minHeight: 142, maxHeight: 142)
                .focusable(false)
        )
        let offset = CGFloat(qmaWindows.count % 8) * 24
        window.center()
        if offset > 0 {
            window.setFrameOrigin(NSPoint(x: window.frame.origin.x + offset, y: window.frame.origin.y - offset))
        }
        if let old = qmaWindowCloseObservers.removeValue(forKey: targetURL) {
            NotificationCenter.default.removeObserver(old)
        }
        qmaWindows[targetURL] = window
        qmaWindowCloseObservers[targetURL] = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self, weak window] _ in
            if let obs = self?.qmaWindowCloseObservers.removeValue(forKey: targetURL) {
                NotificationCenter.default.removeObserver(obs)
            }
            if self?.qmaWindows[targetURL] === window {
                self?.qmaWindows.removeValue(forKey: targetURL)
            }
            DispatchQueue.main.async { window?.contentView = nil }
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    
    func applicationWillFinishLaunching(_ notification: Notification) {
        scPerm = CGPreflightScreenCaptureAccess()

        lazy var userDesktop = (NSSearchPathForDirectoriesInDomains(.desktopDirectory, .userDomainMask, true) as [String]).first!
        
        ud.register( // default defaults (used if not set)
            defaults: [
                "audioFormat": AudioFormat.aac.rawValue,
                "audioQuality": AudioQuality.high.rawValue,
                "background": BackgroundType.wallpaper.rawValue,
                "frameRate": 60,
                "highRes": 2,
                "hideSelf": true,
                "highlightMouse" : false,
                "hideDesktopFiles": false,
                "hideNotifications": false,
                "includeMenuBar": true,
                "videoQuality": 1.0,
                "countdown": 0,
                "videoFormat": VideoFormat.mp4.rawValue,
                "pixelFormat": PixFormat.delault.rawValue,
                "encoder": Encoder.h264.rawValue,
                "poSafeDelay": 1,
                "saveDirectory": userDesktop as NSString,
                "showMouse": true,
                "recordMic": false,
                "remuxAudio": isMacOS12 ? false : true,
                "recordWinSound": isMacOS12 ? false : true,
                "trimAfterRecord": false,
                "showOnDock": true,
                "showMenubar": true,
                "enableAEC": false,
                "recordHDR": false,
                "preventSleep": true,
                "showPreview": isMacOS12 ? false : true,
                "showFloatingController": true,
                "copyToClipboard": false,
                "autoCamera": "",
                "cameraShape": "rounded",
                "iDeviceMute": false,
                "iDevicePreset": "high",
                "savedArea": [String: [String: CGFloat]](),
                allowURLSchemeKey: false,
                micGainKey: 1.0,
                postRecordActionKey: "none",
                postRecordShortcutKey: "",
                postRecordScriptKey: ""
            ]
        )
        
        if highRes == 0 { highRes = 2 }
        if showOnDock { NSApp.setActivationPolicy(.regular) }
        if isMacOS12 { showPreview = false; remuxAudio = false }
        
        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if let error = error { print("Notification authorization denied: \(error.localizedDescription)") }
        }
        // iPhone/iPad capture devices are turned on only when a device list is opened
        // (SCContext.getiDevice), not at launch (#7)

        statusBarItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusBarItem.button?.image = NSImage()
        statusBarItem.isVisible = false
        installStatusBarEventLocationFix()

        mousePointer.title = "Mouse Pointer".local
        mousePointer.level = .screenSaver
        mousePointer.ignoresMouseEvents = true
        mousePointer.isReleasedWhenClosed = false
        mousePointer.backgroundColor = NSColor.clear
        
        screenMagnifier.title = "Screen Magnifier".local
        screenMagnifier.level = .floating
        screenMagnifier.ignoresMouseEvents = true
        screenMagnifier.isReleasedWhenClosed = false
        screenMagnifier.backgroundColor = NSColor.clear
        
        camWindow.title = "Camera Overlayer".local
        camWindow.isReleasedWhenClosed = false
        camWindow.isMovableByWindowBackground = true
        camWindow.hidesOnDeactivate = false
        camWindow.backgroundColor = NSColor.clear
        // Above full-screen apps and slideshows (Keynote play mode), so the camera overlay
        // stays visible in the recording (#238)
        camWindow.level = .screenSaver
        camWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        
        countdownPanel.title = "Countdown Panel".local
        countdownPanel.level = .floating
        countdownPanel.isReleasedWhenClosed = false
        countdownPanel.isMovableByWindowBackground = false
        countdownPanel.hidesOnDeactivate = false
        countdownPanel.backgroundColor = NSColor.clear
        
        deviceWindow.title = "iDevice Overlayer".local
        deviceWindow.level = .floating
        deviceWindow.isReleasedWhenClosed = false
        deviceWindow.isMovableByWindowBackground = true
        deviceWindow.backgroundColor = NSColor.clear
        
        controlPanel.title = "Recording Controller".local
        controlPanel.level = .floating
        controlPanel.titleVisibility = .hidden
        controlPanel.backgroundColor = NSColor.clear
        controlPanel.isReleasedWhenClosed = false
        controlPanel.titlebarAppearsTransparent = true
        controlPanel.isMovableByWindowBackground = true
        controlPanel.hidesOnDeactivate = false
        controlPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        
        previewWindow.level = .statusBar
        previewWindow.titlebarAppearsTransparent = true
        previewWindow.titleVisibility = .hidden
        previewWindow.isReleasedWhenClosed = false
        previewWindow.backgroundColor = .clear
        previewWindow.hidesOnDeactivate = false
        previewWindow.isFloatingPanel = true
        previewWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    @MainActor
    private func registerHotkeys() {
        KeyboardShortcuts.onKeyDown(for: .showPanel) {
            Analytics.toolbarWillOpen(from: "hotkey")
            if SCContext.streamType != nil {
                if controlPanel.isVisible {
                    PopoverState.shared.isControlPanelPinned = false
                    closeRecordingController()
                } else {
                    showRecordingController(pinned: true)
                }
                self.refreshRecordingMenu()
            } else if !countdownPanel.isVisible {
                self.showMainPanel(opener: "hotkey")
                NSApp.activate(ignoringOtherApps: true)
            }
        }
        KeyboardShortcuts.onKeyDown(for: .saveFrame) {
            guard SCContext.stream != nil, SCContext.streamType != .systemaudio else { return }
            let isHDR = self.recordHDR
            SCContext.streamQueue.async {
                if let latest = SCContext.latestScreenPixelBuffer {
                    self.saveFrameBuffer(latest, isHDR: isHDR)
                } else {
                    SCContext.saveFrame = true
                }
            }
        }
        KeyboardShortcuts.onKeyDown(for: .screenMagnifier) {
            guard SCContext.stream != nil,
                  SCContext.streamType != .window,
                  SCContext.streamType != .windows,
                  SCContext.streamType != .systemaudio else { return }
            SCContext.isMagnifierEnabled.toggle()
            if !SCContext.isMagnifierEnabled {
                self.pendingMagnifierEvent = nil
                screenMagnifier.orderOut(nil)
            }
        }
        KeyboardShortcuts.onKeyDown(for: .stop) { self.dockStopRecording() }
        KeyboardShortcuts.onKeyDown(for: .discard) { discardActiveRecording() }
        KeyboardShortcuts.onKeyDown(for: .pauseResume) { if SCContext.stream != nil { SCContext.pauseRecording() }}
        KeyboardShortcuts.onKeyDown(for: .toggleMicMute) { SCContext.toggleMicrophoneMute() }
        // Recording shortcuts always go through AppDelegate.shared (the instance the rest of
        // the app uses) and refresh the shareable content first, so they never run on stale
        // content or crash when screen recording permission is missing.
        KeyboardShortcuts.onKeyDown(for: .startWithAudio) {
            guard #available(macOS 13, *) else { return }
            // Pressing a recording hotkey again stops the recording, so one key starts and stops (#95)
            if SCContext.streamType != nil || countdownPanel.isVisible { self.dockStopRecording(); return }
            // The key press is the request, before the permission check
            Analytics.recordingSource = "hotkey"
            let requestID = Analytics.recordingRequested(.systemaudio)
            AppDelegate.shared.withFreshScreenContent(onFailure: { step in Analytics.startFailed(step: step, type: .systemaudio, error: SCContext.lastContentError, id: requestID) }) {
                guard requestID == Analytics.pendingRequestID else { return }
                if SCContext.streamType != nil || countdownPanel.isVisible { Analytics.recordingCancelled(step: "starting", reason: "superseded", id: requestID); return }
                guard let screen = SCContext.getSCDisplayWithMouse() ?? SCContext.availableContent?.displays.first else {
                    Analytics.startFailed(step: "content", type: .systemaudio, reason: "targetUnavailable", id: requestID)
                    return
                }
                closeAllWindow()
                AppDelegate.shared.createCountdownPanel(screen: screen) {
                    SCContext.autoStop = 0
                    AppDelegate.shared.prepRecord(type: "audio", screens: screen, windows: nil, applications: nil)
                }
            }
        }
        KeyboardShortcuts.onKeyDown(for: .startWithScreen) {
            // Pressing a recording hotkey again stops the recording, so one key starts and stops (#95)
            if SCContext.streamType != nil || countdownPanel.isVisible { self.dockStopRecording(); return }
            Analytics.recordingSource = "hotkey"
            let requestID = Analytics.recordingRequested(.screen)
            AppDelegate.shared.withFreshScreenContent(onFailure: { step in Analytics.startFailed(step: step, type: .screen, error: SCContext.lastContentError, id: requestID) }) {
                guard requestID == Analytics.pendingRequestID else { return }
                if SCContext.streamType != nil || countdownPanel.isVisible { Analytics.recordingCancelled(step: "starting", reason: "superseded", id: requestID); return }
                guard let screen = SCContext.getSCDisplayWithMouse() ?? SCContext.availableContent?.displays.first else {
                    Analytics.startFailed(step: "content", type: .screen, reason: "targetUnavailable", id: requestID)
                    return
                }
                closeAllWindow()
                AppDelegate.shared.createCountdownPanel(screen: screen) {
                    SCContext.autoStop = 0
                    AppDelegate.shared.prepRecord(type: "display", screens: screen, windows: nil, applications: nil)
                }
            }
        }
        KeyboardShortcuts.onKeyDown(for: .startWithArea) {
            // Pressing a recording hotkey again stops the recording, so one key starts and stops (#95)
            if SCContext.streamType != nil || countdownPanel.isVisible { self.dockStopRecording(); return }
            AppDelegate.shared.withFreshScreenContent {
                if SCContext.streamType != nil || countdownPanel.isVisible { return }
                closeAllWindow()
                Analytics.recordingSource = "hotkey"
                AppDelegate.shared.startAreaSelection()
            }
        }
        KeyboardShortcuts.onKeyDown(for: .startWithWindow) {
            // Pressing a recording hotkey again stops the recording, so one key starts and stops (#95)
            if SCContext.streamType != nil || countdownPanel.isVisible { self.dockStopRecording(); return }
            let frontmostApp = NSWorkspace.shared.frontmostApplication
            Analytics.recordingSource = "hotkey"
            let requestID = Analytics.recordingRequested(.window)
            AppDelegate.shared.withFreshScreenContent(onFailure: { step in Analytics.startFailed(step: step, type: .window, error: SCContext.lastContentError, id: requestID) }) {
                guard requestID == Analytics.pendingRequestID else { return }
                if SCContext.streamType != nil || countdownPanel.isVisible { Analytics.recordingCancelled(step: "starting", reason: "superseded", id: requestID); return }
                // Validate the target window BEFORE closing any open windows so a missing target doesn't disrupt the user
                let candidates = SCContext.getWindows()
                let scWindow: SCWindow? = frontmostApp.flatMap { app in
                    let pid = app.processIdentifier
                    return candidates.first(where: { $0.owningApplication?.processID == pid && !($0.title ?? "").isEmpty })
                        ?? candidates.first(where: { $0.owningApplication?.processID == pid })
                }
                guard let scWindow else {
                    Analytics.startFailed(step: "content", type: .window, reason: "targetUnavailable", id: requestID)
                    NSSound.beep()
                    SCContext.showNotification(
                        title: "No Recordable Window".local,
                        body: "Switch to a window you want to record and try again.".local,
                        id: "quickrecorder.error.\(UUID().uuidString)"
                    )
                    return
                }
                let intersecting = SCContext.availableContent?.displays.filter { NSIntersectsRect($0.frame, scWindow.frame) } ?? []
                let targetScreen = intersecting.first ?? SCContext.getSCDisplayWithMouse() ?? SCContext.availableContent?.displays.first
                guard let targetScreen else {
                    Analytics.startFailed(step: "content", type: .window, reason: "targetUnavailable", id: requestID)
                    return
                }
                let countdownScreen = SCContext.getSCDisplayWithMouse().flatMap { intersecting.contains($0) ? $0 : nil } ?? targetScreen
                closeAllWindow()
                AppDelegate.shared.createCountdownPanel(screen: countdownScreen) {
                    SCContext.autoStop = 0
                    AppDelegate.shared.prepRecord(type: "window", screens: targetScreen, windows: [scWindow], applications: nil)
                }
            }
        }
    }
    
    func applicationDidFinishLaunching(_ aNotification: Notification) {
        closeAllWindow()
        checkDuplicateInstance()
    }

    @MainActor
    private func finishSingleInstanceLaunch() {
        guard !singleInstanceStarted else { return }
        singleInstanceStarted = true
        updaterController.startUpdater()
        registerHotkeys()
        updateStatusBar()
        installRecordingMainMenu()
        installHelpMainMenu()
        // SwiftUI may finish populating NSApp.mainMenu on the next runloop turn.
        DispatchQueue.main.async {
            self.installRecordingMainMenu()
            self.installHelpMainMenu()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.installRecordingMainMenu()
            self.installHelpMainMenu()
        }
        if scPerm {
            SCContext.refreshAvailableContent { _ in }
        }
        DispatchQueue.global(qos: .utility).async { SCContext.recoverLeftoverMixFiles() }
        // After checkDuplicateInstance's retries, so an instance still quitting is done
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { Analytics.reportPreviousRun() }
        // Remember where the main toolbar was dragged to (#159)
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: nil, queue: .main) { note in
            guard let w = note.object as? NSWindow, w is EscPanel, w.title == "TinyRecorder".local, w.isVisible else { return }
            ud.set(NSStringFromPoint(w.frame.origin), forKey: mainPanelOriginKey)
        }
        // ...and the Screen Area / selected window toolbars, per display (#8)
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: nil, queue: .main) { note in
            guard let w = note.object as? NSPanel, w.isVisible else { return }
            if w.title == "Start Recording".local {
                AppDelegate.shared.savePanelOrigin(w, forKey: areaPanelOriginKey)
            } else if w.title == windowStartBarTitle {
                AppDelegate.shared.savePanelOrigin(w, forKey: windowStartBarOriginKey)
            }
        }
        // 测试用：带 `-resetOnboarding YES` 启动时按新用户重新走引导（不清权限）
        if ud.bool(forKey: "resetOnboarding") {
            ud.removeObject(forKey: firstRunSetupKey)
            ud.removeObject(forKey: onboardingStepKey)
        }
        Analytics.prepareFirstRecordingFlag(setupDone: ud.bool(forKey: firstRunSetupKey))
        if !ud.bool(forKey: firstRunSetupKey) {
            pendingSchemeURLs.removeAll()
            // 首次使用：一个分步引导窗完成 权限 → 麦克风 → 格式 → 怎么开始录。
            // 授权后需要重启，重启后引导窗会从下一步继续（见 OnboardingView.init）。
            // 引导期间不显示底部工具栏，最后一步「开始使用」再打开它。
            showOnboarding()
        } else if !scPerm {
            pendingSchemeURLs.removeAll()
            // 无录屏权限时不显示底部工具栏：工具栏在悬浮层，小屏幕上会盖住引导窗的
            // 「点击授权」按钮。引导完成授权并重启后，下次启动正常显示工具栏。
            showScreenPermissionGuide()
        } else if let finalURL = pendingSchemeURLs.last {
            pendingSchemeURLs.removeAll()
            handleSchemeURL(finalURL)
            if !ud.bool(forKey: allowURLSchemeKey) && !showOnDock && !showMenubar {
                Analytics.toolbarWillOpen(from: "launch")
                _ = applicationShouldHandleReopen(NSApp, hasVisibleWindows: true)
            }
        } else if showOnDock || !showMenubar {
            // Dock 图标和菜单栏图标都关掉时，启动后也要显示录制工具栏，否则看起来像没打开
            Analytics.toolbarWillOpen(from: "launch")
            _ = applicationShouldHandleReopen(NSApp, hasVisibleWindows: true)
        }
    }

    /// First-run onboarding: permission → microphone → format → how to start.
    func showOnboarding() {
        // Reuse any active onboarding window (including one temporarily hidden via orderOut
        // during the 15s macOS 12–14 permission wait) so we never create a second window or leak pollTimer.
        if let existing = NSApp.windows.first(where: { $0.title == onboardingTitle && $0.contentView != nil }) {
            existing.makeKeyAndOrderFront(self)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        // 不设为 .floating：权限这一步要去系统设置里打开开关，浮动窗会挡住系统设置。
        let panel = EscPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 600),
                             styleMask: [.titled, .closable, .fullSizeContentView],
                             backing: .buffered, defer: false)
        onboardingFinishing = false
        panel.contentView = NSHostingView(rootView: OnboardingView())
        panel.title = onboardingTitle
        // NSPanel 默认在 App 失去焦点时隐藏；权限这一步需要切到系统设置，引导窗必须留在屏幕上
        panel.hidesOnDeactivate = false
        // 关闭窗口 = 跳过剩余步骤；但还没拿到录屏权限时，下次启动继续引导
        if let old = onboardingCloseObserver { NotificationCenter.default.removeObserver(old) }
        onboardingCloseObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: panel, queue: .main) { _ in
            // Not when the app quits (e.g. the relaunch after granting the permission)
            if !onboardingFinishing && !Analytics.isQuitting {
                let step = OnboardingView.Step(rawValue: ud.integer(forKey: onboardingStepKey)) ?? .permission
                Analytics.onboardingClosed(atStep: step.analyticsName, replay: onboardingIsReplay)
            }
            // 权限步骤里授权后会重启（窗口也可能随之关闭），那时还停在第 0 步，不能算完成
            if ud.integer(forKey: onboardingStepKey) >= OnboardingView.Step.microphone.rawValue {
                ud.set(true, forKey: firstRunSetupKey)
                // 引导结束后不留进度，以后从偏好设置重新打开时从头开始
                ud.removeObject(forKey: onboardingStepKey)
            }
            if let o = onboardingCloseObserver {
                NotificationCenter.default.removeObserver(o)
                onboardingCloseObserver = nil
            }
            // Tear down the SwiftUI hierarchy immediately so embedded pollTimer stops firing.
            panel.contentView = nil
        }
        panel.titlebarAppearsTransparent = true
        panel.isRestorable = false
        panel.isReleasedWhenClosed = false
        panel.center()
        panel.makeKeyAndOrderFront(self)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Reopens the onboarding from its first step (Preferences → General).
    /// With screen recording already granted it starts at the microphone step.
    func replayOnboarding() {
        // 引导窗正开着（含权限等待期）就直接带到前面，不打断当前进度
        if !NSApp.windows.contains(where: { $0.title == onboardingTitle && $0.contentView != nil }) {
            ud.removeObject(forKey: onboardingStepKey)
            onboardingIsReplay = true
        }
        showOnboarding()
    }

    /// Runs `action` on the main queue with freshly updated shareable content.
    /// Without screen recording permission the permission guide is shown instead.
    /// `onFailure` runs on the main queue when it can't: with "permission" (no permission)
    /// or "content" (the content can't be read; see SCContext.lastContentError).
    func withFreshScreenContent(onFailure: ((_ step: String) -> Void)? = nil, _ action: @escaping () -> Void) {
        guard CGPreflightScreenCaptureAccess() else {
            showScreenPermissionGuide()
            onFailure?("permission")
            return
        }
        SCContext.refreshAvailableContent { ok in
            DispatchQueue.main.async { if ok { action() } else { onFailure?("content") } }
        }
    }

    static func otherRunningInstances() -> [NSRunningApplication] {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.33to9.TinyRecorder"
        let myPID = ProcessInfo.processInfo.processIdentifier
        return NSWorkspace.shared.runningApplications.filter {
            $0.bundleIdentifier == bundleID && $0.processIdentifier != myPID && !$0.isTerminated
        }
    }

    /// Quits if another (still running) instance exists. A just-relaunched process may
    /// briefly see the old instance that is still shutting down, so retry for a few seconds
    /// before complaining. Defers single-instance setup (hotkeys, status bar, recovery) until
    /// confirmed unique so a duplicate never corrupts live recordings or mix temp files.
    @MainActor
    func checkDuplicateInstance(retries: Int = 6) {
        let others = AppDelegate.otherRunningInstances()
        if others.isEmpty {
            finishSingleInstanceLaunch()
            return
        }
        if retries > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                Task { @MainActor in self.checkDuplicateInstance(retries: retries - 1) }
            }
            return
        }
        others.first?.activate(options: .activateIgnoringOtherApps)
        let button = createAlert(title: "TinyRecorder is Running".local, message: "Please do not run multiple instances!".local, button1: "Quit".local).runModal()
        if button == .alertFirstButtonReturn { NSApp.terminate(self) }
    }

    /// First-launch friendly guide for the screen recording permission.
    /// Uses CGPreflightScreenCaptureAccess (silent check) + CGRequestScreenCaptureAccess
    /// so the system prompt appears with proper context instead of confusing users.
    func showScreenPermissionGuide() {
        // 首次引导窗还开着（含 macOS 12–14 隐藏等待期）时，权限这一步就在里面，不要再弹独立授权窗
        if let onboarding = NSApp.windows.first(where: { $0.title == onboardingTitle && $0.contentView != nil }) {
            onboarding.makeKeyAndOrderFront(self)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        // 幂等：引导窗已存在且仍持有视图时仅激活，避免重复弹出多个。
        // Don't filter by visibility: the guide may be temporarily hidden while the system
        // permission prompt is on screen, and must not be duplicated then. Closed guides clear
        // contentView so they aren't mistakenly reused as zombies.
        if let existing = NSApp.windows.first(where: { $0.title == "Screen Recording Permission".local && $0.contentView != nil }) {
            existing.makeKeyAndOrderFront(self)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let guidePanel = EscPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 500),
                                  styleMask: [.titled, .closable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
        guidePanel.contentView = NSHostingView(rootView: ScreenPermissionGuide())
        guidePanel.title = "Screen Recording Permission".local
        guidePanel.hidesOnDeactivate = false
        guidePanel.isRestorable = false
        guidePanel.isReleasedWhenClosed = false
        if let old = guideCloseObserver { NotificationCenter.default.removeObserver(old) }
        guideCloseObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: guidePanel, queue: .main) { _ in
            guidePanel.contentView = nil
            if let o = guideCloseObserver {
                NotificationCenter.default.removeObserver(o)
                guideCloseObserver = nil
            }
        }
        guidePanel.center()
        guidePanel.makeKeyAndOrderFront(self)
        NSApp.activate(ignoringOtherApps: true)
    }
    
    func applicationDidBecomeActive(_ notification: Notification) {
        guard singleInstanceStarted else { return }
        refreshRecordingMenu()
    }

    /// Installs the top-level "Recording" menu directly into NSApp.mainMenu.
    /// SwiftUI's CommandMenu on the Settings scene is not shown reliably when no SwiftUI
    /// document or settings window is open, so AppKit manages this menu directly.
    func installRecordingMainMenu() {
        guard let mainMenu = NSApp.mainMenu else { return }
        if let existing = recordingMainMenuItem {
            if mainMenu.items.contains(existing) { return }
            existing.submenu = nil
        }
        let submenu: NSMenu
        if let existingSubmenu = recordingSubmenu {
            submenu = existingSubmenu
        } else {
            let m = NSMenu(title: "Recording".local)
            m.delegate = self

            let stopItem = NSMenuItem(title: "Stop Recording".local, action: #selector(dockStopRecording), keyEquivalent: ".")
            stopItem.keyEquivalentModifierMask = [.command]
            stopItem.target = self
            m.addItem(stopItem)

            let pauseItem = NSMenuItem(title: "Pause Recording".local, action: #selector(dockPauseResumeRecording), keyEquivalent: "")
            pauseItem.target = self
            m.addItem(pauseItem)
            recordingPauseMenuItem = pauseItem

            let micItem = NSMenuItem(title: "Mute Microphone".local, action: #selector(dockToggleMicMute), keyEquivalent: "")
            micItem.target = self
            m.addItem(micItem)
            recordingMicMenuItem = micItem

            let discardItem = NSMenuItem(title: "Discard Recording".local, action: #selector(dockDiscardRecording), keyEquivalent: "")
            discardItem.target = self
            m.addItem(discardItem)

            m.addItem(NSMenuItem.separator())

            let controllerItem = NSMenuItem(title: "Show Recording Controller".local, action: #selector(dockShowRecordingController), keyEquivalent: "")
            controllerItem.target = self
            m.addItem(controllerItem)
            recordingControllerMenuItem = controllerItem

            let openItem = NSMenuItem(title: "Open Main Panel".local, action: #selector(menuOpenMainPanel), keyEquivalent: "")
            openItem.target = self
            m.addItem(openItem)

            recordingSubmenu = m
            submenu = m
        }
        let menuItem = NSMenuItem(title: "Recording".local, action: nil, keyEquivalent: "")
        menuItem.submenu = submenu
        // Place right after the File menu (App, File, Recording) when present, otherwise right after the App menu.
        let hasFileMenu = mainMenu.items.count > 1 && mainMenu.items[1].submenu?.items.contains(where: { $0.action == #selector(NSWindow.performClose(_:)) }) == true
        let insertIndex = min(hasFileMenu ? 2 : 1, mainMenu.items.count)
        mainMenu.insertItem(menuItem, at: insertIndex)
        recordingMainMenuItem = menuItem
        submenu.update()
    }

    func refreshRecordingMenu() {
        installRecordingMainMenu()
        installHelpMainMenu()
        recordingSubmenu?.update()
    }

    /// Installs localized TinyRecorder links into the standard Help menu directly via AppKit.
    /// SwiftUI's `.commands` on a Settings-only scene may not populate the Help menu before
    /// Settings is opened; managing `NSApp.helpMenu` via AppKit guarantees reliable access
    /// across macOS 12.3–27 while preserving macOS's native Help search field.
    func installHelpMainMenu() {
        guard let mainMenu = NSApp.mainMenu else { return }
        let helpTitle = "Help".local
        let isHelpMenuItem: (NSMenuItem) -> Bool = { item in
            guard let sub = item.submenu else { return false }
            return sub === NSApp.helpMenu
                || item === self.helpMainMenuItem
                || sub.items.contains(where: { $0.action == #selector(NSApplication.showHelp(_:)) })
                || sub.title == helpTitle
                || sub.title == "Help"
        }

        let matching = mainMenu.items.filter(isHelpMenuItem)
        let helpMenu: NSMenu
        if let primary = matching.first(where: { $0.submenu === NSApp.helpMenu }) ?? matching.first,
           let sub = primary.submenu {
            for duplicate in matching where duplicate !== primary {
                mainMenu.removeItem(duplicate)
            }
            primary.title = helpTitle
            sub.title = helpTitle
            if mainMenu.items.last !== primary {
                mainMenu.removeItem(primary)
                mainMenu.addItem(primary)
            }
            helpMainMenuItem = primary
            helpMenu = sub
            NSApp.helpMenu = sub
        } else {
            let m = NSMenu(title: helpTitle)
            let item = NSMenuItem(title: helpTitle, action: nil, keyEquivalent: "")
            item.submenu = m
            mainMenu.addItem(item)
            helpMainMenuItem = item
            NSApp.helpMenu = m
            helpMenu = m
        }

        for item in helpMenu.items where item.action == #selector(NSApplication.showHelp(_:)) {
            helpMenu.removeItem(item)
        }

        if let existingSite = helpMenu.items.first(where: { $0.action == #selector(menuOpenWebsite) }) {
            existingSite.title = "TinyRecorder Website".local
        } else {
            let siteItem = NSMenuItem(title: "TinyRecorder Website".local, action: #selector(menuOpenWebsite), keyEquivalent: "")
            siteItem.target = self
            helpMenu.addItem(siteItem)
        }
        if let existingDL = helpMenu.items.first(where: { $0.action == #selector(menuOpenDownloadPage) }) {
            existingDL.title = "Download Latest Version…".local
        } else {
            let dlItem = NSMenuItem(title: "Download Latest Version…".local, action: #selector(menuOpenDownloadPage), keyEquivalent: "")
            dlItem.target = self
            helpMenu.addItem(dlItem)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === recordingSubmenu else { return }
        recordingPauseMenuItem?.title = SCContext.isPaused ? "Resume Recording".local : "Pause Recording".local
        recordingMicMenuItem?.title = SCContext.isMicMuted ? "Unmute Microphone".local : "Mute Microphone".local
        recordingControllerMenuItem?.title = controlPanel.isVisible ? "Hide Recording Controller".local : "Show Recording Controller".local
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(dockStopRecording):
            return SCContext.streamType != nil || countdownPanel.isVisible
        case #selector(dockPauseResumeRecording):
            return SCContext.stream != nil && SCContext.streamType != .idevice
        case #selector(dockDiscardRecording):
            return (SCContext.streamType != nil && SCContext.streamType != .idevice) || countdownPanel.isVisible
        case #selector(dockToggleMicMute):
            return SCContext.streamType != nil && SCContext.streamType != .idevice && SCContext.recMic
        case #selector(dockShowRecordingController):
            return SCContext.streamType != nil
        case #selector(dockOpenMainPanel), #selector(menuOpenMainPanel):
            return SCContext.streamType == nil && !countdownPanel.isVisible
        default:
            return true
        }
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        if SCContext.streamType != nil {
            let stopItem = NSMenuItem(title: "Stop Recording".local, action: #selector(dockStopRecording), keyEquivalent: "")
            stopItem.target = self
            menu.addItem(stopItem)

            if SCContext.streamType != .idevice {
                let pauseTitle = SCContext.isPaused ? "Resume Recording".local : "Pause Recording".local
                let pauseItem = NSMenuItem(title: pauseTitle, action: #selector(dockPauseResumeRecording), keyEquivalent: "")
                pauseItem.target = self
                menu.addItem(pauseItem)

                if SCContext.recMic {
                    let micTitle = SCContext.isMicMuted ? "Unmute Microphone".local : "Mute Microphone".local
                    let micItem = NSMenuItem(title: micTitle, action: #selector(dockToggleMicMute), keyEquivalent: "")
                    micItem.target = self
                    menu.addItem(micItem)
                }

                let discardItem = NSMenuItem(title: "Discard Recording".local, action: #selector(dockDiscardRecording), keyEquivalent: "")
                discardItem.target = self
                menu.addItem(discardItem)
            }

            menu.addItem(NSMenuItem.separator())

            let controllerTitle = controlPanel.isVisible ? "Hide Recording Controller".local : "Show Recording Controller".local
            let controllerItem = NSMenuItem(title: controllerTitle, action: #selector(dockShowRecordingController), keyEquivalent: "")
            controllerItem.target = self
            menu.addItem(controllerItem)
        } else if countdownPanel.isVisible {
            let stopItem = NSMenuItem(title: "Stop Recording".local, action: #selector(dockStopRecording), keyEquivalent: "")
            stopItem.target = self
            menu.addItem(stopItem)
        } else {
            let openItem = NSMenuItem(title: "Open Main Panel".local, action: #selector(dockOpenMainPanel), keyEquivalent: "")
            openItem.target = self
            menu.addItem(openItem)
        }
        return menu
    }

    @objc func dockStopRecording() {
        if SCContext.streamType != nil {
            stopActiveRecording()
        } else {
            cancelActiveCountdown()
        }
    }

    @objc func dockPauseResumeRecording() {
        if SCContext.stream != nil { SCContext.pauseRecording() }
    }

    @objc func dockToggleMicMute() {
        SCContext.toggleMicrophoneMute()
    }

    @objc func dockDiscardRecording() {
        discardActiveRecording()
    }

    @objc func dockShowRecordingController() {
        if controlPanel.isVisible {
            PopoverState.shared.isControlPanelPinned = false
            closeRecordingController()
        } else {
            showRecordingController(pinned: true)
        }
        refreshRecordingMenu()
    }

    @objc func dockOpenMainPanel() {
        showMainPanel(opener: "reopen")
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func menuOpenMainPanel() {
        showMainPanel(opener: "menu")
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func menuOpenWebsite() {
        NSWorkspace.shared.open(siteURL())
    }

    @objc func menuOpenDownloadPage() {
        NSWorkspace.shared.open(siteURL("download"))
    }

    func showMainPanel(opener: String) {
        guard SCContext.streamType == nil, SCContext.stream == nil, !countdownPanel.isVisible else { return }
        if let existing = mainPanel, existing.isVisible {
            existing.makeKeyAndOrderFront(self)
            return
        }
        let offset = (!showOnDock && !showMenubar) ? 127 : 0
        let width = isMacOS12 ? 800 : 928
        let panel: EscPanel
        if let existing = mainPanel {
            panel = existing
            panel.setContentSize(NSSize(width: width + offset, height: 100))
        } else {
            let created = EscPanel(contentRect: NSRect(x: 0, y: 0, width: width + offset, height: 100), styleMask: [.fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
            // hygiene: allow-default-hides-on-deactivate (floating main toolbar auto-hides when switching apps)
            created.title = "TinyRecorder".local
            created.isOpaque = false
            created.level = .floating
            created.isRestorable = false
            created.backgroundColor = .clear
            created.isReleasedWhenClosed = false
            created.isMovableByWindowBackground = true
            created.collectionBehavior = [.canJoinAllSpaces]
            if let old = mainPanelCloseObserver { NotificationCenter.default.removeObserver(old) }
            mainPanelCloseObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: created, queue: .main) { [weak created] _ in
                created?.contentView = nil
            }
            mainPanel = created
            panel = created
        }
        panel.contentView = NSHostingView(rootView: ContentView())
        Analytics.toolbarOpened(from: opener)
        panel.center()
        if let screen = panel.screen {
            let wX = (screen.frame.width - panel.frame.width) / 2 + screen.frame.minX
            let wY = (screen.frame.height - panel.frame.height) / 2 + screen.frame.minY
            panel.setFrameOrigin(NSPoint(x: wX, y: wY))
        }
        // Reopen where the user last dragged it (#159), if that spot is still on a screen
        if let saved = ud.string(forKey: mainPanelOriginKey) {
            let origin = NSPointFromString(saved)
            let rect = NSRect(origin: origin, size: panel.frame.size)
            if NSScreen.screens.contains(where: { $0.visibleFrame.contains(NSPoint(x: rect.midX, y: rect.midY)) }) {
                panel.setFrameOrigin(origin)
            }
        }
        panel.makeKeyAndOrderFront(self)
        if #unavailable(macOS 13) { NSApp.activate(ignoringOtherApps: true) }
        PopoverState.shared.isShowing = false
    }

    func resizeMainPanelIfVisible() {
        guard let panel = mainPanel, panel.isVisible else { return }
        let offset = (!showOnDock && !showMenubar) ? 127 : 0
        let width = (isMacOS12 ? 800 : 928) + offset
        panel.setContentSize(NSSize(width: width, height: 100))
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if openedDocumentOnLaunch {
            openedDocumentOnLaunch = false
            return false
        }
        let opener = Analytics.toolbarOpenRequested()
        if SCContext.streamType != nil {
            showRecordingController(pinned: true)
            return false
        }
        if SCContext.stream == nil && !countdownPanel.isVisible {
            let w1 = NSApp.windows.filter({ !($0 is NSOpenPanel) && !($0 is NSSavePanel) && !$0.title.contains("Item-0") && !$0.title.isEmpty && $0.isVisible })
            let w2 = w1.filter({ !$0.title.contains(".qma") })
            if (!w1.isEmpty && w2.isEmpty) || w1.isEmpty {
                showMainPanel(opener: opener)
            }
        }
        return false
    }
    
    func openSettingPanel() {
        NSApp.activate(ignoringOtherApps: true)
        if #available(macOS 14, *) {
            if let item = NSApp.mainMenu?.items.first?.submenu?.items.first(where: { $0.keyEquivalent == "," }) {
                item.performAction()
            } else {
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            }
        } else if #available(macOS 13, *) {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        } else {
            NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
        }
        DispatchQueue.main.async { self.refreshRecordingMenu() }
    }
    
    class EscPanel: NSPanel {
        override func cancelOperation(_ sender: Any?) {
            self.close()
        }
        override var canBecomeKey: Bool {
            return true
        }
    }

    class CountdownPanel: EscPanel {
        override func cancelOperation(_ sender: Any?) {
            cancelActiveCountdown(reason: "user")
        }
    }
}

/// The standalone screen permission guide's willClose observer (main thread).
private var guideCloseObserver: NSObjectProtocol?

/// Onboarding view shown at first launch when screen recording permission is missing.
struct ScreenPermissionGuide: View {
    @State private var granted = CGPreflightScreenCaptureAccess()
    @State private var requested = false
    @State private var showResetConfirm = false
    @State private var showResetFailed = false
    /// Seconds left before the automatic relaunch after permission is granted; nil = no countdown.
    @State private var countdown: Int? = nil
    @State private var isActive = true
    private let pollTimer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()
    /// Title of the window hosting this view (standalone guide or the onboarding window),
    /// used to hide/show it around the system prompt.
    private let panelTitle: String
    /// Compact layout when embedded in the onboarding window (it shows its own header).
    private let embedded: Bool

    init(panelTitle: String = "Screen Recording Permission".local, embedded: Bool = false) {
        self.panelTitle = panelTitle
        self.embedded = embedded
    }

    private var permissionHeroSymbol: String {
        if granted { return "checkmark.circle.fill" }
        if #available(macOS 14.0, *) { return "video.badge.waveform" }
        return "video.fill"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Image(systemName: permissionHeroSymbol)
                    .font(.system(size: embedded ? 36 : 44))
                    .foregroundStyle(granted ? Color.green : Color.accentColor)
                Text((granted ? "All Set!" : "Screen Recording Permission").local)
                    .font(.title2.bold())
                Text((granted
                     ? "Permission granted. Restart TinyRecorder to apply it and start recording."
                     : "TinyRecorder needs screen recording permission before it can record. This is a one-time setup.").local)
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: 370)
                if granted {
                    Button("Restart TinyRecorder Now") { relaunch() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    if let left = countdown {
                        HStack(spacing: 6) {
                            Text(String(format: "Restarting automatically in %d s…".local, left))
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Button("Cancel".local) { countdown = nil }
                                .buttonStyle(.link)
                                .font(.caption)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Click \"Grant Permission\" below; macOS will show a system dialog.".local, systemImage: "1.circle.fill")
                        Label("In the dialog, click \"Open System Settings\" — TinyRecorder will then appear in the list; turn on its toggle and approve the relaunch.".local, systemImage: "2.circle.fill")
                        Label("Return here and restart TinyRecorder when the checkmark turns green.".local, systemImage: "3.circle.fill")
                    }
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: 370, alignment: .leading)
                    PermissionToggleIllustration()
                        .frame(maxWidth: 370)
                    Text("If TinyRecorder is not in the list, quit System Settings (⌘Q) and reopen this page, or add it with the + button.".local)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: 370, alignment: .leading)
                    Button((requested ? "Open System Settings" : "Grant Permission").local) {
                        if !requested {
                            requested = true
                            Analytics.screenRecordingPermission("requested", context: analyticsContext)
                            if ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 15 {
                                // macOS 15+：系统授权框经常不出现（或只出现一次），隐藏引导窗会让
                                // 屏幕上什么都没有。保持引导窗可见，并直接打开系统设置的录屏页面。
                                CGRequestScreenCaptureAccess()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                    if isActive && !CGPreflightScreenCaptureAccess() { openScreenCaptureSettings() }
                                }
                            } else {
                                // 请求权限前先隐藏引导窗：系统 TCC 授权弹窗出现在屏幕顶部中央，
                                // 引导窗可能恰好挡住它的按钮（小屏幕 / 远程桌面下尤其明显）。
                                orderGuidePanel(visible: false)
                                CGRequestScreenCaptureAccess()
                                // 若 15 秒后仍未授权（用户点了“拒绝”或未处理），重新显示引导窗
                                DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
                                    if isActive && !CGPreflightScreenCaptureAccess() {
                                        orderGuidePanel(visible: true)
                                    }
                                }
                            }
                        } else {
                            openScreenCaptureSettings()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    if requested {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("Waiting for permission…".local).font(.caption).foregroundColor(.secondary)
                        }
                    }
                    Divider().frame(maxWidth: 370)
                    // 升级/替换应用后，系统设置里残留的旧记录属于旧签名，对新程序无效：
                    // 开关打不开、或打开了这里仍显示未授权。重置记录后重新授权即可。
                    VStack(spacing: 4) {
                        Text("Toggle already on, won't stay on, or still not working? The permission record may belong to an older version of TinyRecorder.".local)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 370)
                        Button("Reset Permission & Relaunch".local) { showResetConfirm = true }
                            .buttonStyle(.link)
                            .font(.callout)
                    }
                }
            }
            .padding(24)
        }
        .alert("Reset Screen Recording Permission?".local, isPresented: $showResetConfirm) {
            Button("Reset & Relaunch".local, role: .destructive) {
                if resetScreenCapturePermission() {
                    Analytics.screenRecordingPermission("reset", context: analyticsContext)
                    relaunchApp()
                } else {
                    showResetFailed = true
                }
            }
            Button("Cancel".local, role: .cancel) {}
        } message: {
            Text("This clears TinyRecorder's old screen recording record and relaunches the app. After relaunch, click \"Grant Permission\" and turn on the toggle again.".local)
        }
        .alert("Repair Failed".local, isPresented: $showResetFailed) {
            Button("OK".local, role: .cancel) {}
        } message: {
            Text("Please run this command in Terminal instead:\ntccutil reset ScreenCapture \(Bundle.main.bundleIdentifier ?? "com.33to9.TinyRecorder")")
        }
        .onAppear { isActive = true }
        .onDisappear { isActive = false; countdown = nil }
        .onReceive(pollTimer) { _ in
            guard isActive else { return }
            if let left = countdown {
                // 授权成功后的自动重启倒计时（用户可取消，改为手动点“立即重启”）
                if left <= 1 { countdown = nil; relaunch(); return }
                countdown = left - 1
            }
            let now = CGPreflightScreenCaptureAccess()
            if now && !granted {
                Analytics.screenRecordingPermission("granted", context: analyticsContext)
                // 授权成功：若引导窗处于隐藏状态（请求权限时避让系统弹窗），重新显示，
                // 并开始 3 秒自动重启倒计时，省去用户再点一次。
                orderGuidePanel(visible: true)
                countdown = 3
            }
            granted = now
        }
    }

    private var analyticsContext: String { embedded ? "onboarding" : "guide" }

    /// 按标题找到引导窗并显示/隐藏
    private func orderGuidePanel(visible: Bool) {
        for w in NSApp.windows where w.title == panelTitle {
            if visible {
                if !w.isVisible {
                    w.makeKeyAndOrderFront(nil)
                    NSApp.activate(ignoringOtherApps: true)
                }
            } else if w.isVisible {
                w.orderOut(nil)
            }
        }
    }

    private func openScreenCaptureSettings() {
        // 不再强制退出「系统设置」（可能丢失用户在其中的其他操作）；直接打开录屏页面。
        // 若列表中没有 TinyRecorder，界面上已提示用户手动 ⌘Q 退出系统设置后重开。
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    private func relaunch() {
        relaunchApp()
    }
}

let firstRunSetupKey = "firstRunSetupDone"
/// Last onboarding step reached, so the onboarding resumes there after the permission relaunch.
let onboardingStepKey = "onboardingStep"
var onboardingTitle: String { "Welcome to TinyRecorder".local }
/// The onboarding was reopened from Preferences rather than shown at first launch (analytics).
var onboardingIsReplay = false
/// Set by "Start Recording", so closing the window then isn't reported as leaving the onboarding.
var onboardingFinishing = false
/// The onboarding window's willClose observer; it removes itself when the window closes (main thread).
private var onboardingCloseObserver: NSObjectProtocol?

/// First-run onboarding in one window: screen recording permission → microphone (optional)
/// → default format → where to start recording. Granting the screen permission needs a
/// relaunch; on the next launch the window comes back at the step after it.
struct OnboardingView: View {
    enum Step: Int, CaseIterable {
        case permission, microphone, format, start
        var title: String {
            switch self {
            case .permission: return "Permission".local
            case .microphone: return "Voice".local
            case .format: return "Format".local
            case .start: return "Get Started".local
            }
        }
        /// Untranslated name sent with the onboarding signals.
        var analyticsName: String {
            switch self {
            case .permission: return "permission"
            case .microphone: return "microphone"
            case .format: return "format"
            case .start: return "start"
            }
        }
    }

    @State private var step: Step

    init() {
        let saved = Step(rawValue: ud.integer(forKey: onboardingStepKey)) ?? .permission
        // 有录屏权限就跳过权限这一步（授权后重启回来，或老用户首次看到引导）
        let granted = CGPreflightScreenCaptureAccess()
        let initial: Step = granted ? Step(rawValue: max(saved.rawValue, Step.microphone.rawValue))! : .permission
        _step = State(initialValue: initial)
        ud.set(initial.rawValue, forKey: onboardingStepKey)
    }

    var body: some View {
        VStack(spacing: 0) {
            stepIndicator
                .padding(.top, 34)
                .padding(.bottom, 4)
            Group {
                switch step {
                case .permission:
                    ScreenPermissionGuide(panelTitle: onboardingTitle, embedded: true)
                case .microphone:
                    OnboardingMicrophoneStep(next: { go(.format) })
                case .format:
                    OnboardingFormatStep(back: { go(.microphone) }, next: { go(.start) })
                case .start:
                    OnboardingStartStep(back: { go(.format) }, finish: finish)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(width: 480, height: 600)
        .onAppear { Analytics.onboardingStepShown(step.analyticsName, replay: onboardingIsReplay) }
    }

    private var stepIndicator: some View {
        HStack(spacing: 6) {
            ForEach(Step.allCases, id: \.rawValue) { s in
                HStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .fill(s.rawValue <= step.rawValue ? Color.accentColor : Color.secondary.opacity(0.25))
                            .frame(width: 18, height: 18)
                        if s.rawValue < step.rawValue {
                            Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundColor(.white)
                        } else {
                            Text("\(s.rawValue + 1)").font(.system(size: 10, weight: .bold))
                                .foregroundColor(s.rawValue <= step.rawValue ? .white : .secondary)
                        }
                    }
                    Text(s.title)
                        .font(.caption)
                        .foregroundColor(s == step ? .primary : .secondary)
                }
                if s != Step.allCases.last {
                    Rectangle().fill(Color.secondary.opacity(0.25)).frame(width: 14, height: 1)
                }
            }
        }
    }

    private func go(_ s: Step) {
        step = s
        ud.set(s.rawValue, forKey: onboardingStepKey)
        Analytics.onboardingStepShown(s.analyticsName, replay: onboardingIsReplay)
    }

    private func finish() {
        onboardingFinishing = true
        Analytics.onboardingCompleted(replay: onboardingIsReplay)
        ud.set(true, forKey: firstRunSetupKey)
        for w in NSApp.windows where w.title == onboardingTitle && w.isVisible {
            w.close()
        }
        // 打开录制工具栏，让用户马上能开始第一次录制（录制/倒计时期间不要打断）。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            guard SCContext.streamType == nil && !countdownPanel.isVisible else { return }
            closeAllWindow()
            AppDelegate.shared.showMainPanel(opener: "onboarding")
        }
    }
}

/// Step 2: optional microphone permission, so the first recording with voice isn't interrupted.
struct OnboardingMicrophoneStep: View {
    var next: () -> Void
    @AppStorage("recordMic") private var recordMic: Bool = false
    @State private var status = AVCaptureDevice.authorizationStatus(for: .audio)

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Image(systemName: status == .authorized ? "mic.circle.fill" : "mic.circle")
                    .font(.system(size: 36))
                    .foregroundStyle(status == .authorized ? Color.green : Color.accentColor)
                Text("Record Your Voice?".local).font(.title2.bold())
                Text("Narrating a tutorial or a bug report? Allow the microphone now so your first recording isn't interrupted by a system prompt. You can skip this and turn it on later.".local)
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: 380)
                switch status {
                case .authorized:
                    Label("Microphone allowed".local, systemImage: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Toggle("Record microphone by default".local, isOn: $recordMic)
                        .toggleStyle(.checkbox)
                    Button("Next".local) { next() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .keyboardShortcut(.defaultAction)
                case .denied, .restricted:
                    Text("Microphone access was denied. You can allow it in System Settings → Privacy & Security → Microphone.".local)
                        .font(.callout)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                    Button("Open System Settings".local) {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
                    }
                    Button("Next".local) { next() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .keyboardShortcut(.defaultAction)
                default:
                    Button("Allow Microphone".local) {
                        AVCaptureDevice.requestAccess(for: .audio) { ok in
                            Analytics.microphonePermission(granted: ok, context: "onboarding")
                            DispatchQueue.main.async {
                                status = AVCaptureDevice.authorizationStatus(for: .audio)
                                if ok { recordMic = true }
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Button("Not Now".local) { next() }
                        .buttonStyle(.link)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status = AVCaptureDevice.authorizationStatus(for: .audio)
        }
    }
}

/// Step 3: default video encoder and container (was the v1.7.18 first-run panel).
struct OnboardingFormatStep: View {
    var back: () -> Void
    var next: () -> Void
    @AppStorage("encoder")     private var encoder: Encoder = .h264
    @AppStorage("videoFormat") private var videoFormat: VideoFormat = .mp4
    @AppStorage("withAlpha")   private var withAlpha: Bool = false
    private let hevcHardware = hevcHardwareEncoderAvailable
    private var recommended: Encoder { hevcHardware ? .h265 : .h264 }

    private var formatHeroSymbol: String {
        if #available(macOS 13.0, *) { return "film.stack" }
        return "film"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: formatHeroSymbol)
                    .font(.system(size: 36))
                    .foregroundStyle(Color.accentColor)
                Text("Recording Format".local).font(.title2.bold())
                Text("Choose the default format for your recordings. You can change it any time in Preferences → Output.".local)
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: 380)
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Encoder".local).font(.headline)
                        Picker("", selection: $encoder) {
                            Text((recommended == .h265 ? "H.265 (Recommended)" : "H.265").local).tag(Encoder.h265)
                            Text((recommended == .h264 ? "H.264 (Recommended)" : "H.264").local).tag(Encoder.h264)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        Text((encoder == .h265
                              ? "Better quality and smaller files. Plays on Macs and iPhones; some older players or websites may not support it."
                              : "Best compatibility with every player and website, but files are larger.").local)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if encoder == .h265 && !hevcHardware {
                            Label("This Mac has no hardware H.265 encoder. Recording in H.265 will use much more CPU.".local,
                                  systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundColor(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Format".local).font(.headline)
                        Picker("", selection: $videoFormat) {
                            Text("MP4").tag(VideoFormat.mp4)
                            Text("MOV").tag(VideoFormat.mov)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                }
                .disabled(withAlpha)
                .frame(maxWidth: 380)
                if withAlpha {
                    Text("Format is locked to H.265 / MOV while \"Recording with Alpha Channel\" is enabled.".local)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                }
                HStack {
                    Button("Back".local) { back() }
                    Spacer()
                    Button("Next".local) { next() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
                .controlSize(.large)
                .frame(maxWidth: 380)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            // 用户从没自己选过编码器时，预选本机推荐的那个；选过的保留
            let bundleID = Bundle.main.bundleIdentifier ?? "com.33to9.TinyRecorder"
            if !withAlpha && ud.persistentDomain(forName: bundleID)?["encoder"] == nil {
                encoder = recommended
            }
        }
    }
}

/// Whether this Mac can encode HEVC in hardware (Apple silicon and most Intel Macs from
/// 2017 on). Without it H.265 recording falls back to a slow, CPU-heavy software encoder.
let hevcHardwareEncoderAvailable: Bool = {
    var session: VTCompressionSession?
    let status = VTCompressionSessionCreate(
        allocator: nil, width: 1920, height: 1080,
        codecType: kCMVideoCodecType_HEVC,
        encoderSpecification: [kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder as String: true] as CFDictionary,
        imageBufferAttributes: nil, compressedDataAllocator: nil,
        outputCallback: nil, refcon: nil, compressionSessionOut: &session)
    if let session { VTCompressionSessionInvalidate(session) }
    return status == noErr
}()

/// Step 4: show where recording starts (menu bar icon / Dock), then open the toolbar.
struct OnboardingStartStep: View {
    var back: () -> Void
    var finish: () -> Void
    @AppStorage("showMenubar") private var showMenubar: Bool = true
    @AppStorage("showOnDock")  private var showOnDock: Bool = true
    @AppStorage(Analytics.enabledKey) private var shareUsageData: Bool = true

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "record.circle")
                    .font(.system(size: 36))
                    .foregroundStyle(Color.accentColor)
                Text("You're Ready".local).font(.title2.bold())
                VStack(alignment: .leading, spacing: 12) {
                    if showMenubar {
                        hint(image: Image("TinyRecorderMenuBar").renderingMode(.template),
                             text: "Click the TinyRecorder icon in the menu bar (top right of the screen) to start a recording.".local)
                    }
                    if showOnDock {
                        hint(icon: "dock.rectangle",
                             text: "Or click TinyRecorder in the Dock to open the recording toolbar.".local)
                    }
                    hint(icon: "keyboard",
                         text: "Tip: set global shortcuts in Preferences → Hotkey to start recording a screen, window or area with one key press.".local)
                    hint(icon: "stop.circle",
                         text: "While recording, click the stop button in the menu bar to finish. Recordings are saved to your Desktop by default.".local)
                }
                .frame(maxWidth: 380, alignment: .leading)
                // Usage statistics are on by default, so say so before the first recording.
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("Share Anonymous Usage Data".local, isOn: $shareUsageData)
                        .toggleStyle(.checkbox)
                        .onChange(of: shareUsageData) { Analytics.setEnabled($0) }
                    Text(usageDataNote)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    Link("Privacy Details".local, destination: privacyPageURL)
                        .font(.caption)
                }
                .padding(10)
                .frame(maxWidth: 380, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
                HStack {
                    Button("Back".local) { back() }
                    Spacer()
                    Button("Open Preferences".local) { AppDelegate.shared.openSettingPanel() }
                    Button("Start Recording".local) { finish() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
                .controlSize(.large)
                .frame(maxWidth: 432)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }

    private var usageDataNote: String {
        let what = "Helps improve TinyRecorder. Sends the app and macOS version, language, and the type, format and length of recordings. Never your recordings, file names or window titles.".local
        // Chinese and Japanese sentences (ending in U+3002) follow each other without a space.
        return what + (what.hasSuffix("\u{3002}") ? "" : " ") + "You can turn this off any time in Preferences → General.".local
    }

    private func hint(icon: String, text: String) -> some View {
        hint(image: Image(systemName: icon), text: text)
    }

    private func hint(image: Image, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            image
                .font(.system(size: 15))
                .foregroundColor(.accentColor)
                .frame(width: 22)
            Text(text)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Builds a URL on tinyrecorder.app in the app's active language.
/// English lives at the root (`/`, `/download`, `/privacy`); the other six
/// site languages live under `/<lang>/...`.
func siteURL(_ path: String = "") -> URL {
    let lang = Bundle.main.preferredLocalizations.first ?? "en"
    let prefix = ["zh-Hans", "zh-Hant", "ja", "de", "es", "it"].contains(lang) ? "/\(lang)" : ""
    let trimmed = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    let suffix = trimmed.isEmpty ? "/" : "/\(trimmed)"
    return URL(string: "https://www.tinyrecorder.app\(prefix)\(suffix)")!
}

/// The website's privacy page, in the app's language when the site has it.
var privacyPageURL: URL {
    siteURL("privacy")
}

/// Sketch of the System Settings row the user has to switch on, so they know what to look for.
struct PermissionToggleIllustration: View {
    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 24, height: 24)
                Text("TinyRecorder").font(.callout)
                Spacer()
                // 仿系统开关（已打开），只是示意，不可点击
                ZStack(alignment: .trailing) {
                    Capsule().fill(Color.accentColor).frame(width: 34, height: 20)
                    Circle().fill(Color.white).frame(width: 16, height: 16)
                        .shadow(color: .black.opacity(0.2), radius: 1)
                        .padding(.trailing, 2)
                }
                Image(systemName: "arrow.left")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.orange)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.1)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.6), lineWidth: 1))
            Text("System Settings → Privacy & Security → Screen & System Audio Recording".local)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .accessibilityHidden(true)
    }
}

/// Resets this app's TCC ScreenCapture record via `tccutil` (no admin rights needed for the
/// app's own bundle ID). Fixes stale permission entries left by a build with a different code
/// signature (e.g. after updating an ad-hoc signed build): the old entry is shown in System
/// Settings but doesn't apply to the new binary. Returns false if tccutil failed.
@discardableResult
func resetScreenCapturePermission() -> Bool {
    let bundleID = Bundle.main.bundleIdentifier ?? "com.33to9.TinyRecorder"
    let reset = Process()
    reset.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
    reset.arguments = ["reset", "ScreenCapture", bundleID]
    do {
        try reset.run()
        reset.waitUntilExit()
        return reset.terminationStatus == 0
    } catch {
        return false
    }
}

/// Relaunches the app: the new instance is started by a detached shell after a short
/// delay, so it doesn't see this (still terminating) instance and quit as a duplicate.
func relaunchApp() {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/bin/sh")
    task.arguments = ["-c", "sleep 1; /usr/bin/open -n \"$0\"", Bundle.main.bundlePath]
    try? task.run()
    NSApp.terminate(nil)
}

/// UserDefaults key for the main toolbar's last position
let mainPanelOriginKey = "mainPanelOrigin"
/// UserDefaults key for the Screen Area toolbar's last position on each display
let areaPanelOriginKey = "areaPanelOrigin"
/// UserDefaults key for the selected window's Start toolbar's last position on each display
let windowStartBarOriginKey = "windowStartBarOrigin"
/// UserDefaults key for the last display picked in ScreenSelector
let lastDisplayIDKey = "lastDisplayID"
/// UserDefaults key enabling tinyrecorder:// URL scheme automation (opt-in, off by default)
let allowURLSchemeKey = "allowURLScheme"
/// UserDefaults key for microphone gain multiplier (1.0...2.0, default 1.0)
let micGainKey = "micGain"
/// UserDefaults key for post-recording action mode ("none", "shortcut", "script")
let postRecordActionKey = "postRecordAction"
/// UserDefaults key for the macOS Shortcuts name to run after recording
let postRecordShortcutKey = "postRecordShortcut"
/// UserDefaults key for the executable script path to run after recording
let postRecordScriptKey = "postRecordScript"
/// Title of the Start toolbar shown after clicking a window (Window Area / click to select)
let windowStartBarTitle = "Window Start Bar"

func refreshRecordingMainMenu() {
    let work: () -> Void = {
        AppDelegate.shared.refreshRecordingMenu()
    }
    if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
}

/// Cancels an active countdown before recording starts (e.g. from the Recording menu or Dock).
@discardableResult
func cancelActiveCountdown(reason: String = "user") -> Bool {
    guard countdownPanel.isVisible else { return false }
    SCContext.nextOutputBase = nil
    SCContext.nextQuiet = false
    SCContext.nextCopyToClipboard = false
    Analytics.recordingCancelled(step: "countdown", reason: reason)
    for w in NSApp.windows.filter({ $0.title == "Countdown Panel".local }) {
        w.close()
        w.contentView = nil
    }
    closeAreaOverlayers()
    PopoverState.shared.isCountingDown = false
    refreshRecordingMainMenu()
    return true
}

/// Closes every "Area Overlayer" dashed border window and clears its hosting view so
/// non-released overlays from earlier area recordings never leave newer ones stuck on screen.
func closeAreaOverlayers() {
    let work = {
        for w in NSApp.windows where w.title == "Area Overlayer".local {
            w.close()
            w.contentView = nil
        }
    }
    if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
}

/// Stops whatever is recording (screen/audio via ScreenCaptureKit, or an iPhone/iPad),
/// or cancels an in-flight startup before `SCContext.stream` is assigned.
/// `reason`: see Analytics.recordingFinished / Analytics.recordingCancelled.
func stopActiveRecording(reason: String = "user") {
    // iPhone/iPad 录制走 AVCaptureSession，没有 SCStream，要单独停止
    if SCContext.streamType == .idevice { AVOutputClass.shared.stopRecording(reason: reason) }
    else if SCContext.stream != nil { SCContext.stopRecording(reason: reason) }
    else if SCContext.streamType != nil { SCContext.cancelPendingStart(reason: reason) }
}

/// Discards the active recording, cancels an in-flight startup, or cancels an active countdown.
@discardableResult
func discardActiveRecording() -> Bool {
    if countdownPanel.isVisible {
        return cancelActiveCountdown(reason: "discard")
    }
    if SCContext.stream != nil {
        SCContext.discardRecording()
        return true
    }
    if SCContext.streamType != nil && SCContext.streamType != .idevice {
        SCContext.cancelPendingStart(reason: "discard")
        return true
    }
    return false
}

func closeMainWindow() {
    for w in NSApp.windows.filter({ $0.title == "TinyRecorder".local }) {
        w.close()
    }
}

func closeAllWindow(except: String = "") {
    let transientTitles: Set<String> = [
        "TinyRecorder".local,
        "Screen Selector".local,
        "Window Selector".local,
        "App Selector".local,
        "Area Selector".local,
        "Start Recording".local,
        "Area Overlayer".local,
        "Countdown Panel".local,
        "Mask Window",
        windowStartBarTitle,
        "Screen Cover",
    ]
    if except.isEmpty || (!"Screen Cover".contains(except) && !"Mask Window".contains(except)) {
        WindowHighlighter.shared.stopMouseMonitor(closeMask: true)
    }
    if countdownPanel.isVisible && (except.isEmpty || !"Countdown Panel".local.contains(except)) {
        cancelActiveCountdown(reason: "closed")
    }
    var closedAreaSelector = false
    for w in NSApp.windows where transientTitles.contains(w.title) {
        if !except.isEmpty && w.title.contains(except) { continue }
        w.close()
        if w.title == "Area Selector".local || w.title == "Start Recording".local {
            closedAreaSelector = true
        }
        if w.title == "Area Selector".local || w.title == "Start Recording".local
            || w.title == windowStartBarTitle || w.title == "Area Overlayer".local
            || w.title == "Screen Cover" || w.title == "Mask Window"
            || w.title == "Countdown Panel".local {
            w.contentView = nil
        }
    }
    if closedAreaSelector && !isSwitchingAreaSelectorScreen {
        AppDelegate.shared.stopAreaSelectorScreenMonitor()
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }
}

func findNSSplitVIew(view: NSView?) -> NSSplitView? {
    var queue = [NSView]()
    if let root = view { queue.append(root) }
    
    while !queue.isEmpty {
        let current = queue.removeFirst()
        if current is NSSplitView { return current as? NSSplitView }
        for subview in current.subviews { queue.append(subview) }
    }
    return nil
}

func getStatusBarWidth(forceExpanded: Bool = false) -> CGFloat {
    @AppStorage("miniStatusBar") var miniStatusBar: Bool = false
    let mini = forceExpanded ? false : miniStatusBar
    var width = 158.0
    switch SCContext.streamType {
    case nil: width = mini ? 36.0 : 36.0
    case .idevice: width = mini ? 68.0 : 138.0
    case .systemaudio: width = mini ? 68.0 : 114.0
    case .window, .windows: width = mini ? 78.0 : 114.0
    default: width = mini ? 78.0 : 158.0
    }
    if SCContext.streamType != nil && SCContext.streamType != .idevice {
        if !mini {
            width += 20.0
        }
        if SCContext.recMic {
            width += mini ? 20.0 : 38.0
        } else if SCContext.streamType == .systemaudio {
            width += mini ? 18.0 : 34.0
        }
    }
    if forceExpanded && SCContext.streamType != nil {
        width += 24.0
    }
    return width
}

func process(path: String, arguments: [String]) -> String? {
    let task = Process()
    task.launchPath = path
    task.arguments = arguments
    task.standardError = Pipe()
    
    let outputPipe = Pipe()
    defer {
        outputPipe.fileHandleForReading.closeFile()
    }
    task.standardOutput = outputPipe
    
    do {
        try task.run()
    } catch let error {
        print("\(error.localizedDescription)")
        return nil
    }
    
    let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
    let output = String(decoding: outputData, as: UTF8.self)
    
    if output.isEmpty {
        return nil
    }
    
    return output.trimmingCharacters(in: .newlines)
}

func tips(_ message: String, title: String? = nil, id: String, buttonTitle: String = "OK", switchButton: Bool = false, width: Int? = nil, action: (() -> Void)? = nil) {
    let never = (ud.object(forKey: "neverRemindMe") as? [String]) ?? []
    if !never.contains(id) {
        if switchButton {
            let alert = createAlert(title: title ?? Bundle.main.appName + " Tips".local, message: message, button1: buttonTitle, button2: "Don't remind me again", width: width).runModal()
            if alert == .alertSecondButtonReturn { ud.setValue(never + [id], forKey: "neverRemindMe") }
            if alert == .alertFirstButtonReturn { action?() }
        } else {
            let alert = createAlert(title: title ?? Bundle.main.appName + " Tips".local, message: message, button1: "Don't remind me again", button2: buttonTitle, width: width).runModal()
            if alert == .alertFirstButtonReturn { ud.setValue(never + [id], forKey: "neverRemindMe") }
            if alert == .alertSecondButtonReturn { action?() }
        }
    }
}

func createAlert(level: NSAlert.Style = .warning, title: String, message: String, button1: String, button2: String = "", width: Int? = nil) -> NSAlert {
    let alert = NSAlert()
    alert.messageText = title.local
    alert.informativeText = message.local
    alert.addButton(withTitle: button1.local)
    if button2 != "" { alert.addButton(withTitle: button2.local) }
    alert.alertStyle = level
    if let width = width {
        alert.accessoryView = NSView(frame: NSMakeRect(0, 0, Double(width), 0))
    }
    return alert
}

func showAlertSyncOnMainThread(level: NSAlert.Style = .warning, title: String, message: String, button1: String, button2: String = "", width: Int? = nil) -> NSApplication.ModalResponse {
    // 已在主线程（例如 AppDelegate 是 @MainActor，record() 就跑在主线程）时直接弹窗：
    // 否则 main.async + 等待信号量会让主线程等自己，整个 App 卡死。
    if Thread.isMainThread {
        return createAlert(level: level, title: title, message: message, button1: button1, button2: button2, width: width).runModal()
    }
    var response: NSApplication.ModalResponse = .abort
    let semaphore = DispatchSemaphore(value: 0)
    
    DispatchQueue.main.async {
        let alert = createAlert(level: level, title: title, message: message, button1: button1, button2: button2, width: width)
        response = alert.runModal()
        semaphore.signal()
    }
    
    semaphore.wait()
    return response
}

extension Bundle {
    var appName: String {
        let appName = self.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                     ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
                     ?? "Unknown App Name"
        return appName
    }
}

extension String {
    var local: String { return NSLocalizedString(self, comment: "") }
    var deletingPathExtension: String {
        return (self as NSString).deletingPathExtension
    }
    var pathExtension: String {
        return (self as NSString).pathExtension
    }
    var lastPathComponent: String {
        return (self as NSString).lastPathComponent
    }
    var url: URL { return URL(fileURLWithPath: self) }
}

extension NSMenuItem {
    func performAction() {
        guard let menu else {
            return
        }
        menu.performActionForItem(at: menu.index(of: self))
    }
}

extension NSImage {
    /// Captures the screen (all windows except our own).
    /// - Parameter cocoaRect: area to capture in Cocoa global coordinates (bottom-left origin
    ///   of the primary display). `nil` captures everything (`CGRect.infinite`).
    static func createScreenShot(cocoaRect: NSRect? = nil, primaryHeight: CGFloat? = nil) -> NSImage? {
        let excludedAppBundleIDs = ["com.33to9.TinyRecorder"]
        var exclusionPIDs = [Int]()
        for app in NSWorkspace.shared.runningApplications {
            if excludedAppBundleIDs.contains(app.bundleIdentifier ?? "") {
                exclusionPIDs.append(Int(app.processIdentifier))
            }
        }
        
        let windowDescriptions = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        var windowIDs = [CGWindowID]()
        for windowDict in windowDescriptions {
            if let windowProcessID = windowDict[kCGWindowOwnerPID as String] as? Int,
               !exclusionPIDs.contains(windowProcessID),
               let windowID = windowDict[kCGWindowNumber as String] as? CGWindowID {
                windowIDs.append(windowID)
            }
        }
        let pointer = UnsafeMutablePointer<UnsafeRawPointer?>.allocate(capacity: windowIDs.count)
        for (index, window) in windowIDs.enumerated() { pointer[index] = UnsafeRawPointer(bitPattern: UInt(window)) }
        let cWindowIDArray: CFArray = CFArrayCreate(kCFAllocatorDefault, pointer, windowIDs.count, nil)

        pointer.deallocate()

        var bounds = CGRect.infinite
        let resolvedPrimaryHeight = primaryHeight ?? (Thread.isMainThread ? NSScreen.screens.first?.frame.height : nil)
        if let r = cocoaRect, let h = resolvedPrimaryHeight {
            // Cocoa (bottom-left origin) -> CG global (top-left origin of the primary display)
            bounds = CGRect(x: r.origin.x, y: h - r.origin.y - r.height, width: r.width, height: r.height)
        }
        guard let imageRef = CGImage(windowListFromArrayScreenBounds: bounds, windowArray: cWindowIDArray, imageOption: []) else {
            print("No image available")
            return nil
        }
        if let r = cocoaRect {
            return NSImage(cgImage: imageRef, size: r.size)
        }
        let factor = SCContext.getScreenWithMouse()?.backingScaleFactor ?? 1.0
        return NSImage(cgImage: imageRef, size: NSSize(width: CGFloat(imageRef.width)/factor, height: CGFloat(imageRef.height)/factor))
    }
    
    func saveToFile(_ url: URL, type: NSBitmapImageRep.FileType = .png) {
        if let tiffData = self.tiffRepresentation,
           let imageRep = NSBitmapImageRep(data: tiffData) {
            let pngData = imageRep.representation(using: type, properties: [:])
            do {
                try pngData?.write(to: url)
            } catch {
                print("Error saving image: \(error.localizedDescription)")
            }
        }
    }
    
    func trim(rect: CGRect) -> NSImage {
        let result = NSImage(size: rect.size)
        result.lockFocus()

        let destRect = CGRect(origin: .zero, size: result.size)
        self.draw(in: destRect, from: rect, operation: .copy, fraction: 1.0)

        result.unlockFocus()
        return result
    }
}

class NNSWindow: NSWindow {
    override var canBecomeKey: Bool {
        return true
    }
}

struct FixedLengthArray<T> {
    private var array: [T] = []
    private let maxLength: Int

    init(maxLength: Int) {
        self.maxLength = maxLength
    }

    mutating func append(_ element: T) {
        if array.count >= maxLength {
            array.removeFirst()
        }
        array.append(element)
    }

    func getArray() -> [T] {
        return array
    }
}

extension utsname {
    static var sMachine: String {
        var utsname = utsname()
        uname(&utsname)
        return withUnsafePointer(to: &utsname.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(_SYS_NAMELEN)) {
                String(cString: $0)
            }
        }
    }
    static var isAppleSilicon: Bool {
        sMachine == "arm64"
    }
}

enum AudioQuality: Int { case normal = 128, good = 192, high = 256, extreme = 320 }

enum AudioFormat: String { case aac, alac, flac, opus, mp3 }

enum VideoFormat: String { case mov, mp4 }

enum PixFormat: String { case delault, yuv420p8v, yuv420p8f, yuv420p10v, yuv420p10f, bgra32 }

enum ColSpace: String { case delault, srgb, p3, bt709, bt2020 }

enum Encoder: String { case h264, h265 }

enum StreamType: Int { case screen, window, windows, application, screenarea, systemaudio, idevice, camera }

enum BackgroundType: String { case wallpaper, clear, black, white, red, green, yellow, orange, gray, blue, custom }