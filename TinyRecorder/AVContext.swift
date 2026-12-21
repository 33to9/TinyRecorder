//
//  AVContext.swift
//  TinyRecorder
//
//  Created by apple on 2024/4/27.
//
import AppKit
import Foundation
import AVFoundation
import UserNotifications

extension AppDelegate {
    func recordingCamera(with device: AVCaptureDevice) {
        // 切换摄像头前停掉旧会话（同 AVOutputClass.startRecording），避免指示灯常亮
        if let old = SCContext.captureSession, old.isRunning { old.stopRunning() }
        if let old = SCContext.previewSession, old.isRunning { old.stopRunning() }
        SCContext.captureSession = AVCaptureSession()
        
        guard let input = try? AVCaptureDeviceInput(device: device),
              SCContext.captureSession.canAddInput(input) else {
            print("Failed to set up camera")
            SCContext.requestCameraPermission()
            return
        }
        SCContext.captureSession.addInput(input)
        
        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.setSampleBufferDelegate(self, queue: .global())
        
        if SCContext.captureSession.canAddOutput(videoOutput) {
            SCContext.captureSession.addOutput(videoOutput)
        }
        
        SCContext.captureSession.startRunning()
        DispatchQueue.main.async { self.startCameraOverlayer() }
    }
    
    func closeCamera() {
        if SCContext.isCameraRunning() {
            //SCContext.previewType = nil
            if camWindow.isVisible { camWindow.close() }
            SCContext.captureSession?.stopRunning()
        }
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
    var output: AVCaptureMovieFileOutput!
    var dataOutput: AVCaptureVideoDataOutput!
    /// The recording ID of each recording file (statistics). Its start and its result arrive
    /// in the fileOutput callbacks, possibly after the next recording started.
    private var fileIDs = [URL: String]()
    private let fileIDsLock = NSLock()
    /// The iPhone/iPad recording in progress (accessed on sessionQueue).
    private var currentRecordingID: String?
    /// Tracks whether `SCContext.beginFinalization()` was called for an active recording stop.
    private var hasPendingFinalization = false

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
    
    public func startRecording(with device: AVCaptureDevice, mute: Bool = false, preset: AVCaptureSession.Preset = .high, didOutput: Bool = true) {
        sessionQueue.async {
            if didOutput && (SCContext.streamType != nil || self.currentRecordingID != nil) {
                return
            }
            // didOutput: an iPhone/iPad recording; otherwise only a camera preview
            let attemptID = didOutput ? Analytics.beginStart(.idevice) : nil
            // 先停掉上一个会话（例如录制中把摄像头画中画从 FaceTime 摄像头换成 iPhone），
            // 否则旧会话失去引用后仍在运行，摄像头指示灯会一直亮到退出 App
            if let old = SCContext.captureSession, old.isRunning { old.stopRunning() }
            if let old = SCContext.previewSession, old.isRunning { old.stopRunning() }
            self.output = AVCaptureMovieFileOutput()
            self.dataOutput = AVCaptureVideoDataOutput()
            self.dataOutput.setSampleBufferDelegate(self, queue: .global())
            SCContext.captureSession = AVCaptureSession()
            SCContext.previewSession = AVCaptureSession()
            SCContext.captureSession.sessionPreset = preset
            SCContext.previewSession.sessionPreset = preset
            
            guard let input = try? AVCaptureDeviceInput(device: device),
                  let preview = try? AVCaptureDeviceInput(device: device),
                  SCContext.captureSession.canAddInput(input),
                  SCContext.previewSession.canAddInput(preview),
                  SCContext.captureSession.canAddOutput(self.output),
                  SCContext.previewSession.canAddOutput(self.dataOutput) else {
                print("Failed to set up camera or device")
                SCContext.requestCameraPermission()
                if let attemptID { Analytics.startFailed(step: "device", type: .idevice, reason: "deviceSetup", id: attemptID) }
                return
            }
            
            SCContext.captureSession.addInput(input)
            SCContext.captureSession.addOutput(self.output)
            SCContext.previewSession.addInput(preview)
            SCContext.previewSession.addOutput(self.dataOutput)
            
            if mute {
                if let audioConnection = self.output.connection(with: .audio) {
                    SCContext.captureSession.removeConnection(audioConnection)
                }
            }
            
            if didOutput {
                // AVCaptureMovieFileOutput raises an Objective-C exception (crash) for a codec it
                // can't use; without a hardware HEVC encoder fall back to H.264. (The output's
                // availableVideoCodecTypes is iOS-only, so check the encoder via VideoToolbox.)
                let wantsH265 = ud.string(forKey: "encoder") == Encoder.h265.rawValue
                let codec: AVVideoCodecType = wantsH265 && hevcHardwareEncoderAvailable ? .hevc : .h264
                let videoSettings: [String: Any] = [ AVVideoCodecKey: codec ]
                guard let connection = self.output.connection(with: .video) else {
                    if let attemptID { Analytics.startFailed(step: "output", type: .idevice, reason: "noVideoConnection", id: attemptID) }
                    return
                }
                self.output.setOutputSettings(videoSettings, for: connection)
                let fileEnding = ud.string(forKey: "videoFormat") ?? VideoFormat.mp4.rawValue
                let saveDir = SCContext.resolvedSaveDirectory
                if !fd.fileExists(atPath: saveDir) {
                    try? fd.createDirectory(atPath: saveDir, withIntermediateDirectories: true, attributes: nil)
                }
                SCContext.recOutputBase = nil // scripts can't choose the path of an iPhone / iPad recording
                SCContext.filePath = "\(SCContext.getFilePath()).\(fileEnding)"
                if let attemptID { self.setRecordingID(attemptID, for: SCContext.filePath.url) }
                self.currentRecordingID = attemptID
                self.hasPendingFinalization = false
                SCContext.captureSession.startRunning()
                self.output.startRecording(to: SCContext.filePath.url, recordingDelegate: self)
                SCContext.streamType = StreamType.idevice
                SCContext.startTime = Date.now
                // Recording.started is sent once the file output reports that it started
            }
            
            SCContext.previewSession.startRunning()
            DispatchQueue.main.async {
                closeAllWindow(except: "Area Overlayer".local)
                updateStatusBar()
                AppDelegate.shared.startDeviceOverlayer(size: NSSize(width: 300, height: 500))
            }
        }
    }

    /// `reason`: see Analytics.recordingFinished.
    public func stopRecording(reason: String = "user") {
        // Reserve finalization synchronously on caller (main thread during applicationShouldTerminate)
        // so macOS waits for AVCaptureMovieFileOutput to flush before terminating the process.
        let startedFinalization = (SCContext.streamType == .idevice)
        if startedFinalization { SCContext.beginFinalization() }
        sessionQueue.async {
            let wasRunning = SCContext.captureSession?.isRunning == true
            let activeID = self.currentRecordingID ?? Analytics.recordingID
            // Before stopping: the file's result can arrive on another thread right after.
            if SCContext.streamType == .idevice, let id = activeID {
                if Analytics.hasStarted(id) {
                    // A session no longer running ended by itself (device unplugged, capture error)
                    Analytics.recordingFinished(.idevice, startedAt: SCContext.startTime, reason: wasRunning ? reason : "sessionEnded", id: id)
                } else if wasRunning {
                    // Stopped before the file output reported that it started
                    Analytics.recordingCancelled(step: "starting", reason: reason, id: id)
                }
                // Not started and the session already ended: the file's result reports the failure
            }
            let waitingForFileCallback = wasRunning && (self.output?.isRecording == true)
            if waitingForFileCallback && startedFinalization {
                self.hasPendingFinalization = true
            }
            if let session = SCContext.captureSession, session.isRunning {
                self.output?.stopRecording()
                session.stopRunning()
            }
            // 设备被拔掉时会话已自行停止：仍要复位录制状态，否则界面一直停在“录制中”
            SCContext.previewSession?.stopRunning()
            let wasIdevice = (SCContext.streamType == .idevice)
            self.currentRecordingID = nil
            if wasIdevice {
                Analytics.recordingID = nil
                SCContext.streamType = nil
                SCContext.startTime = nil
                DispatchQueue.main.async {
                    controlPanel.close()
                    deviceWindow.close()
                    updateStatusBar()
                }
            }
            if !waitingForFileCallback {
                // No didFinishRecordingTo callback is coming; release finalization and any
                // waiting AppleScript/CLI `stop --wait` immediately so nothing hangs.
                if let id = activeID {
                    SCContext.savingFinished(recordingID: id, file: nil, error: "The recording had already ended.")
                }
                if startedFinalization { SCContext.endFinalization() }
            }
        }
    }
    
    func closePreview() {
        sessionQueue.async {
            if SCContext.isCameraRunning() {
                if let preview = SCContext.previewSession { preview.stopRunning() }
                DispatchQueue.main.async {
                    if deviceWindow.isVisible { deviceWindow.close() }
                }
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
        if let id {
            if !succeeded && !Analytics.hasStarted(id) {
                // It never started recording
                Analytics.startFailed(step: "capture", type: .idevice, error: error, id: id)
            } else {
                // A saved file proves it started, even if the start callback didn't come
                if !Analytics.hasStarted(id) { Analytics.recordingStarted(.idevice, id: id) }
                // Ended without the user stopping it (does nothing after a normal stop)
                Analytics.recordingFinished(.idevice, startedAt: SCContext.startTime, reason: "sessionEnded", error: error, id: id)
                if !succeeded {
                    Analytics.recordingFailed(stage: "saving", step: "saving", type: .idevice, error: error, id: id)
                }
            }
        }
        if succeeded {
            SCContext.recordingSaved(outputFileURL, type: .idevice, recordingID: id)
            SCContext.showNotification(title: "Recording Completed".local,
                                       body: String(format: "File saved to: %@".local, outputFileURL.path),
                                       id: "quickrecorder.completed.\(UUID().uuidString)")
        } else {
            SCContext.savingFinished(recordingID: id, file: nil, error: error?.localizedDescription ?? "Unknown Error".local)
            SCContext.showNotification(title: "Failed to save file".local,
                                       body: error?.localizedDescription ?? "Unknown Error".local,
                                       id: "quickrecorder.error.\(UUID().uuidString)")
        }
        // If the session ended on its own (e.g. USB cable unplugged), reset the UI/state so
        // the menu bar timer doesn't stay stuck and CLI `stop` doesn't hang waiting on a dead ID.
        sessionQueue.async {
            if self.hasPendingFinalization {
                self.hasPendingFinalization = false
                SCContext.endFinalization()
            }
            if SCContext.streamType == .idevice && (id == nil || self.currentRecordingID == id) {
                self.currentRecordingID = nil
                Analytics.recordingID = nil
                SCContext.captureSession?.stopRunning()
                SCContext.previewSession?.stopRunning()
                SCContext.streamType = nil
                SCContext.startTime = nil
                DispatchQueue.main.async {
                    controlPanel.close()
                    deviceWindow.close()
                    updateStatusBar()
                }
            }
        }
    }
}
