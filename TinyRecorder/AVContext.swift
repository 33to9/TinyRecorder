//
//  AVContext.swift
//  TinyRecorder
//
//  Created by apple on 2024/4/27.
//
import AppKit
import Foundation
import QuartzCore
import AVFoundation
import UserNotifications

extension AppDelegate {
    func recordingCamera(with device: AVCaptureDevice) {
        // 切换摄像头前仅停掉旧的摄像头会话，不影响已打开的 iDevice 预览会话
        let old = SCContext.captureSession
        let session = AVCaptureSession()
        SCContext.captureSession = session
        
        guard let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            print("Failed to set up camera")
            SCContext.captureSession = old
            if old == nil { SCContext.recordCam = "" }
            SCContext.requestCameraPermission()
            return
        }
        session.addInput(input)
        
        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.setSampleBufferDelegate(self, queue: .global())
        
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }

        let installDisconnectObserver = {
            if let prev = SCContext.cameraDisconnectObserver {
                NotificationCenter.default.removeObserver(prev)
                SCContext.cameraDisconnectObserver = nil
            }
            SCContext.cameraDisconnectObserver = NotificationCenter.default.addObserver(
                forName: .AVCaptureDeviceWasDisconnected,
                object: device,
                queue: .main
            ) { _ in
                guard SCContext.captureSession === session else { return }
                SCContext.stopWebcamOverlaySession()
            }
        }
        if Thread.isMainThread { installDisconnectObserver() } else { DispatchQueue.main.async(execute: installDisconnectObserver) }
        
        SCContext.cameraQueue.async {
            if let old, old.isRunning { old.stopRunning() }
            if SCContext.captureSession === session { session.startRunning() }
            SCContext.syncCameraRunningState()
        }
        DispatchQueue.main.async {
            guard SCContext.captureSession === session, SCContext.streamType != nil else { return }
            self.startCameraOverlayer()
            SCContext.syncCameraRunningState()
        }
    }
    
    func closeCamera() {
        SCContext.stopWebcamOverlaySession()
    }
    
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        /* 保留后续以作他用
        if !SCContext.isPaused && ud.string(forKey: "recordCam") != "" {
            if sampleBuffer.isValid { SCContext.isCameraReady = true }
            if sampleBuffer.imageBuffer != nil { SCContext.frameCache = sampleBuffer }
        }*/
    }
}

class AVOutputClass: NSObject, AVCaptureFileOutputRecordingDelegate, AVCaptureVideoDataOutputSampleBufferDelegate {
    static let shared = AVOutputClass()
    private let sessionQueue = DispatchQueue(label: "com.33to9.TinyRecorder.avoutput")
    private var previewDisconnectObserver: NSObjectProtocol?
    var output: AVCaptureMovieFileOutput!
    var dataOutput: AVCaptureVideoDataOutput!
    /// The recording ID of each recording file (statistics). Its start and its result arrive
    /// in the fileOutput callbacks, possibly after the next recording started.
    private var fileIDs = [URL: String]()
    private let fileIDsLock = NSLock()
    /// The iPhone/iPad recording in progress (accessed on sessionQueue).
    private var currentRecordingID: String?
    private var currentOutputURL: URL?
    /// Tracks files for which `SCContext.beginFinalization()` was called so overlapping
    /// iDevice recordings never lose or double-decrement `pendingMixes`. Accessed on sessionQueue.
    private var pendingFinalizationURLs = Set<URL>()
    /// Files requested to be copied to the clipboard on finish (e.g. `tinyrecorder://toggle-copy`).
    /// Guarded by `fileIDsLock`.
    private var pendingCopyURLs = Set<URL>()
    /// Snapshot of active iDevice recording start time guarded by `fileIDsLock` so delegate callbacks
    /// never race `SCContext.startTime`.
    private var recordingStartTime: Date?
    private var recordingStartUptime: CFTimeInterval?

    private func setRecordingID(_ id: String, for url: URL) {
        fileIDsLock.lock(); defer { fileIDsLock.unlock() }
        fileIDs[url.standardizedFileURL] = id
    }

    private func recordingID(for url: URL, remove: Bool = false) -> String? {
        fileIDsLock.lock(); defer { fileIDsLock.unlock() }
        let key = url.standardizedFileURL
        let id = fileIDs[key]
        if remove { fileIDs[key] = nil }
        return id
    }
    
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        //print(sampleBuffer.nsImage?.size)
    }
    
    public func startRecording(with device: AVCaptureDevice, mute: Bool = false, preset: AVCaptureSession.Preset = .high, didOutput: Bool = true, requestID: String? = nil) {
        sessionQueue.async {
            if didOutput && (SCContext.streamType != nil || self.currentRecordingID != nil) {
                if let requestID {
                    Analytics.recordingCancelled(step: "starting", reason: "superseded", id: requestID)
                }
                return
            }
            // didOutput: an iPhone/iPad recording; otherwise only a device preview overlay
            let attemptID = didOutput ? Analytics.beginStart(.idevice) : nil
            let reportSetupError: (String, String, String) -> Void = { step, reason, message in
                if let attemptID { Analytics.startFailed(step: step, type: .idevice, reason: reason, id: attemptID) }
                if !didOutput {
                    SCContext.recordDevice = ""
                    SCContext.syncCameraRunningState()
                }
                if AVCaptureDevice.authorizationStatus(for: .video) == .denied {
                    SCContext.requestCameraPermission()
                } else if didOutput {
                    DispatchQueue.main.async {
                        _ = createAlert(level: .critical, title: "Failed to Record", message: message, button1: "OK").runModal()
                    }
                } else {
                    SCContext.showNotification(title: "Failed to Record".local, body: message, id: "quickrecorder.error.\(UUID().uuidString)")
                }
            }
            if let old = SCContext.previewSession, old.isRunning { old.stopRunning() }
            self.dataOutput = AVCaptureVideoDataOutput()
            self.dataOutput.setSampleBufferDelegate(self, queue: .global())
            let newPreviewSession = AVCaptureSession()
            newPreviewSession.sessionPreset = preset

            guard let preview = try? AVCaptureDeviceInput(device: device),
                  newPreviewSession.canAddInput(preview),
                  newPreviewSession.canAddOutput(self.dataOutput) else {
                print("Failed to set up camera or device")
                reportSetupError("device", "deviceSetup", "Unable to access the selected device.".local)
                return
            }
            newPreviewSession.addInput(preview)
            newPreviewSession.addOutput(self.dataOutput)
            SCContext.previewSession = newPreviewSession

            if didOutput {
                let saveDir = SCContext.resolvedSaveDirectory
                var isDir: ObjCBool = false
                if fd.fileExists(atPath: saveDir, isDirectory: &isDir) {
                    if !isDir.boolValue {
                        reportSetupError("output", "outputPathIsFile", "The output path is a file instead of a folder!".local)
                        SCContext.previewSession = nil
                        return
                    }
                } else {
                    do {
                        try fd.createDirectory(atPath: saveDir, withIntermediateDirectories: true, attributes: nil)
                    } catch {
                        reportSetupError("output", "outputFolder", "Unable to create output folder!".local)
                        SCContext.previewSession = nil
                        return
                    }
                }
                guard fd.isWritableFile(atPath: saveDir) else {
                    reportSetupError("output", "outputFolder", "Unable to create output folder!".local)
                    SCContext.previewSession = nil
                    return
                }
                if let free = DiskSpace.availableBytes(at: saveDir), free < DiskSpace.startThreshold {
                    let msg = String(format: "Not enough free disk space! Only %@ left on the output volume.".local, DiskSpace.formatted(free))
                    reportSetupError("disk", "lowDiskSpace", msg)
                    SCContext.previewSession = nil
                    return
                }
                if let old = SCContext.captureSession, old.isRunning { old.stopRunning() }
                self.output = AVCaptureMovieFileOutput()
                let newCaptureSession = AVCaptureSession()
                newCaptureSession.sessionPreset = preset
                guard let input = try? AVCaptureDeviceInput(device: device),
                      newCaptureSession.canAddInput(input),
                      newCaptureSession.canAddOutput(self.output) else {
                    print("Failed to set up camera or device")
                    reportSetupError("device", "deviceSetup", "Unable to access the selected device.".local)
                    SCContext.previewSession = nil
                    return
                }
                newCaptureSession.addInput(input)
                newCaptureSession.addOutput(self.output)
                if mute {
                    if let audioConnection = self.output.connection(with: .audio) {
                        newCaptureSession.removeConnection(audioConnection)
                    }
                }
                // AVCaptureMovieFileOutput raises an Objective-C exception (crash) for a codec it
                // can't use; without a hardware HEVC encoder fall back to H.264. (The output's
                // availableVideoCodecTypes is iOS-only, so check the encoder via VideoToolbox.)
                let wantsH265 = ud.string(forKey: "encoder") == Encoder.h265.rawValue
                let codec: AVVideoCodecType = wantsH265 && hevcHardwareEncoderAvailable ? .hevc : .h264
                let videoSettings: [String: Any] = [ AVVideoCodecKey: codec ]
                guard let connection = self.output.connection(with: .video) else {
                    reportSetupError("output", "noVideoConnection", "Unable to access the selected device.".local)
                    SCContext.previewSession = nil
                    return
                }
                self.output.setOutputSettings(videoSettings, for: connection)
                // AVCaptureMovieFileOutput always writes a QuickTime .mov container regardless of filename;
                // use .mov so the extension matches the real container and passthrough trimming succeeds.
                let fileEnding = VideoFormat.mov.rawValue
                SCContext.recOutputBase = nil // scripts can't choose the path of an iPhone / iPad recording
                let outPath = "\(SCContext.uniqueFilePath(extensions: [fileEnding])).\(fileEnding)"
                let outURL = outPath.url
                SCContext.filePath = outPath
                if let attemptID { self.setRecordingID(attemptID, for: outURL) }
                self.currentRecordingID = attemptID
                self.currentOutputURL = outURL.standardizedFileURL
                let startedAt = Date.now
                let startedUptime = CACurrentMediaTime()
                self.fileIDsLock.lock()
                self.recordingStartTime = startedAt
                self.recordingStartUptime = startedUptime
                self.fileIDsLock.unlock()
                if ud.bool(forKey: "preventSleep") {
                    SleepPreventer.shared.preventSleep(reason: "Screen recording in progress")
                }
                SCContext.captureSession = newCaptureSession
                newCaptureSession.startRunning()
                self.output.startRecording(to: outURL, recordingDelegate: self)
                SCContext.streamType = StreamType.idevice
                SCContext.startUptime = startedUptime
                SCContext.startTime = startedAt
                DiskSpace.startMonitoring(outPath) { free in
                    let msg = String(format: "The output disk is almost full, only %@ left.".local, DiskSpace.formatted(free))
                    SCContext.showNotification(title: "Recording Stopped".local, body: msg, id: "quickrecorder.error.\(UUID().uuidString)")
                    AVOutputClass.shared.stopRecording(reason: "lowDiskSpace")
                }
                // Recording.started is sent once the file output reports that it started
            }
            
            guard didOutput || SCContext.streamType != nil else {
                if SCContext.previewSession === newPreviewSession { SCContext.previewSession = nil }
                return
            }
            newPreviewSession.startRunning()
            if !didOutput {
                DispatchQueue.main.async {
                    if let prev = self.previewDisconnectObserver {
                        NotificationCenter.default.removeObserver(prev)
                        self.previewDisconnectObserver = nil
                    }
                    self.previewDisconnectObserver = NotificationCenter.default.addObserver(
                        forName: .AVCaptureDeviceWasDisconnected,
                        object: device,
                        queue: .main
                    ) { _ in
                        guard SCContext.previewSession === newPreviewSession else { return }
                        SCContext.recordDevice = ""
                        AVOutputClass.shared.closePreview()
                    }
                }
            }
            SCContext.syncCameraRunningState()
            DispatchQueue.main.async {
                guard didOutput || SCContext.streamType != nil else {
                    AVOutputClass.shared.closePreview()
                    return
                }
                closeAllWindow(except: "Area Overlayer".local)
                updateStatusBar()
                AppDelegate.shared.startDeviceOverlayer(size: NSSize(width: 300, height: 500))
                SCContext.syncCameraRunningState()
            }
        }
    }

    /// `reason`: see Analytics.recordingFinished.
    public func stopRecording(reason: String = "user") {
        // Reserve finalization synchronously on caller (main thread during applicationShouldTerminate)
        // so macOS waits for AVCaptureMovieFileOutput to flush before terminating the process.
        let startedFinalization = (SCContext.streamType == .idevice)
        let copyOnSave = startedFinalization ? SCContext.recCopyToClipboard : false
        if startedFinalization {
            SCContext.recCopyToClipboard = false
            SCContext.beginFinalization()
        }
        sessionQueue.async {
            let wasRunning = SCContext.captureSession?.isRunning == true
            let activeID = self.currentRecordingID ?? Analytics.recordingID
            let startedUptime: CFTimeInterval? = {
                self.fileIDsLock.lock(); defer { self.fileIDsLock.unlock() }
                return self.recordingStartUptime
            }()
            // Before stopping: the file's result can arrive on another thread right after.
            if SCContext.streamType == .idevice, let id = activeID {
                if Analytics.hasStarted(id) {
                    // A session no longer running ended by itself (device unplugged, capture error)
                    let dur = startedUptime.map { max(0, CACurrentMediaTime() - $0) }
                    Analytics.recordingFinished(.idevice, startedAt: SCContext.startTime, duration: dur, reason: wasRunning ? reason : "sessionEnded", id: id)
                } else if wasRunning {
                    // Stopped before the file output reported that it started
                    Analytics.recordingCancelled(step: "starting", reason: reason, id: id)
                }
                // Not started and the session already ended: the file's result reports the failure
            }
            let waitingForFileCallback = wasRunning && (self.output?.isRecording == true)
            let trackedURL = self.currentOutputURL
            var deferredFinalization = false
            if waitingForFileCallback && startedFinalization, let trackedURL {
                self.pendingFinalizationURLs.insert(trackedURL)
                deferredFinalization = true
                if copyOnSave {
                    self.fileIDsLock.lock()
                    self.pendingCopyURLs.insert(trackedURL)
                    self.fileIDsLock.unlock()
                }
            }
            if let session = SCContext.captureSession, session.isRunning {
                self.output?.stopRecording()
                session.stopRunning()
            }
            // 设备被拔掉时会话已自行停止：仍要复位录制状态，否则界面一直停在“录制中”
            SCContext.previewSession?.stopRunning()
            SCContext.previewSession = nil
            let wasIdevice = (SCContext.streamType == .idevice)
            self.currentRecordingID = nil
            self.currentOutputURL = nil
            if wasIdevice {
                DiskSpace.stopMonitoring()
                SleepPreventer.shared.allowSleep()
                Analytics.recordingID = nil
                SCContext.captureSession = nil
                SCContext.streamType = nil
                SCContext.startTime = nil
                SCContext.startUptime = nil
                SCContext.timePassed = 0
                SCContext.syncCameraRunningState()
                DispatchQueue.main.async {
                    closeRecordingController()
                    deviceWindow.close()
                    deviceWindow.contentView = nil
                    hideMousePointer = false
                    hideScreenMagnifier = false
                    updateStatusBar()
                }
            }
            if !waitingForFileCallback {
                // No didFinishRecordingTo callback is coming; release any waiting AppleScript/CLI
                // `stop --wait` without overwriting an already-reported save outcome.
                if let id = activeID {
                    SCContext.savingFinished(recordingID: id, file: nil, error: "The recording had already ended.", onlyIfUnreported: true)
                }
            }
            if startedFinalization && !deferredFinalization {
                SCContext.endFinalization()
            }
        }
    }
    
    func closePreview() {
        DispatchQueue.main.async {
            if let obs = self.previewDisconnectObserver {
                NotificationCenter.default.removeObserver(obs)
                self.previewDisconnectObserver = nil
            }
        }
        sessionQueue.async {
            if let preview = SCContext.previewSession, preview.isRunning {
                preview.stopRunning()
            }
            SCContext.previewSession = nil
            SCContext.syncCameraRunningState()
            DispatchQueue.main.async {
                if deviceWindow.isVisible { deviceWindow.close() }
                deviceWindow.contentView = nil
                hideMousePointer = false
                hideScreenMagnifier = false
                SCContext.syncCameraRunningState()
            }
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        // The capture is running: the iPhone/iPad counterpart of SCStream.startCapture succeeding
        if let id = recordingID(for: fileURL) { Analytics.recordingStarted(.idevice, id: id) }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        // 带 error 回调时文件也可能已完整写入（AVErrorRecordingSuccessfullyFinishedKey 为 true）
        var succeeded = true
        if let error = error as NSError? {
            succeeded = (error.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool) ?? false
            print("Device recording finished with error: \(error.localizedDescription)")
        }
        let id = recordingID(for: outputFileURL, remove: true)
        let (startedAt, startedUptime): (Date?, CFTimeInterval?) = {
            fileIDsLock.lock(); defer { fileIDsLock.unlock() }
            return (recordingStartTime, recordingStartUptime)
        }()
        if let id {
            if !succeeded && !Analytics.hasStarted(id) {
                // It never started recording
                Analytics.startFailed(step: "capture", type: .idevice, error: error, id: id)
            } else {
                // A saved file proves it started, even if the start callback didn't come
                if !Analytics.hasStarted(id) { Analytics.recordingStarted(.idevice, id: id) }
                // Ended without the user stopping it (does nothing after a normal stop)
                let dur = startedUptime.map { max(0, CACurrentMediaTime() - $0) }
                Analytics.recordingFinished(.idevice, startedAt: startedAt, duration: dur, reason: "sessionEnded", error: error, id: id)
                if !succeeded {
                    Analytics.recordingFailed(stage: "saving", step: "saving", type: .idevice, error: error, id: id)
                }
            }
        }
        let copyOnSave: Bool = {
            fileIDsLock.lock(); defer { fileIDsLock.unlock() }
            return pendingCopyURLs.remove(outputFileURL.standardizedFileURL) != nil
        }()
        if succeeded {
            let trimAfter = ud.bool(forKey: "trimAfterRecord")
            let showPrev = ud.bool(forKey: "showPreview")
            SCContext.recordingSaved(outputFileURL, type: .idevice, recordingID: id, copyToClipboard: copyOnSave, deferPostActions: trimAfter)
            if trimAfter {
                DispatchQueue.main.async {
                    AppDelegate.shared.openVideoTrimmer(url: outputFileURL, fromAutoTrim: true, recordingType: .idevice, copyToClipboardOverride: copyOnSave)
                }
            } else if showPrev {
                DispatchQueue.main.async { SCContext.showPreview(path: outputFileURL.path) }
            } else {
                SCContext.showNotification(title: "Recording Completed".local,
                                           body: String(format: "File saved to: %@".local, outputFileURL.path),
                                           id: "quickrecorder.completed.\(UUID().uuidString)")
            }
        } else {
            SCContext.savingFinished(recordingID: id, file: nil, error: error?.localizedDescription ?? "Unknown Error".local)
            SCContext.showNotification(title: "Failed to save file".local,
                                       body: error?.localizedDescription ?? "Unknown Error".local,
                                       id: "quickrecorder.error.\(UUID().uuidString)")
        }
        // If the session ended on its own (e.g. USB cable unplugged), reset the UI/state so
        // the menu bar timer doesn't stay stuck and CLI `stop` doesn't hang waiting on a dead ID.
        sessionQueue.async {
            if self.pendingFinalizationURLs.remove(outputFileURL.standardizedFileURL) != nil {
                SCContext.endFinalization()
            }
            if SCContext.streamType == .idevice && (id == nil || self.currentRecordingID == id) {
                DiskSpace.stopMonitoring()
                SleepPreventer.shared.allowSleep()
                self.currentRecordingID = nil
                self.currentOutputURL = nil
                Analytics.recordingID = nil
                SCContext.captureSession?.stopRunning()
                SCContext.captureSession = nil
                SCContext.previewSession?.stopRunning()
                SCContext.previewSession = nil
                SCContext.streamType = nil
                SCContext.startTime = nil
                SCContext.startUptime = nil
                SCContext.timePassed = 0
                SCContext.syncCameraRunningState()
                DispatchQueue.main.async {
                    closeRecordingController()
                    deviceWindow.close()
                    deviceWindow.contentView = nil
                    hideMousePointer = false
                    hideScreenMagnifier = false
                    updateStatusBar()
                }
            }
        }
    }
}
