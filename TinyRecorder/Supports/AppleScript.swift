//
//  AppleScript.swift
//  TinyRecorder
//
//  Created by apple on 2024/9/23.
//

import Foundation
import AppKit
import SwiftUI
import ScreenCaptureKit
import AVFoundation
import CoreText
import UniformTypeIdentifiers

// The classes below are referenced by name from Scriptable.sdef (<cocoa class="..."/>).
// @objc(...) gives them stable, module-independent Objective-C names, so scripting keeps
// working regardless of the Swift module name.

extension NSScriptCommand {
    /// Arguments of the command (empty when none were evaluated).
    var scriptArgs: [String: Any] { evaluatedArguments ?? [:] }

    /// Reports an error back to the calling script instead of showing a modal alert
    /// inside the Apple Event handler.
    func scriptFail(_ message: String) -> Any? {
        scriptErrorNumber = -10000 // errAEEventFailed
        scriptErrorString = message
        return nil
    }

    /// Cancels a countdown that hasn't started recording yet. CountdownView skips its action
    /// once the panel is hidden. Returns true if there was one.
    func cancelPendingCountdown() -> Bool {
        cancelActiveCountdown(reason: "script")
    }

    /// Common precondition for the recording commands. Returns an error message if the
    /// command can't run now, nil otherwise. `request`: the command records right away (not
    /// through a picker), so it is a recording request (statistics).
    func scriptRecordingPrecondition(request: StreamType? = nil) -> String? {
        // streamType 覆盖 iPhone/iPad 录制（没有 SCStream）和正在启动中的录制
        if SCContext.streamType != nil { return "Already recording!".local }
        // A recording is counting down and about to start; a second one would race it.
        if countdownPanel.isVisible { return "Already recording!".local }
        // The tinyrecorder command passes the hidden client "cli" parameter; only that value
        // is recognised, so a script can't put arbitrary text into the statistics.
        let source = scriptArgs["client"] as? String == "cli" ? "cli" : "script"
        if let request {
            Analytics.recordingSource = source
            Analytics.recordingRequested(request)
        }
        if !CGPreflightScreenCaptureAccess() {
            if request != nil { Analytics.recordingBlocked(reason: "screenPermission", step: "permission", type: request) }
            DispatchQueue.main.async { AppDelegate.shared.showScreenPermissionGuide() }
            return "Screen Recording Permission".local
        }
        // For the picker the command opens
        if request == nil { Analytics.recordingSource = source }
        return nil
    }

    /// Ends a command suspended with suspendExecution(): reports `error` to the script, or
    /// returns `result`. Main thread.
    func resume(error: String? = nil, result: Any? = nil) {
        if let error {
            scriptErrorNumber = -10000 // errAEEventFailed
            scriptErrorString = error
        }
        resumeExecution(withResult: result)
    }

    /// Runs a recording command: checks the preconditions, refreshes the screens and windows,
    /// then runs `start` on the main queue. `start` returns an error message, or nil once the
    /// countdown, the recording or a selector window is on its way. Errors go back to the
    /// script instead of an alert, so a script (or an AI agent driving it) never waits on a
    /// dialog nobody sees.
    func runRecordingCommand(request: StreamType? = nil, _ start: @escaping () -> String?) -> Any? {
        if let error = scriptRecordingPrecondition(request: request) { return scriptFail(error) }
        suspendExecution()
        SCContext.refreshAvailableContent { ok in
            DispatchQueue.main.async {
                guard ok else {
                    if request != nil { Analytics.startFailed(step: "content", type: request, error: SCContext.lastContentError) }
                    Analytics.recordingSource = nil
                    self.resume(error: "Couldn't read the screens and windows. Check the Screen Recording permission.")
                    return
                }
                // Re-check after the async refresh in case another recording or countdown started meanwhile.
                if SCContext.streamType != nil || countdownPanel.isVisible {
                    if request != nil { Analytics.recordingCancelled(step: "starting", reason: "superseded") }
                    Analytics.recordingSource = nil
                    self.resume(error: "Already recording!".local)
                    return
                }
                let error = self.scriptCountdownError ?? start()
                // Nothing will start, so don't let this command's source tag the next recording.
                if error != nil {
                    // The arguments don't fit (no such window, invalid output path…)
                    if request != nil { Analytics.recordingBlocked(reason: "invalidRequest", step: "request", type: request) }
                    Analytics.recordingSource = nil
                }
                self.resume(error: error)
            }
        }
        return nil
    }

    /// Validates the optional "countdown" argument (0...99 seconds).
    var scriptCountdownError: String? {
        guard let c = scriptArgs["countdown"] as? Int else { return nil }
        return (0...99).contains(c) ? nil : "Invalid countdown! Allowed values: 0 to 99 seconds"
    }

    /// "countdown" argument: seconds to count down before recording, instead of the setting.
    var scriptCountdown: Int? { (scriptArgs["countdown"] as? Int).map { min(99, max(0, $0)) } }

    /// "showing preview false": no preview, trimmer or "completed" notification after saving,
    /// so nothing covers the screen for the script's next screenshot or recording.
    var scriptQuiet: Bool { scriptArgs["preview"] as? Bool == false }

    /// The "saving to" argument of a recording command, checked: the path without its
    /// extension (TinyRecorder adds it), nil if there is none, or an error message.
    func scriptRecordingOutput(audio: Bool = false, mic: Bool = false) -> (base: String?, error: String?) {
        guard let raw = scriptArgs["output"] as? String, !raw.isEmpty else { return (nil, nil) }
        let ext = ScriptTargets.recordingExtension(audio: audio, mic: mic)
        let (path, error) = ScriptTargets.outputPath(raw, allowed: [ext])
        return (path.map { ($0 as NSString).deletingPathExtension }, error)
    }
}

/// Helpers for the commands that find, list or capture screens and windows by script.
enum ScriptTargets {
    /// Display number N (1-based, the order "record screen numbered N" uses); 1 if nil.
    static func display(_ number: Int?) -> SCDisplay? {
        guard let displays = SCContext.availableContent?.displays else { return nil }
        let n = number ?? 1
        return displays.indices.contains(n - 1) ? displays[n - 1] : nil
    }

    /// Number of the display a window is (mostly) on, 1-based.
    static func displayNumber(of frame: CGRect) -> Int? {
        guard let displays = SCContext.availableContent?.displays else { return nil }
        let best = displays.enumerated().max { a, b in
            area(a.element.frame.intersection(frame)) < area(b.element.frame.intersection(frame))
        }
        guard let best, area(best.element.frame.intersection(frame)) > 0 else { return nil }
        return best.offset + 1
    }

    private static func area(_ r: CGRect) -> CGFloat { r.isNull ? 0 : r.width * r.height }

    /// Windows a script can pick: the same ones the window picker shows, with a title.
    static func windows(app: String? = nil) -> [SCWindow] {
        SCContext.getWindows().filter {
            guard let title = $0.title, !title.isEmpty else { return false }
            return app == nil || $0.owningApplication?.applicationName == app
        }
    }

    /// Finds one window by ID, or by exact title (and app). Returns it or an error message.
    static func window(id: Int?, title: String?, app: String?) -> (SCWindow?, String?) {
        guard let content = SCContext.availableContent else { return (nil, "Couldn't read the screens and windows.") }
        if let id {
            guard let targetID = CGWindowID(exactly: id),
                  let w = SCContext.getWindows().first(where: { $0.windowID == targetID })
                    ?? content.windows.first(where: { $0.windowID == targetID }) else {
                return (nil, "No window with ID \(id). Run \"tinyrecorder list windows\" for the current IDs.")
            }
            return (w, nil)
        }
        guard let title else { return (nil, nil) }
        let found = windows(app: app).filter { $0.title == title }
        if found.isEmpty { return (nil, "No such window!".local) }
        if found.count > 1 {
            return (nil, "Several windows have this title. Pick one by its ID (see \"tinyrecorder list windows\").")
        }
        return (found[0], nil)
    }

    /// Parses "x,y,width,height" (points, from the display's top-left corner) and checks it
    /// fits on the display. Returns the rectangle or an error message.
    static func rect(_ text: String, on display: SCDisplay) -> (CGRect?, String?) {
        let parts = text.split(separator: ",").map { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count == 4, let x = parts[0], let y = parts[1], let w = parts[2], let h = parts[3] else {
            return (nil, "The area must be x,y,width,height in whole points, e.g. 100,100,1280,720.")
        }
        guard w >= 16, h >= 16 else { return (nil, "The area must be at least 16 × 16 points.") }
        let size = display.frame.size
        guard x >= 0, y >= 0, CGFloat(x) + CGFloat(w) <= size.width, CGFloat(y) + CGFloat(h) <= size.height else {
            return (nil, "The area doesn't fit on the display, which is \(Int(size.width)) × \(Int(size.height)) points.")
        }
        return (CGRect(x: x, y: y, width: w, height: h), nil)
    }

    /// Extension of the file the next recording is saved as.
    static func recordingExtension(audio: Bool, mic: Bool) -> String {
        guard audio else { return ud.string(forKey: "videoFormat") ?? VideoFormat.mp4.rawValue }
        if mic && !ud.bool(forKey: "remuxAudio") { return "qma" }
        switch ud.string(forKey: "audioFormat") {
        case AudioFormat.flac.rawValue: return "flac"
        case AudioFormat.opus.rawValue: return "caf"
        case AudioFormat.mp3.rawValue: return "mp3"
        default: return "m4a"
        }
    }

    /// Writes the image as PNG, or JPEG for .jpg/.jpeg. Returns an error message.
    static func writeImage(_ image: CGImage, to path: String) -> String? {
        let ext = (path as NSString).pathExtension.lowercased()
        let type = (ext == "jpg" || ext == "jpeg") ? UTType.jpeg : UTType.png
        guard let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, type.identifier as CFString, 1, nil) else {
            return "Couldn't create the file \(path)"
        }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? nil : "Couldn't write the file \(path)"
    }

    /// A JSON array of strings or objects, for the commands' "json" option.
    static func json(_ value: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    private static let mediaExtensions: Set<String> = ["mp4", "mov", "m4a", "mp3", "caf", "ogg", "flac", "qma", "png", "jpg", "jpeg", "heic"]

    /// Checks an output path from a script: absolute, in an existing folder, nothing there yet.
    /// `allowed` are the extensions the file may have; the first is added when there is none.
    /// Returns the full path or an error message.
    static func outputPath(_ raw: String, allowed: [String]) -> (String?, String?) {
        if raw.hasSuffix("/") {
            return (nil, "The output path must be a file path, not a folder: \(raw)")
        }
        let expanded = (raw as NSString).expandingTildeInPath
        guard expanded.hasPrefix("/") else { return (nil, "The output path must be absolute: \(raw)") }
        var existingIsDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: expanded, isDirectory: &existingIsDir), existingIsDir.boolValue {
            return (nil, "The output path must be a file path, not a folder: \(raw)")
        }
        var path = URL(fileURLWithPath: expanded).standardizedFileURL.path
        let ext = (path as NSString).pathExtension.lowercased()
        if !mediaExtensions.contains(ext) {
            path += "." + allowed[0]
        } else if !allowed.contains(ext) {
            let list = allowed.map { "." + $0 }.joined(separator: " or ")
            return (nil, "The output file must end in \(list) (the current format), not .\(ext).")
        }
        let folder = (path as NSString).deletingLastPathComponent
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder, isDirectory: &isDir), isDir.boolValue else {
            return (nil, "The output folder doesn't exist: \(folder)")
        }
        guard FileManager.default.isWritableFile(atPath: folder) else {
            return (nil, "The output folder isn't writable: \(folder)")
        }
        if FileManager.default.fileExists(atPath: path) { return (nil, "A file already exists at \(path)") }
        return (path, nil)
    }
}

@objc(selectScreen)
class selectScreen: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        let index = scriptArgs["index"] as? Int
        return runRecordingCommand(request: index != nil ? .screen : nil) {
            closeAllWindow()
            guard let index else {
                AppDelegate.shared.createNewWindow(view: ScreenSelector(), title: "Screen Selector".local)
                return nil
            }
            guard let screens = SCContext.availableContent?.displays, screens.indices.contains(index - 1) else {
                return "Invalid screen number!".local
            }
            let screen = screens[index - 1]
            let output = self.scriptRecordingOutput()
            if let error = output.error { return error }
            SCContext.lastPrepError = nil
            AppDelegate.shared.createCountdownPanel(screen: screen, seconds: self.scriptCountdown) {
                SCContext.autoStop = 0
                SCContext.nextOutputBase = output.base
                SCContext.nextQuiet = self.scriptQuiet
                SCContext.nextFromScript = true
                AppDelegate.shared.prepRecord(type: "display", screens: screen, windows: nil, applications: nil)
            }
            return SCContext.lastPrepError
        }
    }
}

@objc(selectArea)
class selectArea: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        let rectText = scriptArgs["rect"] as? String
        let displayNumber = scriptArgs["display"] as? Int
        return runRecordingCommand(request: rectText != nil ? .screenarea : nil) {
            closeAllWindow()
            guard let rectText else {
                if displayNumber != nil || self.scriptArgs["output"] != nil {
                    return "Give the area as a rectangle too, or drag it with the mouse without other options."
                }
                DispatchQueue.main.async { AppDelegate.shared.startAreaSelection() }
                return nil
            }
            guard let screen = ScriptTargets.display(displayNumber), let nsScreen = screen.nsScreen else {
                return "Invalid screen number!".local
            }
            let (rect, error) = ScriptTargets.rect(rectText, on: screen)
            guard let rect else { return error }
            let output = self.scriptRecordingOutput()
            if let error = output.error { return error }
            // screenArea is measured from the display's bottom-left corner.
            SCContext.screenArea = NSRect(x: rect.minX, y: screen.frame.height - rect.maxY, width: rect.width, height: rect.height)
            // The same dashed frame around the area as when it's picked with the mouse.
            let frame = NSRect(x: nsScreen.frame.minX + rect.minX - 4, y: nsScreen.frame.maxY - rect.maxY - 4,
                               width: rect.width + 8, height: rect.height + 8)
            let overlay = NSWindow(contentRect: frame, styleMask: [.fullSizeContentView], backing: .buffered, defer: false)
            overlay.hasShadow = false
            overlay.level = .screenSaver
            overlay.ignoresMouseEvents = true
            overlay.isReleasedWhenClosed = false
            overlay.title = "Area Overlayer".local
            overlay.backgroundColor = .clear
            overlay.contentView = NSHostingView(rootView: DashWindow())
            overlay.orderFront(nil)
            SCContext.lastPrepError = nil
            AppDelegate.shared.createCountdownPanel(screen: screen, seconds: self.scriptCountdown) {
                SCContext.autoStop = 0
                SCContext.nextOutputBase = output.base
                SCContext.nextQuiet = self.scriptQuiet
                SCContext.nextFromScript = true
                AppDelegate.shared.prepRecord(type: "area", screens: screen, windows: nil, applications: nil)
            }
            return SCContext.lastPrepError
        }
    }
}

@objc(selectApps)
class selectApps: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        let name = scriptArgs["name"] as? String
        return runRecordingCommand(request: name != nil ? .application : nil) {
            closeAllWindow()
            guard let name else {
                AppDelegate.shared.createNewWindow(view: AppSelector(), title: "App Selector".local)
                return nil
            }
            guard let content = SCContext.availableContent else { return "Couldn't read the screens and windows." }
            guard let app = content.applications.first(where: { $0.applicationName == name }) else {
                return "No such application!".local
            }
            let windows = content.windows.filter {
                guard let title = $0.title else { return false }
                return $0.owningApplication?.processID == app.processID
                    && !title.contains("Item-0")
                    && title != "Window"
                    && $0.frame.width > 40
                    && $0.frame.height > 40
            }
            var s = [SCDisplay]()
            for screen in content.displays {
                for w in windows where NSIntersectsRect(screen.frame, w.frame) && !s.contains(screen) { s.append(screen) }
            }
            if s.isEmpty { return "This application has no windows!".local }
            if s.count != 1 {
                AppDelegate.shared.createNewWindow(view: AppSelector(), title: "App Selector".local)
                return "This app exists in multiple screens, please select it manually!".local
            }
            let output = self.scriptRecordingOutput()
            if let error = output.error { return error }
            SCContext.lastPrepError = nil
            AppDelegate.shared.createCountdownPanel(screen: s[0], seconds: self.scriptCountdown) {
                SCContext.autoStop = 0
                SCContext.nextOutputBase = output.base
                SCContext.nextQuiet = self.scriptQuiet
                SCContext.nextFromScript = true
                AppDelegate.shared.prepRecord(type: "application", screens: s[0], windows: nil, applications: [app])
            }
            return SCContext.lastPrepError
        }
    }
}

@objc(selectWindows)
class selectWindows: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        let title = scriptArgs["title"] as? String
        let appName = scriptArgs["app"] as? String
        let windowID = scriptArgs["id"] as? Int
        return runRecordingCommand(request: title != nil || windowID != nil ? .window : nil) {
            closeAllWindow()
            guard title != nil || windowID != nil else {
                AppDelegate.shared.createNewWindow(view: WinSelector(), title: "Window Selector".local)
                return nil
            }
            guard let content = SCContext.availableContent else { return "Couldn't read the screens and windows." }
            let (found, error) = ScriptTargets.window(id: windowID, title: title, app: appName)
            guard let window = found else { return error }
            let output = self.scriptRecordingOutput()
            if let error = output.error { return error }
            let s = content.displays.filter { NSIntersectsRect($0.frame, window.frame) }
            if s.isEmpty { return "Unable to find the screen this window belongs to!".local }
            // Show the countdown on the pointer's screen if the window is on it, else on
            // the window's screen.
            let countdownScreen = SCContext.getSCDisplayWithMouse().flatMap { s.contains($0) ? $0 : nil } ?? s[0]
            SCContext.lastPrepError = nil
            AppDelegate.shared.createCountdownPanel(screen: countdownScreen, seconds: self.scriptCountdown) {
                SCContext.autoStop = 0
                SCContext.nextOutputBase = output.base
                SCContext.nextQuiet = self.scriptQuiet
                SCContext.nextFromScript = true
                AppDelegate.shared.prepRecord(type: "window", screens: s[0], windows: [window], applications: nil)
            }
            return SCContext.lastPrepError
        }
    }
}

@objc(recordAudio)
class recordAudio: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        guard #available(macOS 13, *) else {
            return scriptFail("System audio recording needs macOS 13 or later.")
        }
        let mic = scriptArgs["mic"] as? Bool
        return runRecordingCommand(request: .systemaudio) {
            let m = UserDefaults.standard.bool(forKey: "recordMic")
            let output = self.scriptRecordingOutput(audio: true, mic: mic ?? m)
            if let error = output.error { return error }
            guard let display = SCContext.getSCDisplayWithMouse() ?? ScriptTargets.display(1) else {
                return "Invalid screen number!".local
            }
            closeAllWindow()
            SCContext.lastPrepError = nil
            AppDelegate.shared.createCountdownPanel(screen: display, seconds: self.scriptCountdown) {
                SCContext.autoStop = 0
                SCContext.nextOutputBase = output.base
                SCContext.nextQuiet = self.scriptQuiet
                SCContext.nextFromScript = true
                SCContext.nextMicOverride = mic
                AppDelegate.shared.prepRecord(type: "audio", screens: display, windows: nil, applications: nil)
            }
            return SCContext.lastPrepError
        }
    }
}

// Stop / pause / resume / discard, so a script can run a whole recording (#128)

@objc(stopRecordingCommand)
class stopRecordingCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        if SCContext.streamType == nil {
            // Stopping during the countdown cancels the recording before it starts.
            return cancelPendingCountdown() ? nil : scriptFail("Not recording.")
        }
        if SCContext.streamType != .idevice && SCContext.stream == nil {
            return scriptFail("The recording is still starting. Try again in a moment.")
        }
        guard scriptArgs["wait"] as? Bool == true else {
            DispatchQueue.main.async { stopActiveRecording(reason: "script") }
            return nil
        }
        // "with waiting until saved": answer with the saved file once it's written (and mixed
        // or converted), or with the error if saving failed.
        guard let id = Analytics.recordingID else {
            return scriptFail("The recording is still starting. Try again in a moment.")
        }
        suspendExecution()
        SCContext.whenSaved(recordingID: id) { file, error in
            self.resume(error: error, result: file?.path)
        }
        DispatchQueue.main.async { stopActiveRecording(reason: "script") }
        return nil
    }
}

/// "recording status": what TinyRecorder is doing, for scripts and agents that need to check
/// before or while they drive a recording.
@objc(recordingStatusCommand)
class recordingStatusCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        guard let type = SCContext.streamType else {
            return ["state": countdownPanel.isVisible ? "countdown" : "idle"] as NSDictionary
        }
        let state: String
        let elapsed: TimeInterval
        if SCContext.isPaused {
            state = "paused"
            elapsed = SCContext.elapsedRecordingSeconds()
        } else if SCContext.startUptime != nil {
            state = "recording"
            elapsed = SCContext.elapsedRecordingSeconds()
        } else {
            state = "starting"
            elapsed = 0
        }
        return ["state": state, "kind": String(describing: type), "elapsed": (elapsed * 10).rounded() / 10] as NSDictionary
    }
}

@objc(pauseRecordingCommand)
class pauseRecordingCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        if SCContext.streamType == .idevice { return scriptFail("Pause is not supported for mobile device recordings.") }
        if SCContext.stream == nil { return scriptFail("Not recording.") }
        if !SCContext.isPaused { SCContext.pauseRecording() }
        return nil
    }
}

@objc(resumeRecordingCommand)
class resumeRecordingCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        if SCContext.streamType == .idevice { return scriptFail("Resume is not supported for mobile device recordings.") }
        if SCContext.stream == nil { return scriptFail("Not recording.") }
        if SCContext.isPaused { SCContext.pauseRecording() }
        return nil
    }
}

@objc(discardRecordingCommand)
class discardRecordingCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        if SCContext.streamType == .idevice { return scriptFail("Discard is not supported for mobile device recordings.") }
        return discardActiveRecording() ? nil : scriptFail("Not recording.")
    }
}

@objc(setPreferences)
class setPreferences: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        if SCContext.streamType != nil || countdownPanel.isVisible { return scriptFail("Already recording!".local) }
        let args = scriptArgs
        // Validate every option before mutating any UserDefaults so invalid calls are atomic.
        let fps = args["fps"] as? Int
        if let fps, ![240, 144, 120, 90, 60, 30, 24, 15, 10].contains(fps) {
            return scriptFail("Invalid frame rate! Allowed values: 240, 144, 120, 90, 60, 30, 24, 15, 10")
        }
        let alphaEnabled = UserDefaults.standard.bool(forKey: "withAlpha")
        let currentHDR = UserDefaults.standard.bool(forKey: "recordHDR")
        let hdr = args["hdr"] as? Bool
        let effectiveHDR = hdr ?? currentHDR
        let format = (args["format"] as? String)?.lowercased()
        if let format, VideoFormat(rawValue: format) == nil {
            return scriptFail("Invalid file format! Allowed values: mp4, mov")
        }
        if alphaEnabled && format == VideoFormat.mp4.rawValue {
            return scriptFail("Cannot use MP4 while Recording with Alpha Channel is enabled (MOV is required).")
        }
        let codec = (args["codec"] as? String)?.lowercased().replacingOccurrences(of: ".", with: "")
        if let codec, Encoder(rawValue: codec) == nil {
            return scriptFail("Invalid video codec! Allowed values: h264, h265")
        }
        if alphaEnabled && codec == Encoder.h264.rawValue {
            return scriptFail("Cannot use H.264 while Recording with Alpha Channel is enabled (H.265 is required).")
        }
        if effectiveHDR && codec == Encoder.h264.rawValue {
            return scriptFail("Cannot use H.264 while HDR recording is enabled (H.265 is required).")
        }
        let countdown = args["countdown"] as? Int
        if let countdown, !(0...99).contains(countdown) {
            return scriptFail("Invalid countdown! Allowed values: 0 to 99 seconds")
        }
        let quality = args["quality"] as? Int
        if let quality, ![1, 2, 3].contains(quality) {
            return scriptFail("Invalid quality! Allowed values: 1 (low), 2 (medium), 3 (high)")
        }
        let micname = args["micname"] as? String
        if let micname {
            let validMics = SCContext.getMicrophone().map { $0.localizedName }
            if micname != "default" && !validMics.contains(micname) {
                return scriptFail("No microphone named \"\(micname)\". Use \"default\" or a connected input device name.")
            }
        }
        var validatedFolder: String? = nil
        if let folder = args["folder"] as? String {
            let path = (folder as NSString).expandingTildeInPath
            guard path.hasPrefix("/") else {
                return scriptFail("The save folder must be an absolute path: \(folder)")
            }
            let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: normalized, isDirectory: &isDir), isDir.boolValue else {
                return scriptFail("The save folder doesn't exist: \(normalized)")
            }
            guard FileManager.default.isWritableFile(atPath: normalized) else {
                return scriptFail("The save folder isn't writable: \(normalized)")
            }
            validatedFolder = normalized
        }
        if let hdr, hdr {
            if alphaEnabled {
                return scriptFail("Cannot enable HDR while Recording with Alpha Channel is enabled.")
            }
            guard #available(macOS 15.0, *) else {
                return scriptFail("HDR recording needs macOS 15 or later.")
            }
            guard hevcHardwareEncoderAvailable else {
                return scriptFail("This Mac doesn't have a hardware H.265 encoder required for HDR recording.")
            }
        }

        // All inputs validated — commit changes.
        if let countdown { UserDefaults.standard.set(countdown, forKey: "countdown") }
        if let preview = args["preview"] as? Bool { UserDefaults.standard.set(preview, forKey: "showPreview") }
        if let format { UserDefaults.standard.set(format, forKey: "videoFormat") }
        if let codec { UserDefaults.standard.set(codec, forKey: "encoder") }
        if let hires = args["hires"] as? Bool { UserDefaults.standard.set(hires ? 2 : 1, forKey: "highRes") }
        if let fps { UserDefaults.standard.set(fps, forKey: "frameRate") }
        if let cursor = args["cursor"] as? Bool { UserDefaults.standard.set(cursor, forKey: "showMouse") }
        if let sound = args["sound"] as? Bool { UserDefaults.standard.set(sound, forKey: "recordWinSound") }
        if let microphone = args["microphone"] as? Bool { UserDefaults.standard.set(microphone, forKey: "recordMic") }
        if let quality {
            switch quality {
            case 1: UserDefaults.standard.set(0.3, forKey: "videoQuality")
            case 2: UserDefaults.standard.set(0.7, forKey: "videoQuality")
            default: UserDefaults.standard.set(1.0, forKey: "videoQuality")
            }
        }
        if let micname { UserDefaults.standard.set(micname, forKey: "micDevice") }
        if let validatedFolder { UserDefaults.standard.set(validatedFolder, forKey: "saveDirectory") }
        if let hdr {
            if #available(macOS 15.0, *) {
                UserDefaults.standard.set(hdr, forKey: "recordHDR")
                if hdr {
                    UserDefaults.standard.set(Encoder.h265.rawValue, forKey: "encoder")
                }
            } else if !hdr {
                UserDefaults.standard.set(false, forKey: "recordHDR")
            }
        }
        return nil
    }
}

/// "list targets": the displays, windows or apps a script can record, so an agent can look
/// before it picks one. Returns tab-separated lines with a header, or JSON.
@objc(listTargetsCommand)
class listTargetsCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        let kind = (scriptArgs["kind"] as? String ?? "displays").lowercased()
        let appName = scriptArgs["app"] as? String
        let json = scriptArgs["json"] as? Bool ?? false
        guard ["displays", "windows", "apps"].contains(kind) else {
            return scriptFail("Unknown kind \"\(kind)\". Use displays, windows or apps.")
        }
        guard CGPreflightScreenCaptureAccess() else {
            DispatchQueue.main.async { AppDelegate.shared.showScreenPermissionGuide() }
            return scriptFail("Screen Recording Permission".local)
        }
        suspendExecution()
        SCContext.refreshAvailableContent { ok in
            DispatchQueue.main.async {
                guard ok, let content = SCContext.availableContent else {
                    self.resume(error: "Couldn't read the screens and windows. Check the Screen Recording permission.")
                    return
                }
                let rows: [[(String, Any)]]
                switch kind {
                case "displays":
                    rows = content.displays.enumerated().map { (i, d) -> [(String, Any)] in [
                        ("number", i + 1),
                        ("name", d.nsScreen?.localizedName ?? "Display \(i + 1)"),
                        ("width", Int(d.frame.width)), ("height", Int(d.frame.height)),
                        ("x", Int(d.frame.minX)), ("y", Int(d.frame.minY)),
                        ("main", d.displayID == CGMainDisplayID()),
                    ] }
                case "windows":
                    rows = ScriptTargets.windows(app: appName).map { w -> [(String, Any)] in [
                        ("id", Int(w.windowID)),
                        ("app", w.owningApplication?.applicationName ?? ""),
                        ("title", w.title ?? ""),
                        ("display", ScriptTargets.displayNumber(of: w.frame) ?? 0),
                        ("width", Int(w.frame.width)), ("height", Int(w.frame.height)),
                        ("x", Int(w.frame.minX)), ("y", Int(w.frame.minY)),
                    ] }
                default:
                    let windows = ScriptTargets.windows(app: appName)
                    rows = SCContext.getApps().filter { appName == nil || $0.applicationName == appName }.map { a -> [(String, Any)] in
                        let own = windows.filter { $0.owningApplication == a }
                        return [("name", a.applicationName), ("bundle_id", a.bundleIdentifier), ("windows", own.count)]
                    }
                }
                self.resume(result: json ? Self.json(rows) : Self.table(rows))
            }
        }
        return nil
    }

    private static func json(_ rows: [[(String, Any)]]) -> String {
        let objects = rows.map { Dictionary($0, uniquingKeysWith: { a, _ in a }) }
        guard let data = try? JSONSerialization.data(withJSONObject: objects, options: [.sortedKeys]) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    private static func table(_ rows: [[(String, Any)]]) -> String {
        guard let first = rows.first else { return "" }
        func cell(_ v: Any) -> String {
            if let b = v as? Bool { return b ? "yes" : "no" }
            // Tabs and line breaks would break the columns, and "column" merges empty cells.
            let text = "\(v)".replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ")
            return text.isEmpty ? "-" : text
        }
        let header = first.map { $0.0.uppercased() }.joined(separator: "\t")
        return ([header] + rows.map { $0.map { cell($0.1) }.joined(separator: "\t") }).joined(separator: "\n")
    }
}

/// "take screenshot": saves a PNG (or JPEG) of a display, a window or an area and returns its
/// path. Uses TinyRecorder's Screen Recording permission, so the calling terminal needs none.
@objc(takeScreenshotCommand)
class takeScreenshotCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        // SCScreenshotManager and the filter's size and scale are macOS 14 APIs.
        guard #available(macOS 14.0, *) else { return scriptFail("Screenshots need macOS 14 or later.") }
        let args = scriptArgs
        let displayNumber = args["display"] as? Int
        let title = args["title"] as? String
        let appName = args["app"] as? String
        let windowID = args["id"] as? Int
        let rectText = args["rect"] as? String
        if (title != nil || windowID != nil) && (rectText != nil || displayNumber != nil) {
            return scriptFail("Take a screenshot of a window, or of a display or an area, not both.")
        }
        if appName != nil && title == nil { return scriptFail("Give the window's title too.") }
        guard CGPreflightScreenCaptureAccess() else {
            DispatchQueue.main.async { AppDelegate.shared.showScreenPermissionGuide() }
            return scriptFail("Screen Recording Permission".local)
        }
        // Check the path before anything is captured.
        var output: String?
        if let raw = args["output"] as? String, !raw.isEmpty {
            let (path, error) = ScriptTargets.outputPath(raw, allowed: ["png", "jpg", "jpeg"])
            guard let path else { return scriptFail(error ?? "Invalid output path.") }
            output = path
        }
        suspendExecution()
        SCContext.refreshAvailableContent { ok in
            DispatchQueue.main.async {
                guard ok, let content = SCContext.availableContent else {
                    self.resume(error: "Couldn't read the screens and windows. Check the Screen Recording permission.")
                    return
                }
                let filter: SCContentFilter
                let config = SCStreamConfiguration()
                if title != nil || windowID != nil {
                    let (found, error) = ScriptTargets.window(id: windowID, title: title, app: appName)
                    guard let window = found else { self.resume(error: error); return }
                    filter = SCContentFilter(desktopIndependentWindow: window)
                } else {
                    guard let display = ScriptTargets.display(displayNumber) else {
                        self.resume(error: "Invalid screen number!".local); return
                    }
                    // Leave TinyRecorder's own windows (the recording controls) out.
                    let own = content.windows.filter { $0.owningApplication?.bundleIdentifier == Bundle.main.bundleIdentifier }
                    filter = SCContentFilter(display: display, excludingWindows: own)
                    if #available(macOS 14.2, *) { filter.includeMenuBar = true }
                    if let rectText {
                        let (rect, error) = ScriptTargets.rect(rectText, on: display)
                        guard let rect else { self.resume(error: error); return }
                        config.sourceRect = rect
                    }
                }
                let size = config.sourceRect.isEmpty ? filter.contentRect.size : config.sourceRect.size
                config.width = Int(size.width * CGFloat(filter.pointPixelScale))
                config.height = Int(size.height * CGFloat(filter.pointPixelScale))
                config.showsCursor = false
                config.captureResolution = .best
                let path: String
                if let output {
                    path = output
                } else {
                    let dir = SCContext.resolvedSaveDirectory
                    do {
                        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
                    } catch {
                        self.resume(error: "Couldn't create the save folder \(dir): \(error.localizedDescription)")
                        return
                    }
                    let base = SCContext.getFilePath(capture: true)
                    var candidate = "\(base).png"
                    var suffix = 2
                    while FileManager.default.fileExists(atPath: candidate) {
                        candidate = "\(base) (\(suffix)).png"
                        suffix += 1
                    }
                    path = candidate
                }
                SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) { image, error in
                    DispatchQueue.main.async {
                        guard let image else {
                            self.resume(error: error?.localizedDescription ?? "Couldn't take the screenshot.")
                            return
                        }
                        if let error = ScriptTargets.writeImage(image, to: path) { self.resume(error: error); return }
                        self.resume(result: path)
                    }
                }
            }
        }
        return nil
    }

}

/// "diagnose": what TinyRecorder needs in order to work, and its current settings, for
/// "tinyrecorder doctor" and "tinyrecorder config --show". Each row has a kind ("check" or
/// "setting"), a status ("ok", "warning" or "error"; "info" for settings), a name and a value.
/// Returns tab-separated lines, or JSON.
@objc(diagnoseCommand)
class diagnoseCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        var rows: [[String: String]] = []
        func check(_ status: String, _ name: String, _ value: String) {
            rows.append(["kind": "check", "status": status, "name": name, "value": value])
        }
        func setting(_ name: String, _ value: String) {
            rows.append(["kind": "setting", "status": "info", "name": name, "value": value])
        }
        func onOff(_ key: String) -> String { ud.bool(forKey: key) ? "on" : "off" }

        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        if Bundle.main.bundlePath.contains("/AppTranslocation/") {
            check("warning", "app", "\(version), running from a temporary copy. Move TinyRecorder to the Applications folder and open it from there.")
        } else {
            check("ok", "app", "\(version) at \(Bundle.main.bundlePath)")
        }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osText = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        if os.majorVersion < 14 {
            check("warning", "macos", "\(osText). Screenshots need macOS 14 or later; recording works.")
        } else {
            check("ok", "macos", osText)
        }
        if CGPreflightScreenCaptureAccess() {
            check("ok", "screen-recording-permission", "granted")
        } else {
            check("error", "screen-recording-permission", "not granted. Turn on TinyRecorder in System Settings › Privacy & Security › Screen & System Audio Recording, then quit and reopen TinyRecorder.")
        }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: check("ok", "microphone-permission", "granted")
        case .notDetermined: check("warning", "microphone-permission", "not asked yet. Only needed to record the microphone; macOS asks the first time.")
        default: check("warning", "microphone-permission", "not granted. Only needed to record the microphone: System Settings › Privacy & Security › Microphone.")
        }
        let folder = ud.string(forKey: "saveDirectory") ?? ""
        var isDir: ObjCBool = false
        if folder.isEmpty {
            check("error", "save-folder", "not set. Choose one in Settings, or run: tinyrecorder config --folder PATH")
        } else if !FileManager.default.fileExists(atPath: folder, isDirectory: &isDir) {
            check("warning", "save-folder", "\(folder) doesn't exist yet; it is created when a recording starts.")
        } else if !isDir.boolValue {
            check("error", "save-folder", "\(folder) is a file, not a folder. Run: tinyrecorder config --folder PATH")
        } else if !FileManager.default.isWritableFile(atPath: folder) {
            check("error", "save-folder", "\(folder) can't be written to. Run: tinyrecorder config --folder PATH")
        } else {
            check("ok", "save-folder", folder)
        }
        if let type = SCContext.streamType {
            check("ok", "state", "recording (\(type))")
        } else {
            check("ok", "state", countdownPanel.isVisible ? "countdown" : "idle")
        }

        let withAlpha = ud.bool(forKey: "withAlpha")
        let hdrOn = ud.bool(forKey: "recordHDR")
        setting("format", withAlpha ? VideoFormat.mov.rawValue : (ud.string(forKey: "videoFormat") ?? "mp4"))
        setting("codec", (withAlpha || hdrOn) ? Encoder.h265.rawValue : (ud.string(forKey: "encoder") ?? "h264"))
        setting("fps", "\(ud.integer(forKey: "frameRate"))")
        let q = ud.double(forKey: "videoQuality")
        setting("quality", q < 0.5 ? "1" : (q < 0.9 ? "2" : "3"))
        setting("hires", ud.integer(forKey: "highRes") == 2 ? "on" : "off")
        setting("cursor", onOff("showMouse"))
        setting("sound", onOff("recordWinSound"))
        setting("mic", onOff("recordMic"))
        setting("mic-device", ud.string(forKey: "micDevice") ?? "default")
        setting("hdr", onOff("recordHDR"))
        setting("folder", folder)
        setting("countdown", "\(ud.integer(forKey: "countdown"))")
        setting("preview", onOff("showPreview"))
        setting("trim-after-recording", onOff("trimAfterRecord"))
        setting("b-frames", onOff("allowBFrames"))
        setting("with-alpha", onOff("withAlpha"))
        setting("remux-audio", onOff("remuxAudio"))
        setting("audio-format", ud.string(forKey: "audioFormat") ?? "aac")

        if scriptArgs["json"] as? Bool == true { return ScriptTargets.json(rows) }
        let clean = { (s: String) in s.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ") }
        return rows.map { r in ["kind", "status", "name", "value"].map { clean(r[$0] ?? "") }.joined(separator: "\t") }
            .joined(separator: "\n")
    }
}

/// "extract frames": still images from a recording, so an agent that can't watch video can
/// check what was recorded. Saves PNGs (or one contact sheet) into a folder and returns their
/// paths, one per line (or a JSON array).
@objc(extractFramesCommand)
class extractFramesCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        let args = scriptArgs
        guard let raw = args["file"] as? String, !raw.isEmpty else { return scriptFail("Give the path of the recording.") }
        let path = (raw as NSString).expandingTildeInPath
        guard path.hasPrefix("/") else { return scriptFail("The path must be absolute: \(raw)") }
        guard FileManager.default.fileExists(atPath: path) else { return scriptFail("No such file: \(path)") }
        let interval = (args["interval"] as? NSNumber)?.doubleValue
        let count = args["count"] as? Int
        let sheet = args["sheet"] as? Bool ?? false
        let width = args["width"] as? Int
        if interval != nil && count != nil { return scriptFail("Give an interval or a number of frames, not both.") }
        if let interval, !(interval.isFinite && interval > 0) { return scriptFail("The interval must be more than 0 seconds.") }
        if let count, !(1...200).contains(count) { return scriptFail("The number of frames must be 1 to 200.") }
        if let width, width < 64 { return scriptFail("The width must be at least 64 pixels.") }
        var folder = (path as NSString).deletingPathExtension + " frames"
        if let out = args["output"] as? String, !out.isEmpty {
            let expanded = (out as NSString).expandingTildeInPath
            guard expanded.hasPrefix("/") else { return scriptFail("The output folder must be an absolute path: \(out)") }
            folder = URL(fileURLWithPath: expanded).standardizedFileURL.path
        }
        let json = args["json"] as? Bool ?? false
        suspendExecution()
        DispatchQueue.global(qos: .userInitiated).async {
            let (paths, error) = Self.extract(path: path, to: folder, interval: interval, count: count, sheet: sheet, width: width)
            DispatchQueue.main.async {
                guard let paths else { self.resume(error: error); return }
                self.resume(result: json ? ScriptTargets.json(paths) : paths.joined(separator: "\n"))
            }
        }
        return nil
    }

    private static func extract(path: String, to folder: String, interval: Double?, count: Int?, sheet: Bool, width: Int?) -> ([String]?, String?) {
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        guard !asset.tracks(withMediaType: .video).isEmpty else { return (nil, "This file has no video.") }
        let duration = asset.duration.seconds
        guard duration.isFinite, duration > 0 else { return (nil, "Couldn't read the length of this video.") }
        var times: [Double]
        if let interval {
            let estimatedCount = ceil(duration / interval)
            if !estimatedCount.isFinite || estimatedCount > 200 {
                let shown = estimatedCount.isFinite && estimatedCount <= Double(Int.max) ? "\(Int(estimatedCount))" : "too many"
                return (nil, "That would be \(shown) frames. Use a longer interval (200 frames at most).")
            }
            times = Array(stride(from: 0, to: duration, by: interval))
            if times.count > 200 {
                return (nil, "That would be \(times.count) frames. Use a longer interval (200 frames at most).")
            }
        } else {
            // The middle of equal parts: skips the first frame (often the countdown fading
            // out) and the very end (often the click on Stop).
            let n = count ?? (sheet ? 12 : 8)
            times = (0..<n).map { duration * (Double($0) + 0.5) / Double(n) }
        }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        let tolerance = CMTime(seconds: 0.05, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance
        generator.maximumSize = CGSize(width: width ?? (sheet ? 480 : 1280), height: 0)
        var images: [(Double, CGImage)] = []
        for t in times {
            do {
                images.append((t, try generator.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 600), actualTime: nil)))
            } catch {
                return (nil, "Couldn't read the frame at \(timestamp(t)): \(error.localizedDescription)")
            }
        }
        do {
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: false)
        } catch {
            var isDir: ObjCBool = false
            if !(FileManager.default.fileExists(atPath: folder, isDirectory: &isDir) && isDir.boolValue) {
                return (nil, "Couldn't create the folder \(folder): \(error.localizedDescription)")
            }
        }
        if sheet {
            guard let image = contactSheet(images) else { return (nil, "Couldn't draw the contact sheet.") }
            let file = (folder as NSString).appendingPathComponent("sheet.png")
            if let error = ScriptTargets.writeImage(image, to: file) { return (nil, error) }
            return ([file], nil)
        }
        var files: [String] = []
        for (i, (t, image)) in images.enumerated() {
            let file = (folder as NSString).appendingPathComponent(String(format: "frame-%03d-%.1fs.png", i + 1, t))
            if let error = ScriptTargets.writeImage(image, to: file) { return (nil, error) }
            files.append(file)
        }
        return (files, nil)
    }

    private static func timestamp(_ t: Double) -> String {
        let tenths = max(0, Int((t * 10).rounded()))
        let mins = tenths / 600
        let remTenths = tenths % 600
        return String(format: "%d:%02d.%d", mins, remTenths / 10, remTenths % 10)
    }

    /// All frames in a grid, each with its time underneath.
    private static func contactSheet(_ images: [(Double, CGImage)]) -> CGImage? {
        guard let first = images.first?.1, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let n = images.count
        let cols = n <= 3 ? n : (n == 4 ? 2 : (n <= 9 ? 3 : 4))
        let rows = (n + cols - 1) / cols
        let tw = first.width, th = first.height, gap = 8, label = 26
        let w = cols * tw + (cols + 1) * gap
        let h = rows * (th + label) + (rows + 1) * gap
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(gray: 0.12, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        // Draw timestamps with CoreText directly into CGContext so this method stays
        // completely thread-safe on the background worker queue (no AppKit drawing off main).
        ctx.textMatrix = .identity
        let font = CTFontCreateUIFontForLanguage(.system, 15, nil) ?? CTFontCreateWithName("Menlo" as CFString, 15, nil)
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: CGColor(gray: 1, alpha: 1),
        ]
        for (i, (t, image)) in images.enumerated() {
            let x = gap + (i % cols) * (tw + gap)
            let top = h - gap - (i / cols) * (th + label + gap) // CGContext's origin is bottom-left
            ctx.draw(image, in: CGRect(x: x, y: top - th, width: image.width, height: image.height))
            if let attrStr = CFAttributedStringCreate(kCFAllocatorDefault, timestamp(t) as CFString, attrs as CFDictionary) {
                let line = CTLineCreateWithAttributedString(attrStr)
                ctx.textPosition = CGPoint(x: CGFloat(x + 2), y: CGFloat(top - th - label + 6))
                CTLineDraw(line, ctx)
            }
        }
        return ctx.makeImage()
    }
}

/// Links the bundled `tinyrecorder` command into /usr/local/bin (on the default PATH), so it
/// works in Terminal without Homebrew. Asks for an administrator password only when that
/// folder isn't writable. Never replaces a file there that isn't a link.
enum CommandLineTool {
    static let linkPath = "/usr/local/bin/tinyrecorder"

    static func install() {
        NSApp.activate(ignoringOtherApps: true)
        guard let tool = Bundle.main.path(forResource: "tinyrecorder", ofType: nil) else {
            return fail("The command-line tool is missing from this copy of TinyRecorder. Download TinyRecorder again from tinyrecorder.app.".local)
        }
        // A quarantined app runs from a temporary, read-only copy; a link to it would break.
        if Bundle.main.bundlePath.contains("/AppTranslocation/") {
            return fail("Move TinyRecorder to the Applications folder, open it from there, then try again.".local)
        }
        let fm = FileManager.default
        let current = try? fm.destinationOfSymbolicLink(atPath: linkPath)
        if current == tool { return done() }
        let isOurSymlink = current.map {
            $0.hasSuffix("/TinyRecorder.app/Contents/Resources/tinyrecorder")
                || $0.hasSuffix("/QuickRecorder.app/Contents/Resources/tinyrecorder")
        } ?? false
        if (current == nil && fm.fileExists(atPath: linkPath)) || (current != nil && !isOurSymlink) {
            return fail(String(format: "There is already a file at %@. Remove it, then try again.".local, linkPath))
        }
        do {
            if current != nil { try fm.removeItem(atPath: linkPath) }
            try fm.createDirectory(atPath: "/usr/local/bin", withIntermediateDirectories: true)
            try fm.createSymbolicLink(atPath: linkPath, withDestinationPath: tool)
            return done()
        } catch {
            // /usr/local/bin belongs to root on a fresh Mac: do it with the user's password.
            let shell = "/bin/mkdir -p /usr/local/bin && /bin/ln -sfn \(shellQuoted(tool)) \(shellQuoted(linkPath))"
            let source = "do shell script \"\(appleScriptEscaped(shell))\" with administrator privileges"
            var info: NSDictionary?
            NSAppleScript(source: source)?.executeAndReturnError(&info)
            if let info {
                if info[NSAppleScript.errorNumber] as? Int == -128 { return } // cancelled
                return fail(info[NSAppleScript.errorMessage] as? String ?? "Unknown Error".local)
            }
            done()
        }
    }

    private static func done() {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "Command-Line Tool Installed".local
        alert.informativeText = "Open a new Terminal window to use the tinyrecorder command (windows that were already open won't find it). Run “tinyrecorder help” to see what it can do.".local
        alert.addButton(withTitle: "OK".local)
        alert.runModal()
    }

    private static func fail(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Couldn't Install the Command-Line Tool".local
        alert.informativeText = message
        alert.addButton(withTitle: "OK".local)
        alert.runModal()
    }

    private static func shellQuoted(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func appleScriptEscaped(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }
}
