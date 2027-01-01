//
//  Analytics.swift
//  TinyRecorder
//
//  Anonymous usage statistics via TelemetryDeck (https://telemetrydeck.com).
//  TelemetryDeck hashes the user identifier on device and stores no IP addresses.
//
//  What is sent: the SDK's default signal metadata (app version, macOS version,
//  locale, device model) plus the few signals below. Never file names, paths,
//  window or app titles, error messages or recording content: an error is sent as its
//  domain and code only.
//  Each recording attempt gets a recordingID: a random UUID made when the user asks to
//  start, only used to link the signals of that attempt. Each pass through a recording
//  picker gets a selectionID the same way. Neither is tied to the user, the device or the file.
//
//  Users can turn it off in Settings › General › Privacy ("shareUsageData").
//
//  Signals of one recording attempt, in order:
//    Recording.startRequested   the user asked to start: a picker's Start button, the System
//                               Audio button, a recording hotkey, an iPhone/iPad in the device
//                               list, a script or CLI command. Opening the toolbar or a picker,
//                               or finishing the onboarding, is not a request.
//    then one of
//      Recording.blocked        didn't start: an expected condition, not an error (screen
//                               recording or camera permission not granted, the target is gone)
//      Recording.cancelled      didn't start: cancelled during the countdown or the start-up
//      Recording.failed         stage "start": didn't start because of an error
//      Recording.started        the capture is running (unchanged meaning)
//    after Recording.started:
//      Recording.failed         stage "writing": writing failed while recording; it then stops
//      Recording.discarded      the user threw the recording away (end)
//      Recording.finished       stopped, with stopReason; the file is written out after this
//      Recording.saved          the file is in the save folder (end). When only mixing the
//                               microphone into the main track failed, Recording.failed stage
//                               "mixing" comes first and the unmixed file is saved.
//      Recording.failed         stage "saving" or "converting": no file (end)
//    Recording.unfinished       sent at the next launch for an attempt that never reported
//                               its end (crash, force quit, power loss, or quit while saving)
//  Picker signals: Picker.opened, Picker.targetSelected, Picker.closed (left without starting).
//  Preview & quick-export signals: Preview.action, Export.completed, Export.failed.
//

import AppKit
import AVFoundation
import ScreenCaptureKit
import TelemetryDeck

enum Analytics {
    private static let appID = "1414EDEE-E795-4687-9DD1-694F6A03802C"
    static let enabledKey = "shareUsageData"

    static var isEnabled: Bool {
        ud.object(forKey: enabledKey) as? Bool ?? true
    }

    /// Call once at launch.
    static func start() {
        if isEnabled { initialize() }
    }

    /// Called when the Settings toggle changes.
    static func setEnabled(_ enabled: Bool) {
        if !enabled {
            // Nothing is kept for later either
            locked { () -> Void in
                ud.removeObject(forKey: pendingKey)
                ud.removeObject(forKey: deferredKey)
            }
        }
        DispatchQueue.main.async {
            if enabled {
                if !TelemetryManager.isInitialized { initialize() }
            } else if TelemetryManager.isInitialized {
                TelemetryDeck.terminate()
            }
        }
    }

    private static func initialize() {
        TelemetryDeck.initialize(config: .init(appID: appID))
    }

    /// Sends a signal if the user hasn't opted out. Safe to call from any thread.
    /// `deferrable`: while the app is quitting a signal would be lost (it goes out
    /// asynchronously), so it is kept and sent at the next launch instead.
    static func signal(_ name: String, parameters: [String: String] = [:], floatValue: Double? = nil, deferrable: Bool = false) {
        if deferrable && isQuitting {
            keepForNextLaunch(name, parameters, floatValue)
            return
        }
        DispatchQueue.main.async {
            guard isEnabled, TelemetryManager.isInitialized else { return }
            TelemetryDeck.signal(name, parameters: parameters, floatValue: floatValue)
        }
    }

    // MARK: - State

    /// Guards the state below: recording signals come from the main thread, the capture
    /// queue and AVFoundation callbacks.
    private static let lock = NSLock()
    private static func locked<T>(_ body: () -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        return body()
    }

    private struct Attempt {
        var type: StreamType?
        var source: String
        var toolbarOpenedFrom: String?
        /// "requested" (not capturing yet), "recording", "saving" (stopped, file being written)
        var phase = "requested"
        /// The countdown before the start is on screen.
        var inCountdown = false
        /// Recording.finished was sent.
        var finished = false
        /// An end was sent: blocked, cancelled, failed (start / saving / converting),
        /// discarded or saved. Each attempt reports one end.
        var ended = false
    }
    private static var attempts: [String: Attempt] = [:]
    private static var attemptOrder: [String] = []
    private static var _pendingRequestID: String?
    private static var _recordingID: String?
    private static var _isQuitting = false

    /// The recording whose capture is running; set when it starts, cleared when it stops.
    static var recordingID: String? {
        get { locked { _recordingID } }
        set { locked { _recordingID = newValue } }
    }

    /// The attempt that was asked for and isn't capturing yet (permission check, countdown,
    /// start-up).
    static var pendingRequestID: String? { locked { _pendingRequestID } }

    /// The app is quitting (applicationShouldTerminate was called).
    static var isQuitting: Bool { locked { _isQuitting } }

    /// Whether the attempt's capture started.
    static func hasStarted(_ id: String) -> Bool {
        locked { (attempts[id]?.phase ?? "requested") != "requested" }
    }

    /// Call with the lock held.
    private static func addAttempt(_ id: String, _ attempt: Attempt) {
        attempts[id] = attempt
        attemptOrder.append(id)
        // Ended attempts are kept for a while only to ignore late duplicates
        while attemptOrder.count > 30, let i = attemptOrder.firstIndex(where: { attempts[$0]?.ended ?? true }) {
            attempts[attemptOrder.remove(at: i)] = nil
        }
    }

    /// Marks the attempt as ended. False if it already was, so a late or repeated end
    /// (a start-up error after the user cancelled, a second stop) isn't sent again.
    private static func end(_ id: String) -> Bool {
        let first = locked { () -> Bool in
            if attempts[id]?.ended == true { return false }
            if attempts[id] == nil { addAttempt(id, Attempt(type: nil, source: "unknown")) }
            attempts[id]?.ended = true
            if _pendingRequestID == id { _pendingRequestID = nil }
            return true
        }
        if first { removePending(id) }
        return first
    }

    // MARK: - Recording events

    private static func name(_ type: StreamType?) -> String {
        guard let type else { return "unknown" }
        return String(describing: type)
    }

    private static func format(_ type: StreamType?) -> String {
        let key = type == .systemaudio ? "audioFormat" : "videoFormat"
        return ud.string(forKey: key) ?? "unknown"
    }

    // MARK: Where recordings start

    /// Where the user started the next recording from: "toolbar", "menuBar", "hotkey",
    /// "script" (AppleScript) or "cli" (the tinyrecorder command). Set by each entry point,
    /// taken by `recordingRequested` (or by the picker it opens), so a path that doesn't set
    /// it shows up as "unknown".
    private static var _recordingSource: String?
    static var recordingSource: String? {
        get { locked { _recordingSource } }
        set { locked { _recordingSource = newValue } }
    }

    /// How the toolbar now on screen was opened, sent with recordings started from it.
    private static var _toolbarOpenedFrom = "reopen"
    private static var toolbarOpenedFrom: String {
        get { locked { _toolbarOpenedFrom } }
        set { locked { _toolbarOpenedFrom = newValue } }
    }
    /// Set right before an in-app call opens the toolbar: "hotkey", "onboarding" or "launch".
    /// Otherwise the system opened it ("reopen": the Dock icon, or opening the app again).
    private static var _nextToolbarOpener: String?

    static func toolbarWillOpen(from opener: String) {
        locked { _nextToolbarOpener = opener }
    }

    /// Called at the start of applicationShouldHandleReopen, whether or not it shows the toolbar.
    static func toolbarOpenRequested() -> String {
        locked {
            let opener = _nextToolbarOpener ?? "reopen"
            _nextToolbarOpener = nil
            return opener
        }
    }

    static func toolbarOpened(from opener: String) {
        locked {
            _recordingSource = "toolbar"
            _toolbarOpenedFrom = opener
        }
    }

    /// "pending" until this install's first recording starts, then "done". Installs that
    /// already finished the setup before this was added start at "done": whether they ever
    /// recorded is unknown.
    private static let firstRecordingKey = "analyticsFirstRecording"

    /// Call at launch, before the onboarding can mark the setup as done.
    static func prepareFirstRecordingFlag(setupDone: Bool) {
        if ud.string(forKey: firstRecordingKey) == nil {
            ud.set(setupDone ? "done" : "pending", forKey: firstRecordingKey)
        }
    }

    /// recordingType, recordingID and the attempt's source. Without `type` the type
    /// asked for is used.
    private static func baseParams(_ type: StreamType?, id: String?) -> [String: String] {
        var params: [String: String] = [:]
        var type = type
        if let id {
            params["recordingID"] = id
            let attempt = locked { attempts[id] }
            if let attempt {
                params["source"] = attempt.source
                if type == nil { type = attempt.type }
            }
        }
        params["recordingType"] = name(type)
        return params
    }

    /// The microphone setting of the recording starting or running (a script can override
    /// it for one recording), else the setting.
    private static var microphoneOn: Bool {
        SCContext.streamType != nil ? SCContext.recMic : ud.bool(forKey: "recordMic")
    }

    /// Permission states at this moment. Screen recording is only "granted" or "notGranted":
    /// the system doesn't say whether the user turned it down. Camera and microphone report
    /// the system's own status.
    private static func permissionParams(_ type: StreamType?) -> [String: String] {
        var params: [String: String] = [:]
        if type == .idevice {
            params["cameraPermission"] = avPermission(.video)
        } else {
            params["screenPermission"] = CGPreflightScreenCaptureAccess() ? "granted" : "notGranted"
            let mic = microphoneOn
            params["microphone"] = mic ? "on" : "off"
            if mic { params["micPermission"] = avPermission(.audio) }
        }
        return params
    }

    private static func avPermission(_ media: AVMediaType) -> String {
        switch AVCaptureDevice.authorizationStatus(for: media) {
        case .authorized: return "granted"
        case .denied: return "denied"
        case .restricted: return "restricted"
        case .notDetermined: return "notDetermined"
        @unknown default: return "unknown"
        }
    }

    /// The recording mode's settings, sent with failures.
    private static func configParams(_ type: StreamType?) -> [String: String] {
        var params = ["format": format(type)]
        if type != .systemaudio, type != .idevice {
            params["encoder"] = ud.string(forKey: "encoder") ?? "unknown"
            params["frameRate"] = String(ud.integer(forKey: "frameRate"))
            params["hdr"] = ud.bool(forKey: "recordHDR") ? "on" : "off"
            let systemAudio = SCContext.streamType != nil ? SCContext.recWinSound : ud.bool(forKey: "recordWinSound")
            params["systemAudio"] = systemAudio ? "on" : "off"
        }
        return params
    }

    /// Adds an error's domain and code, and those of the error underneath it. Never its
    /// message or user info: they can contain file paths or names. TinyRecorder's own
    /// errors send their short code as `reason`.
    private static func addError(_ error: Error?, to params: inout [String: String]) {
        guard let error else { return }
        // Its domain and code stay as before (the bridged Swift error); the code says which one
        if let code = (error as? RecordingError)?.code, params["reason"] == nil { params["reason"] = code }
        let ns = error as NSError
        params["errorDomain"] = String(ns.domain.prefix(80))
        params["errorCode"] = String(ns.code)
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
            params["underlyingErrorDomain"] = String(underlying.domain.prefix(80))
            params["underlyingErrorCode"] = String(underlying.code)
        }
    }

    /// ScreenCaptureKit's "user declined": the screen recording permission isn't in effect.
    private static func isScreenPermissionError(_ error: Error?) -> Bool {
        guard let ns = error as NSError? else { return false }
        return ns.domain == SCStreamErrorDomain && ns.code == SCStreamError.Code.userDeclined.rawValue
    }

    // MARK: Attempts

    /// The user asked to start recording (see the list at the top). Call before the
    /// permission check, the countdown and the asynchronous start. `picker`: the picker the
    /// Start button belongs to; its session ends here and its selectionID is sent along.
    @discardableResult
    static func recordingRequested(_ type: StreamType?, picker kind: String? = nil, implicit: Bool = false) -> String {
        let session = kind.flatMap(takePicker)
        // Asked for from somewhere else (a hotkey, a script): the open picker is left
        if session == nil && !implicit && Thread.isMainThread { endPicker() }
        let source = session?.source ?? recordingSource ?? "unknown"
        recordingSource = nil
        let opener = source == "toolbar" ? toolbarOpenedFrom : nil
        let id = UUID().uuidString
        let previous = locked { () -> (id: String, inCountdown: Bool)? in
            var old: (id: String, inCountdown: Bool)?
            if let oldID = _pendingRequestID, let attempt = attempts[oldID] { old = (oldID, attempt.inCountdown) }
            _pendingRequestID = id
            addAttempt(id, Attempt(type: type, source: source, toolbarOpenedFrom: opener))
            return old
        }
        // A new request replaces one that never got to start
        if let previous {
            recordingCancelled(step: previous.inCountdown ? "countdown" : "starting", reason: "superseded", id: previous.id)
        }
        savePending(id)
        var params = baseParams(type, id: id)
        params.merge(permissionParams(type)) { $1 }
        if let session {
            params["selectionID"] = session.id
            params["pickerType"] = session.picker
        }
        if let opener { params["toolbarOpenedFrom"] = opener }
        if type != .idevice { params["countdown"] = String(ud.integer(forKey: "countdown")) }
        if implicit { params["implicit"] = "true" }
        signal("Recording.startRequested", parameters: params)
        return id
    }

    /// Called where a recording actually starts (prepRecord, the iPhone/iPad start).
    /// Returns the attempt asked for. A start that no `recordingRequested` call announced
    /// gets its own attempt, marked implicit, so it is still counted.
    @discardableResult
    static func beginStart(_ type: StreamType?) -> String {
        let id = locked { () -> String? in
            guard let id = _pendingRequestID, attempts[id]?.ended == false else { return nil }
            attempts[id]?.inCountdown = false
            return id
        }
        return id ?? recordingRequested(type, implicit: true)
    }

    /// The countdown before the start of the pending attempt is shown.
    static func countdownShown() {
        locked { () -> Void in
            if let id = _pendingRequestID { attempts[id]?.inCountdown = true }
        }
    }

    /// The attempt didn't start. Sent as Recording.blocked when the cause is expected:
    /// screen recording permission not granted (for anything but iPhone/iPad), camera
    /// permission not granted (iPhone/iPad), or `reason` "targetUnavailable" (the display,
    /// window or app to record is gone). Otherwise Recording.failed with stage "start".
    /// `step`: where it stopped: "request", "permission", "content" (getting the screens and
    /// windows, building the capture filter), "output" (save folder, file writer), "microphone",
    /// "capture" (starting the capture), "device" (setting up the iPhone/iPad session).
    static func startFailed(step: String, type: StreamType?, error: Error? = nil, reason: String? = nil, id: String? = nil) {
        guard let id = id ?? pendingRequestID else { return }
        let type = type ?? locked { attempts[id]?.type }
        if type == .idevice {
            if AVCaptureDevice.authorizationStatus(for: .video) != .authorized {
                recordingBlocked(reason: "cameraPermission", step: step, type: type, error: error, id: id)
                return
            }
        } else if !CGPreflightScreenCaptureAccess() || isScreenPermissionError(error) {
            recordingBlocked(reason: "screenPermission", step: step, type: type, error: error, id: id)
            return
        }
        if reason == "targetUnavailable" {
            recordingBlocked(reason: "targetUnavailable", step: step, type: type, error: error, id: id)
        } else {
            recordingFailed(stage: "start", step: step, type: type, error: error, reason: reason, id: id)
        }
    }

    /// The attempt can't start because of an expected condition, not an error: `reason`
    /// "screenPermission", "cameraPermission", "targetUnavailable", or "invalidRequest" (a
    /// script or CLI command whose arguments don't fit, e.g. no such window).
    static func recordingBlocked(reason: String, step: String, type: StreamType?, error: Error? = nil, id: String? = nil) {
        guard let id = id ?? pendingRequestID, end(id) else { return }
        var params = baseParams(type, id: id)
        params["reason"] = reason
        params["step"] = step
        params.merge(permissionParams(type ?? locked { attempts[id]?.type })) { $1 }
        addError(error, to: &params)
        signal("Recording.blocked", parameters: params, deferrable: true)
    }

    /// The attempt ended before its capture started, not because of an error. `step`:
    /// "countdown" or "starting". `reason`: "user" (the countdown's Cancel button, or stop
    /// pressed during the start-up), "script", "discard", "closed" (the countdown was closed
    /// by opening something else), "superseded" (another recording was asked for or started)
    /// or "appQuit".
    static func recordingCancelled(step: String, reason: String, id: String? = nil) {
        guard let id = id ?? pendingRequestID, end(id) else { return }
        var params = baseParams(nil, id: id)
        params["step"] = step
        params["reason"] = reason
        signal("Recording.cancelled", parameters: params, deferrable: true)
    }

    /// The capture is running. `id` defaults to the pending attempt.
    static func recordingStarted(_ type: StreamType?, id given: String? = nil) {
        let id = given ?? beginStart(type)
        let attempt = locked { () -> Attempt? in
            guard attempts[id]?.ended != true else { return nil }
            if _pendingRequestID == id { _pendingRequestID = nil }
            _recordingID = id
            attempts[id]?.phase = "recording"
            attempts[id]?.type = type
            return attempts[id] ?? Attempt(type: type, source: "unknown")
        }
        guard let attempt else { return }
        savePending(id)
        var params = baseParams(type, id: id)
        params["format"] = format(type)
        if type != .systemaudio, type != .idevice {
            params["encoder"] = ud.string(forKey: "encoder") ?? "unknown"
            params["frameRate"] = String(ud.integer(forKey: "frameRate"))
        }
        // Screen/audio recordings use the per-recording snapshot (a script can override the
        // microphone for one recording); iPhone/iPad recordings don't capture the Mac microphone.
        if type != .idevice {
            params["microphone"] = SCContext.recMic ? "on" : "off"
            if SCContext.recMic {
                params["micGain"] = String(Int((AudioLevelMonitor.shared.currentGain * 100).rounded()))
            }
        }
        if type == .screen || type == .screenarea {
            params["hideNotifications"] = ud.bool(forKey: "hideNotifications") ? "on" : "off"
        }
        if attempt.source == "toolbar" { params["toolbarOpenedFrom"] = attempt.toolbarOpenedFrom ?? toolbarOpenedFrom }
        if ud.string(forKey: firstRecordingKey) == "pending" {
            params["firstRecording"] = "true"
            ud.set("done", forKey: firstRecordingKey)
        }
        signal("Recording.started", parameters: params)
    }

    /// The recording was stopped; sent before its file is written out, so it says nothing
    /// about whether saving worked (see `recordingSaved`). `reason`: "user" (stop button or
    /// hotkey), "autoStop" (the Stop after … minutes timer), "script", "appQuit", "system"
    /// (macOS ended the capture, with the error's domain and code), "systemIndicator" (stopped
    /// from macOS's screen sharing indicator), "writeError" (Recording.failed stage "writing"
    /// came first) or "sessionEnded" (an iPhone/iPad recording ended by itself, e.g. unplugged).
    static func recordingFinished(_ type: StreamType?, startedAt: Date?, duration: Double? = nil, reason: String = "user", error: Error? = nil, id given: String? = nil) {
        guard let id = given ?? recordingID else { return }
        let first = locked { () -> Bool in
            guard var attempt = attempts[id] else { return true }
            if attempt.finished || attempt.ended { return false }
            attempt.finished = true
            attempt.phase = "saving"
            attempts[id] = attempt
            return true
        }
        guard first else { return }
        savePending(id)
        let seconds: Double?
        if let duration {
            seconds = max(0, duration)
        } else if type != .idevice && SCContext.isPaused {
            seconds = max(0, SCContext.timePassed)
        } else {
            seconds = startedAt.map { max(0, Date.now.timeIntervalSince($0)) }
        }
        var params = baseParams(type, id: id)
        params["format"] = format(type)
        params["stopReason"] = reason
        addError(error, to: &params)
        signal("Recording.finished", parameters: params, floatValue: seconds, deferrable: true)
    }

    /// The recording's file is in the save folder. `id` is captured when the recording
    /// stopped, as saving finishes after `recordingID` is cleared.
    static func recordingSaved(_ type: StreamType?, id: String?) {
        guard let id, end(id) else { return }
        var params = baseParams(type, id: id)
        params["format"] = format(type)
        signal("Recording.saved", parameters: params, deferrable: true)
    }

    static func recordingDiscarded(_ type: StreamType?) {
        guard let id = recordingID, end(id) else { return }
        signal("Recording.discarded", parameters: baseParams(type, id: id), deferrable: true)
    }

    /// `stage`: "start", "writing", "saving", "mixing" (the file is kept without the mixed
    /// audio) or "converting" (MP3). "start", "saving" and "converting" end the attempt.
    /// `step` refines it (see `startFailed`; later stages use "encoding", "saving", "mixing",
    /// "converting"). `reason`: a short code when there is no system error, e.g.
    /// "noContentCaptured" (stopped before the first frame), "fileMissing", "outputPathIsFile".
    /// `id` defaults to the recording in progress.
    static func recordingFailed(stage: String, step: String? = nil, type: StreamType?, error: Error?, reason: String? = nil, id given: String? = nil) {
        // No attempt: the capture never started, so there is nothing to save
        guard let id = given ?? recordingID else { return }
        if ["start", "saving", "converting"].contains(stage) {
            guard end(id) else { return }
        } else if locked({ attempts[id]?.ended == true }) {
            return
        }
        let type = type ?? locked { attempts[id]?.type }
        var params = baseParams(type, id: id)
        params["stage"] = stage
        params["step"] = step ?? stage
        if let reason { params["reason"] = reason }
        addError(error, to: &params)
        params.merge(permissionParams(type)) { $1 }
        params.merge(configParams(type)) { $1 }
        signal("Recording.failed", parameters: params, deferrable: true)
    }

    // MARK: - Pickers

    /// One pass through a recording picker, from opening it to starting or leaving it.
    private struct PickerSession {
        let id: String
        let picker: String
        let source: String
        var hadTarget = false
    }
    /// Main thread only.
    private static var pickerSession: PickerSession?

    private static func recordingType(ofPicker picker: String) -> StreamType? {
        switch picker {
        case "screen": return .screen
        case "area", "windowArea": return .screenarea
        case "window", "windowClick": return .window
        case "application": return .application
        case "device": return .idevice
        default: return nil
        }
    }

    private static func pickerParams(_ session: PickerSession) -> [String: String] {
        ["pickerType": session.picker, "selectionID": session.id, "source": session.source,
         "recordingType": name(recordingType(ofPicker: session.picker))]
    }

    /// A recording picker was opened: "screen", "window", "application" (picker windows),
    /// "area" (the area selector), "windowClick" / "windowArea" (click a window to record it,
    /// or its area) or "device" (the iPhone/iPad list). Opening one ends the one before.
    /// Returns the session's selectionID.
    @discardableResult
    static func pickerOpened(_ picker: String) -> String {
        endPicker()
        let session = PickerSession(id: UUID().uuidString, picker: picker, source: recordingSource ?? "unknown")
        pickerSession = session
        signal("Picker.opened", parameters: pickerParams(session))
        return session.id
    }

    /// The user picked what to record (first time in this picker only). The area selector
    /// sends it when the area is moved or resized.
    static func pickerTargetSelected(_ picker: String) {
        guard var session = pickerSession, session.picker == picker, !session.hadTarget else { return }
        session.hadTarget = true
        pickerSession = session
        signal("Picker.targetSelected", parameters: pickerParams(session))
    }

    /// The picker was closed or cancelled without starting a recording. Does nothing when
    /// it was left by starting one, or isn't the open one (`selectionID`: that session only).
    static func pickerClosed(_ picker: String, selectionID: String? = nil) {
        guard let session = pickerSession, session.picker == picker,
              selectionID == nil || session.id == selectionID else { return }
        endPicker()
    }

    private static func endPicker() {
        guard let session = pickerSession else { return }
        pickerSession = nil
        var params = pickerParams(session)
        params["hadTarget"] = session.hadTarget ? "true" : "false"
        signal("Picker.closed", parameters: params)
    }

    /// Ends the picker session because a recording was asked for from it.
    private static func takePicker(_ picker: String) -> PickerSession? {
        guard let session = pickerSession, session.picker == picker else { return nil }
        pickerSession = nil
        return session
    }

    // MARK: - Quitting and the next launch

    /// Attempts that haven't reported their end, by ID: type, source, phase, launch, version.
    /// Kept in the user defaults so the next launch can report the ones a crash cut short.
    private static let pendingKey = "analyticsPendingAttempts"
    /// Recording signals sent while the app was quitting, sent at the next launch.
    private static let deferredKey = "analyticsDeferredSignals"
    /// This run of the app, so the next one can tell earlier runs' attempts from its own.
    private static let launchID = UUID().uuidString
    private static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
    }

    private static func savePending(_ id: String) {
        guard isEnabled else { return }
        locked { () -> Void in
            guard let attempt = attempts[id], !attempt.ended else { return }
            var all = ud.dictionary(forKey: pendingKey) as? [String: [String: String]] ?? [:]
            var entry = all[id] ?? ["type": name(attempt.type), "source": attempt.source,
                                    "launch": launchID, "version": appVersion]
            entry["type"] = name(attempt.type)
            entry["phase"] = attempt.phase
            all[id] = entry
            ud.set(all, forKey: pendingKey)
        }
    }

    private static func removePending(_ id: String) {
        locked { () -> Void in
            guard var all = ud.dictionary(forKey: pendingKey) as? [String: [String: String]], all[id] != nil else { return }
            all[id] = nil
            ud.set(all, forKey: pendingKey)
        }
    }

    private static func keepForNextLaunch(_ name: String, _ parameters: [String: String], _ floatValue: Double?) {
        guard isEnabled else { return }
        locked { () -> Void in
            var list = ud.array(forKey: deferredKey) as? [[String: Any]] ?? []
            guard list.count < 20 else { return }
            var entry: [String: Any] = ["name": name, "parameters": parameters, "version": appVersion]
            if let floatValue { entry["floatValue"] = floatValue }
            list.append(entry)
            ud.set(list, forKey: deferredKey)
        }
    }

    /// applicationShouldTerminate: the app quits now. Recording signals from here on are kept
    /// for the next launch. An attempt still waiting to start won't start any more.
    static func appWillQuit(countdownVisible: Bool) {
        locked { _isQuitting = true }
        if let id = pendingRequestID {
            recordingCancelled(step: countdownVisible ? "countdown" : "starting", reason: "appQuit", id: id)
        }
    }

    /// applicationWillTerminate: attempts still open (a file still being saved or converted)
    /// are marked, so the next launch says the app quit instead of "unknown".
    static func appWillTerminate() {
        locked { () -> Void in
            guard var all = ud.dictionary(forKey: pendingKey) as? [String: [String: String]] else { return }
            for (id, entry) in all where entry["launch"] == launchID { all[id]?["exit"] = "quit" }
            ud.set(all, forKey: pendingKey)
        }
    }

    /// Call a few seconds after launch. Sends the recording signals kept while the last run
    /// was quitting, then reports each attempt of an earlier run that never ended as
    /// Recording.unfinished: `exit` "quit" when the app quit normally while it was still open
    /// (e.g. saving), otherwise "unknown" (a crash, a force quit, power loss: the cause isn't
    /// known). Each is removed before it is sent, so nothing is reported twice.
    static func reportPreviousRun() {
        let bundleID = Bundle.main.bundleIdentifier ?? ""
        let pid = ProcessInfo.processInfo.processIdentifier
        // An instance still quitting (after a relaunch) or still running (this one is a
        // duplicate launch) may own them: try again at the next launch
        if NSWorkspace.shared.runningApplications.contains(where: {
            $0.bundleIdentifier == bundleID && $0.processIdentifier != pid && !$0.isTerminated
        }) { return }
        let (deferred, unfinished) = locked { () -> ([[String: Any]], [String: [String: String]]) in
            let deferred = ud.array(forKey: deferredKey) as? [[String: Any]] ?? []
            ud.removeObject(forKey: deferredKey)
            var all = ud.dictionary(forKey: pendingKey) as? [String: [String: String]] ?? [:]
            let earlier = all.filter { $0.value["launch"] != launchID }
            for id in earlier.keys { all[id] = nil }
            ud.set(all, forKey: pendingKey)
            return (deferred, earlier)
        }
        guard isEnabled else { return }
        for entry in deferred {
            guard let name = entry["name"] as? String, var params = entry["parameters"] as? [String: String] else { continue }
            params["deferred"] = "true"
            if let version = entry["version"] as? String { params["attemptAppVersion"] = version }
            signal(name, parameters: params, floatValue: entry["floatValue"] as? Double)
        }
        for (id, entry) in unfinished {
            var params = ["recordingID": id,
                          "recordingType": entry["type"] ?? "unknown",
                          "source": entry["source"] ?? "unknown",
                          "lastPhase": entry["phase"] ?? "unknown",
                          "exit": entry["exit"] ?? "unknown"]
            if let version = entry["version"] { params["attemptAppVersion"] = version }
            signal("Recording.unfinished", parameters: params)
        }
    }

    // MARK: - First-run funnel

    /// `replay`: the onboarding was reopened from Preferences, not shown at first launch.
    private static func onboardingParams(_ replay: Bool) -> [String: String] {
        ["replay": replay ? "true" : "false"]
    }

    /// An onboarding step was shown: "permission", "microphone", "format" or "start".
    static func onboardingStepShown(_ step: String, replay: Bool) {
        var params = onboardingParams(replay)
        params["step"] = step
        signal("Onboarding.stepShown", parameters: params)
    }

    /// "Start Recording" on the last step. It opens the toolbar; it isn't a recording request.
    static func onboardingCompleted(replay: Bool) {
        signal("Onboarding.completed", parameters: onboardingParams(replay))
    }

    /// The onboarding window was closed without finishing; `step` is where it was closed.
    static func onboardingClosed(atStep step: String, replay: Bool) {
        var params = onboardingParams(replay)
        params["step"] = step
        signal("Onboarding.closed", parameters: params)
    }

    /// `action`: "requested" (Grant Permission clicked), "granted" (seen while the guide is
    /// open) or "reset" (Reset Permission & Relaunch). `context`: "onboarding" or "guide"
    /// (the standalone guide shown later when the permission is missing).
    static func screenRecordingPermission(_ action: String, context: String) {
        let params = ["action": action, "context": context]
        if action == "reset" {
            // Followed immediately by relaunchApp() -> NSApp.terminate, so persist for next launch.
            keepForNextLaunch("Permission.screenRecording", params, nil)
        } else {
            signal("Permission.screenRecording", parameters: params, deferrable: true)
        }
    }

    /// Result of a system microphone prompt. `context`: "onboarding" or "recording"
    /// (asked when a recording with the microphone starts).
    static func microphonePermission(granted: Bool, context: String) {
        signal("Permission.microphone", parameters: ["result": granted ? "granted" : "denied", "context": context])
    }

    // MARK: - Floating preview & quick export

    /// A quick action taken from the post-recording floating preview:
    /// `action`: "drag", "copy", "trim", "open", "finder", "share", "trash", or "gifski".
    /// `fileKind`: "video", "gif", "compact", or "audio".
    static func previewAction(_ action: String, fileKind: String) {
        signal("Preview.action", parameters: ["action": action, "fileKind": fileKind])
    }

    /// Built-in GIF or Compact MP4 export succeeded. `floatValue` is elapsed seconds.
    static func exportCompleted(kind: String, durationSeconds: Double, sourceBytes: Int64?, outputBytes: Int64?) {
        var params = ["kind": kind]
        if let src = sourceBytes, let out = outputBytes, src > 0, out > 0 {
            let ratio = Double(out) / Double(src)
            if ratio < 0.25 {
                params["sizeRatio"] = "<25%"
            } else if ratio < 0.50 {
                params["sizeRatio"] = "25-50%"
            } else if ratio < 0.75 {
                params["sizeRatio"] = "50-75%"
            } else if ratio <= 1.0 {
                params["sizeRatio"] = "75-100%"
            } else {
                params["sizeRatio"] = ">100%"
            }
        }
        let elapsed = max(0, (durationSeconds * 10).rounded() / 10)
        signal("Export.completed", parameters: params, floatValue: elapsed, deferrable: true)
    }

    /// Built-in GIF or Compact MP4 export did not produce a file (cancelled, already compact,
    /// low disk space, or error). Never sends paths or error messages.
    static func exportFailed(kind: String, reason: String, error: Error? = nil) {
        var params = ["kind": kind, "reason": reason]
        if reason == "error" { addError(error, to: &params) }
        signal("Export.failed", parameters: params, deferrable: true)
    }

    // MARK: - Post-recording hooks, window resize presets & mic fallback

    /// A configured post-recording Shortcut or custom script finished (or could not run).
    /// `mode`: "shortcut" or "script"; `result`: "ok", "failed", or "missing".
    /// Never sends shortcut names, script paths, file paths, or stderr output.
    static func postRecordAction(mode: String, result: String) {
        signal("PostRecord.ran", parameters: ["mode": mode, "result": result], deferrable: true)
    }

    /// A window resize preset was clicked in Window Selector.
    /// `preset`: e.g. "720p", "1080p"; `result`: "ok", "needsPermission", or "failed".
    static func windowResized(preset: String, result: String) {
        signal("Window.resized", parameters: ["preset": preset, "result": result])
    }

    /// Automatic microphone fallback or mid-recording default-mic recovery attempt.
    /// `trigger`: "disconnected", "startMissing", or "configChange"; `result`: "ok" or "failed".
    static func micFallback(trigger: String, result: String) {
        signal("Mic.fallback", parameters: ["trigger": trigger, "result": result], deferrable: true)
    }
}
