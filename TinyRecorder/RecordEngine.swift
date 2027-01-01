//
//  RecordEngine.swift
//  TinyRecorder
//
//  Created by apple on 2024/4/17.
//

import Foundation
import os.lock
import QuartzCore
import CoreAudio
import UserNotifications
import ScreenCaptureKit
import AVFoundation
import AVFAudio
import VideoToolbox
import AECAudioStream

/// 录制启动/运行时的错误（用于中止录制并提示用户）
struct RecordingError: LocalizedError {
    let message: String
    /// Short untranslated name sent with the statistics instead of the message.
    let code: String?
    init(_ message: String, code: String? = nil) { self.message = message; self.code = code }
    var errorDescription: String? { return message }
}

extension AppDelegate {
    /// 中止一次尚未成功开始（或启动失败）的录制：清理资源、重置状态并提示用户。可在任意线程调用。
    /// `step`, `error` and `analyticsReason` only go to the statistics (see Analytics.startFailed).
    func abortRecording(reason: String, step: String = "capture", error: Error? = nil, analyticsReason: String? = nil) {
        let work = {
            print("Recording aborted: \(reason)")
            let quiet = SCContext.recQuiet
            let fromScript = SCContext.recFromScript
            let recordingID = Analytics.recordingID
            let failedType = SCContext.streamType
            let failedPath = SCContext.filePath
            let failedPath1 = SCContext.filePath1
            SCContext.recOutputBase = nil
            SCContext.recAudioOutputBase = nil
            SCContext.nextMicOverride = nil
            SCContext.recQuiet = false
            SCContext.recFromScript = false
            SCContext.recCopyToClipboard = false
            SCContext.discardRequested = false
            SCContext.autoStop = 0
            if fromScript {
                SCContext.lastPrepError = reason.local
            }
            AudioLevelMonitor.shared.resetLive()
            AudioLevelMonitor.shared.resetSystem()
            MicPreviewMonitor.shared.setRecordingSuspended(false)
            Analytics.startFailed(step: step, type: failedType, error: error, reason: analyticsReason)
            SCContext.savingFinished(recordingID: recordingID, file: nil, error: reason.local)
            Analytics.recordingID = nil
            SCContext.streamQueue.sync {
                SCContext.isStopping = true
                SCContext.activeStream = nil
                SCContext.saveFrame = false
                SCContext.isPresenterON = false
                SCContext.isCameraReady = false
                SCContext.presenterType = "OFF"
                SCContext.latestScreenPixelBuffer = nil
            }
            HiddenAppsWatcher.stop()
            if let stream = SCContext.stream { stream.stopCapture() }
            SCContext.stream = nil
            if let writer = SCContext.vW, writer.status == .writing { writer.cancelWriting() }
            SCContext.vW = nil
            SCContext.vwInput = nil
            SCContext.awInput = nil
            SCContext.micInput = nil
            SCContext.audioFile = nil
            SCContext.audioFile2 = nil
            SCContext.filePath = nil
            SCContext.filePath1 = nil
            SCContext.filePath2 = nil
            // Clean up any partial .qma package / 0-byte audio file created before startCapture failed.
            if failedType == .systemaudio {
                for p in [failedPath, failedPath1].compactMap({ $0 }) where !p.isEmpty && fd.fileExists(atPath: p) {
                    try? fd.removeItem(atPath: p)
                }
            }
            DiskSpace.stopMonitoring()
            SleepPreventer.shared.allowSleep()
            SCContext.stopMicCapture()
            SCContext.stopWebcamOverlaySession()
            SCContext.suspendedCameraNameForPresenter = nil
            AVOutputClass.shared.closePreview()
            closeRecordingController()
            closeAreaOverlayers()
            SCContext.streamType = nil
            SCContext.startTime = nil
            SCContext.startUptime = nil
            SCContext.timePassed = 0
            SCContext.isMagnifierEnabled = false
            SCContext.window = nil
            SCContext.screen = nil
            SCContext.application = nil
            self.stopGlobalMouseMonitor()
            updateStatusBar()
            if quiet || fromScript {
                SCContext.showNotification(title: "Failed to Record".local, body: reason.local, id: "quickrecorder.error.\(UUID().uuidString)")
            } else {
                _ = createAlert(level: .critical, title: "Failed to Record", message: reason, button1: "OK").runModal()
            }
        }
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }
    
    @objc func prepRecord(type: String, screens: SCDisplay?, windows: [SCWindow]?, applications: [SCRunningApplication]?, fastStart: Bool = false) {
        guard SCContext.streamType == nil else {
            SCContext.nextOutputBase = nil
            SCContext.nextMicOverride = nil
            SCContext.nextQuiet = false
            SCContext.nextFromScript = false
            SCContext.nextCopyToClipboard = false
            return
        }
        // Synchronously suspend picker mic preview so it cannot reopen while starting capture.
        MicPreviewMonitor.shared.setRecordingSuspended(true)
        MicPreviewMonitor.shared.stopAll()
        AudioLevelMonitor.shared.syncGainFromDefaults()
        // A script's output path belongs to this recording only.
        SCContext.lastPrepError = nil
        SCContext.recOutputBase = SCContext.nextOutputBase
        SCContext.nextOutputBase = nil
        SCContext.recQuiet = SCContext.nextQuiet
        SCContext.nextQuiet = false
        SCContext.recFromScript = SCContext.nextFromScript
        SCContext.nextFromScript = false
        SCContext.recCopyToClipboard = SCContext.nextCopyToClipboard
        SCContext.nextCopyToClipboard = false
        switch type {
        case "window":  SCContext.streamType = .window
        case "windows":  SCContext.streamType = .windows
        case "display": SCContext.streamType = .screen
        case "application": SCContext.streamType = .application
        case "area": SCContext.streamType = .screenarea
        case "audio":   SCContext.streamType = .systemaudio
            default:
                SCContext.recOutputBase = nil
                SCContext.recQuiet = false
                SCContext.recCopyToClipboard = false
                MicPreviewMonitor.shared.setRecordingSuspended(false)
                Analytics.startFailed(step: "request", type: nil, reason: "unknownType")
                return // if we don't even know what to record I don't think we should even try
        }
        // The attempt this start belongs to (asked for by a Start button, hotkey or script)
        let requestedType = SCContext.streamType
        Analytics.beginStart(requestedType)
        // 重置上一次录制遗留的状态，并对本次录制相关设置做快照（停止时使用快照而不是当前设置）
        let micOverride = SCContext.nextMicOverride
        SCContext.nextMicOverride = nil
        SCContext.resetForNewRecording()
        SCContext.recMic = micOverride ?? recordMic
        SCContext.recWinSound = recordWinSound
        SCContext.recRemuxAudio = remuxAudio
        SCContext.recAudioFormat = audioFormat.rawValue
        // HDR needs a 10-bit HEVC hardware encoder; without one the writer produces an empty
        // file (#144, #94). Alpha channel and HDR are also mutually exclusive.
        if recordHDR && (!hevcHardwareEncoderAvailable || withAlpha) { recordHDR = false }
        let failEarly = { (step: String, reason: String, error: Error?, message: String?) in
            let quiet = SCContext.recQuiet
            let fromScript = SCContext.recFromScript
            SCContext.streamType = nil
            SCContext.recOutputBase = nil
            SCContext.recAudioOutputBase = nil
            SCContext.nextMicOverride = nil
            SCContext.recQuiet = false
            SCContext.recFromScript = false
            SCContext.recCopyToClipboard = false
            SCContext.autoStop = 0
            MicPreviewMonitor.shared.setRecordingSuspended(false)
            closeRecordingController()
            closeAreaOverlayers()
            Analytics.startFailed(step: step, type: requestedType, error: error, reason: reason)
            if fromScript {
                SCContext.lastPrepError = message ?? "Failed to Record".local
            }
            if let message {
                if quiet || fromScript {
                    SCContext.showNotification(title: "Failed to Record".local, body: message, id: "quickrecorder.error.\(UUID().uuidString)")
                } else {
                    _ = createAlert(title: "Failed to Record".local, message: message, button1: "OK").runModal()
                }
            }
        }
        var isDirectory: ObjCBool = false
        let outputPath = saveDirectory ?? SCContext.defaultSaveDirectory
        if fd.fileExists(atPath: outputPath, isDirectory: &isDirectory) {
            if !isDirectory.boolValue {
                failEarly("output", "outputPathIsFile", nil, "The output path is a file instead of a folder!".local)
                return
            }
        } else {
            do {
                try fd.createDirectory(atPath: outputPath, withIntermediateDirectories: true, attributes: nil)
            } catch {
                failEarly("output", "outputFolder", error, "Unable to create output folder!".local)
                return
            }
        }
        let targetDir = SCContext.recOutputBase.map { URL(fileURLWithPath: $0).deletingLastPathComponent().path } ?? outputPath
        if let free = DiskSpace.availableBytes(at: targetDir), free < DiskSpace.startThreshold {
            let msg = String(format: "Not enough free disk space! Only %@ left on the output volume.".local, DiskSpace.formatted(free))
            failEarly("output", "lowDiskSpace", nil, msg)
            return
        }
        
        // file preparation
        guard let content = SCContext.availableContent else {
            abortRecording(reason: "Unable to get the list of shareable content. Please check the screen recording permission.", step: "content", analyticsReason: "noShareableContent")
            return
        }
        // No display / window / app given: nothing to record (e.g. the pointer is on a display
        // missing from the shareable content)
        if let screens = screens {
            SCContext.screen = content.displays.first(where: { $0.displayID == screens.displayID })
        } else {
            failEarly("content", "targetUnavailable", nil, nil)
            return
        }
        
        if let windows = windows {
            let windowIDs = Set(windows.map(\.windowID))
            SCContext.window = content.windows.filter({ windowIDs.contains($0.windowID) })
        } else if SCContext.streamType == .window || SCContext.streamType == .windows {
            failEarly("content", "targetUnavailable", nil, nil)
            return
        }
        
        if let applications = applications {
            let processIDs = Set(applications.map(\.processID))
            SCContext.application = content.applications.filter({ processIDs.contains($0.processID) })
        } else if SCContext.streamType == .application {
            failEarly("content", "targetUnavailable", nil, nil)
            return
        }
        
        guard let screen = SCContext.screen ?? SCContext.getSCDisplayWithMouse() else {
            abortRecording(reason: "Unable to find the display to record.", step: "content", analyticsReason: "targetUnavailable")
            return
        }
        let qrSelf = SCContext.getSelf()
        let qrWindows = SCContext.getSelfWindows()
        let dockApp = content.applications.first(where: { $0.bundleIdentifier.description == "com.apple.dock" })
        let wallpaper = content.windows.filter({
            guard let title = $0.title else { return false }
            return $0.owningApplication?.bundleIdentifier == "com.apple.dock" && title != "LPSpringboard" && title != "Dock"
        })
        let desktop = content.windows.filter({
            guard let title = $0.title else { return false }
            return $0.owningApplication?.bundleIdentifier == "" && title == "Desktop"
        })
        let dockWindow = content.windows.filter({
            $0.owningApplication?.bundleIdentifier == "com.apple.dock" && ($0.title == nil || $0.title == "Dock")
        })
        let desktopFiles = content.windows.filter({
            $0.owningApplication?.bundleIdentifier == "com.apple.finder"
            && $0.title == "" && $0.frame == screen.frame })
        let controlCenterWindow = content.applications.filter({ $0.bundleIdentifier == "com.apple.controlcenter" })
        let notificationCenterApps = content.applications.filter({ $0.bundleIdentifier == "com.apple.notificationcenterui" })
        let mouseWindow = content.windows.filter({ $0.title == "Mouse Pointer".local && $0.owningApplication?.bundleIdentifier == Bundle.main.bundleIdentifier })
        let camLayer = content.windows.filter({ $0.title == "Camera Overlayer".local && $0.owningApplication?.bundleIdentifier == Bundle.main.bundleIdentifier })
        var appBlackList = [String]()
        if let savedData = ud.data(forKey: "hiddenApps"),
           let decodedApps = try? JSONDecoder().decode([AppInfo].self, from: savedData) {
            appBlackList = (decodedApps as [AppInfo]).map({ $0.bundleID })
        }
        let excliudedApps = content.applications.filter({ appBlackList.contains($0.bundleIdentifier) })
        
        if SCContext.streamType == .window || SCContext.streamType == .windows {
            if var includ = SCContext.window {
                if includ.isEmpty {
                    abortRecording(reason: "The selected window is no longer available.", step: "content", analyticsReason: "targetUnavailable")
                    return
                }
                if includ.count > 1 {
                    if highlightMouse { includ += mouseWindow }
                    if background.rawValue == BackgroundType.wallpaper.rawValue { if dockApp != nil { includ += wallpaper }}
                    SCContext.filter = SCContentFilter(display: screen, including: includ + camLayer)
                    if #available(macOS 14.2, *) { SCContext.filter?.includeMenuBar = includeMenuBar }
                } else {
                    SCContext.streamType = .window
                    SCContext.filter = SCContentFilter(desktopIndependentWindow: includ[0])
                }
            }
        } else {
            if SCContext.streamType == .screen || SCContext.streamType == .screenarea {
                if SCContext.streamType == .screenarea {
                    if let area = SCContext.screenArea {
                        let a: [String: CGFloat] = ["x": area.origin.x, "y": area.origin.y, "width": area.width, "height": area.height]
                        // 与已保存的其它屏幕区域合并；优先以 displayID 为键（AreaSelector 读取时先查 displayID 再查名称）
                        var saved = (ud.object(forKey: "savedArea") as? [String: [String: CGFloat]]) ?? [:]
                        saved[String(screen.displayID)] = a
                        if let name = screen.nsScreen?.localizedName { saved.removeValue(forKey: name) }
                        ud.set(saved, forKey: "savedArea")
                    }
                }
                var excluded = [SCRunningApplication]()
                var except = [SCWindow]()
                excluded += excliudedApps
                if hideCCenter { excluded += controlCenterWindow }
                if hideNotifications { excluded += notificationCenterApps }
                if hideSelf { if let qrWindows = qrWindows { except += qrWindows }}
                if background.rawValue != BackgroundType.wallpaper.rawValue { if dockApp != nil {
                    except += wallpaper
                    except += desktop
                }}
                if hideDesktopFiles { except += desktopFiles }
                SCContext.filter = SCContentFilter(display: screen, excludingApplications: excluded, exceptingWindows: except)
                if #available(macOS 14.2, *) { SCContext.filter?.includeMenuBar = ((SCContext.streamType == .screen || SCContext.streamType == .screenarea) && includeMenuBar) }
                // 录制开始后才启动的名单内 App（含控制中心与系统通知）也要排除（采集开始后在 record() 里启动监听）
                var extraHidden = Set<String>()
                if hideCCenter { extraHidden.insert("com.apple.controlcenter") }
                if hideNotifications { extraHidden.insert("com.apple.notificationcenterui") }
                if let filter = SCContext.filter { HiddenAppsWatcher.prepare(filter: filter, display: screen, excluded: excluded, except: except, extraBundleIDs: extraHidden) }
            }
            if SCContext.streamType == .application {
                var includ = SCContext.application ?? []
                if includ.isEmpty {
                    abortRecording(reason: "The selected application is no longer available.", step: "content", analyticsReason: "targetUnavailable")
                    return
                }
                var except = [SCWindow]()
                // Audio is often played by another process than the selected app: browser web
                // apps (com.google.Chrome.app.<id>) play through the browser's helpers, and
                // many apps (e.g. meeting apps) through their own helper processes. Include
                // those processes too, but hide their windows so only the selected app shows.
                for app in includ {
                    let id = app.bundleIdentifier
                    var related = content.applications.filter { $0.bundleIdentifier.hasPrefix(id + ".") }
                    if let r = id.range(of: ".app.") {
                        let parent = String(id[..<r.lowerBound])
                        related += content.applications.filter { $0.bundleIdentifier == parent || $0.bundleIdentifier.hasPrefix(parent + ".helper") }
                    }
                    for extra in related where !includ.contains(extra) {
                        includ.append(extra)
                        except += content.windows.filter { $0.owningApplication == extra }
                    }
                }
                if let qrSelf = qrSelf { includ.append(qrSelf) }
                let withFinder = includ.map{ $0.bundleIdentifier }.contains("com.apple.finder")
                if withFinder && hideDesktopFiles { except += desktopFiles }
                if hideSelf { if let qrWindows = qrWindows { except += qrWindows }}
                //if ud.bool(forKey: "highlightMouse") { if let qrSelf = qrSelf { includ.append(qrSelf) }}
                if background.rawValue == BackgroundType.wallpaper.rawValue { if let dock = dockApp { includ.append(dock); except += dockWindow}}
                SCContext.filter = SCContentFilter(display: screen, including: includ, exceptingWindows: except)
                if #available(macOS 14.2, *) { SCContext.filter?.includeMenuBar = includeMenuBar }
            }
        }
        if SCContext.streamType == .systemaudio {
            SCContext.filter = SCContentFilter(display: screen, excludingApplications: [], exceptingWindows: [])
            do {
                try prepareAudioRecording()
            } catch {
                abortRecording(reason: error.localizedDescription, step: "output", error: error)
                return
            }
        }
        guard let filter = SCContext.filter else {
            abortRecording(reason: "Unable to create the capture filter.", step: "content", analyticsReason: "noFilter")
            return
        }
        Task { await record(filter: filter, fastStart: fastStart) }
    }

    func record(filter: SCContentFilter, fastStart: Bool = true) async {
        // The attempt prepRecord() started, so a late start can't be taken for another one
        let attemptID = Analytics.pendingRequestID
        let audioOnly = SCContext.streamType == .systemaudio
        
        let conf: SCStreamConfiguration
#if compiler(>=6.0)
        if recordHDR {
            if #available(macOS 15, *) {
                // TODO change here. https://developer.apple.com/videos/play/wwdc2024/10088/?time=191
                // For canonical display, it means you are capturing HDR content that is optimized for sharing with other HDR devices.
                // hdrLocalDisplay or hdrCanonicalDisplay


                conf = SCStreamConfiguration(preset: .captureHDRStreamLocalDisplay)
            } else { conf = SCStreamConfiguration() }
        } else { conf = SCStreamConfiguration() }
#else
        conf = SCStreamConfiguration()
#endif
        conf.width = 2
        conf.height = 2
        
        if !audioOnly {
            if #available(macOS 14.0, *) {
                conf.width = Int(filter.contentRect.width) * (highRes == 2 ? Int(filter.pointPixelScale) : 1)
                conf.height = Int(filter.contentRect.height) * (highRes == 2 ? Int(filter.pointPixelScale) : 1)
            } else {
                guard let display = SCContext.screen ?? SCContext.getSCDisplayWithMouse(),
                      let pointPixelScaleOld = display.nsScreen?.backingScaleFactor else {
                    abortRecording(reason: "Unable to find the display to record.", step: "content", analyticsReason: "targetUnavailable")
                    return
                }
                if SCContext.streamType == .application || SCContext.streamType == .windows || SCContext.streamType == .screen {
                    let frame = display.frame
                    conf.width = Int(frame.width)
                    conf.height = Int(frame.height)
                }
                if SCContext.streamType == .window {
                    guard let frame = SCContext.window?.first?.frame else {
                        abortRecording(reason: "The selected window is no longer available.", step: "content", analyticsReason: "targetUnavailable")
                        return
                    }
                    conf.width = Int(frame.width)
                    conf.height = Int(frame.height)
                }
                if SCContext.streamType == .screenarea {
                    guard let frame = SCContext.screenArea else {
                        abortRecording(reason: "Unable to get the selected area.", step: "content", analyticsReason: "targetUnavailable")
                        return
                    }
                    conf.width = Int(frame.width)
                    conf.height = Int(frame.height)
                }
                conf.width = conf.width * (highRes == 2 ? Int(pointPixelScaleOld) : 1)
                conf.height = conf.height * (highRes == 2 ? Int(pointPixelScaleOld) : 1)
            }

            // Guard against 0-dimension targets (e.g. a window minimized before start) so
            // AVAssetWriterInput never raises an uncatchable NSInvalidArgumentException.
            guard conf.width >= 2, conf.height >= 2 else {
                let reason: String
                switch SCContext.streamType {
                case .screenarea: reason = "Unable to get the selected area."
                case .window: reason = "The selected window is no longer available."
                default: reason = "Unable to find the display to record."
                }
                abortRecording(reason: reason, step: "content", analyticsReason: "targetUnavailable")
                return
            }
            
            conf.showsCursor = showMouse
                    

            if background.rawValue != BackgroundType.wallpaper.rawValue { conf.backgroundColor = SCContext.getBackgroundColor() }
            if !recordHDR {
                conf.pixelFormat = kCVPixelFormatType_32BGRA
                conf.colorSpaceName = CGColorSpace.sRGB
                conf.queueDepth = 5
                //if withAlpha { conf.pixelFormat = kCVPixelFormatType_32BGRA }
            } else {
                // For recording HDR in a BT2020 PQ container
                conf.colorSpaceName = CGColorSpace.itur_2100_PQ
//                https://developer.apple.com/videos/play/wwdc2022/10155/ guide on how to record 4k60
//                streamConfiguration.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
    
// Note: 420 encoding causes color bleed at edges, e.g. youtube settings icon with red logo
                // conf.pixelFormat = kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
//              dont exceed 8 frames  https://developer.apple.com/documentation/screencapturekit/scstreamconfiguration/queuedepth
//                lower queuedepth has more stutter, dont go below 4 https://github.com/nonstrict-hq/ScreenCaptureKit-Recording-example/blob/main/Sources/sckrecording/main.swift
                conf.queueDepth = 8
            }
        }
        
        if #available(macOS 13, *) {
            conf.capturesAudio = recordWinSound || audioOnly
            conf.sampleRate = 48000
            conf.channelCount = 2
        }
        

        //  conf.minimumFrameInterval = CMTime(value: 1, timescale: audioOnly ? CMTimeScale.max : CMTimeScale(frameRate))
        // Audio-only: 1 fps (screen frames are discarded). Otherwise throttle to the
        // selected frame rate (including 60+ fps so high-refresh displays don't emit
        // 100+ fps when 60 fps is selected).
        if audioOnly {
            conf.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        } else if frameRate <= 0 {
            conf.minimumFrameInterval = CMTime.zero
        } else {
            conf.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(frameRate))
        }

//        CMTimeScale is the denominator in the fraction
//        conf.minimumFrameInterval = CMTime(seconds: audioOnly ? Double(CMTimeScale.max) : Double(1)/Double(frameRate), preferredTimescale: 10000)

        // note: ScreenCaptureKit only delivers frames when something changes
        // https://www.reddit.com/r/swift/comments/158n4c9/comment/ju847rm/?utm_source=share&utm_medium=web3x&utm_name=web3xcss&utm_term=1&utm_content=share_button

        //blog post from the reddit comment https://nonstrict.eu/blog/2023/recording-to-disk-with-screencapturekit/

        //https://github.com/nonstrict-hq/ScreenCaptureKit-Recording-example

        // https://developer.apple.com/documentation/screencapturekit/scstreamconfiguration/minimumframeinterval
        //minimumFrameInterval: Use this value to throttle the rate at which you receive updates. The default value is 0, which indicates that the system uses the maximum supported frame rate.

        print("Frame interval passed to ScreenCaptureKit. (timescale is FPS. 0 means no throttling): \(conf.minimumFrameInterval)")
        

        if SCContext.streamType == .screenarea {
            if let nsRect = SCContext.screenArea {
                guard let areaDisplay = SCContext.screen ?? SCContext.getSCDisplayWithMouse() else {
                    abortRecording(reason: "Unable to find the display to record.", step: "content", analyticsReason: "targetUnavailable")
                    return
                }
                let newY = areaDisplay.frame.height - nsRect.size.height - nsRect.origin.y
                conf.sourceRect = CGRect(x: nsRect.origin.x, y: newY, width: nsRect.size.width, height: nsRect.size.height)
                if #available(macOS 14.0, *) {
                    conf.width = Int(conf.sourceRect.width) * (highRes == 2 ? Int(filter.pointPixelScale) : 1)
                    conf.height = Int(conf.sourceRect.height) * (highRes == 2 ? Int(filter.pointPixelScale) : 1)
                } else {
                    guard let pointPixelScaleOld = areaDisplay.nsScreen?.backingScaleFactor else {
                        abortRecording(reason: "Unable to find the display to record.", step: "content", analyticsReason: "targetUnavailable")
                        return
                    }
                    conf.width = Int(conf.sourceRect.width) * (highRes == 2 ? Int(pointPixelScaleOld) : 1)
                    conf.height = Int(conf.sourceRect.height) * (highRes == 2 ? Int(pointPixelScaleOld) : 1)
                }
            }
        }
        
        let encoderIsH265 = (encoder.rawValue == Encoder.h265.rawValue) || recordHDR
        if !audioOnly && !encoderIsH265 {
            var session: VTCompressionSession?
            let status = VTCompressionSessionCreate(
                allocator: nil,
                width: Int32(conf.width),
                height: Int32(conf.height),
                codecType: kCMVideoCodecType_H264,
                encoderSpecification: [kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder as String: true] as CFDictionary,
                imageBufferAttributes: nil,
                compressedDataAllocator: nil,
                outputCallback: nil,
                refcon: nil,
                compressionSessionOut: &session
            )
            if let session { VTCompressionSessionInvalidate(session) }
            
            if status != noErr && !SCContext.recQuiet && !SCContext.recFromScript {
                let button = showAlertSyncOnMainThread(
                    level: .critical,
                    title: "Encoder Warning",
                    message: "VideoToolbox H.264 hardware encoder doesn't support the current resolution.\nContinue with a software encoder will significantly increase the CPU usage.\n\nWould you like to use H.265 instead?".local,
                    button1: "Use H.265",
                    button2: "Continue with H.264"
                )
                if button == .alertFirstButtonReturn { ud.setValue(Encoder.h265.rawValue, forKey: "encoder") }
            }
        }
        
        let stream = SCStream(filter: filter, configuration: conf, delegate: self)
        let streamID = ObjectIdentifier(stream)
        let isStillOwned = {
            SCContext.streamQueue.sync { !SCContext.isStopping && SCContext.activeStream == streamID }
        }
        final class WriterBox: @unchecked Sendable {
            var writer: AVAssetWriter?
        }
        let writerBox = WriterBox()
        let cleanupLostOwnership: () async -> Void = {
            await MainActor.run {
                if let createdWriter = writerBox.writer, createdWriter.status == .writing {
                    createdWriter.cancelWriting()
                }
                writerBox.writer = nil
            }
            try? await stream.stopCapture()
            await MainActor.run {
                if SCContext.streamType == nil {
                    SCContext.stopMicCapture()
                    SleepPreventer.shared.allowSleep()
                    MicPreviewMonitor.shared.setRecordingSuspended(false)
                    closeRecordingController()
                    closeAreaOverlayers()
                }
            }
        }
        let stillActiveBeforeStart: Bool = SCContext.streamQueue.sync {
            if SCContext.isStopping { return false }
            SCContext.activeStream = streamID
            return true
        }
        guard stillActiveBeforeStart else {
            SCContext.cancelPendingStart(reason: "cancelled")
            return
        }
        // 先申请防睡眠：失败中止 / 停止时都会无条件调用 allowSleep()，不会泄漏
        if preventSleep { SleepPreventer.shared.preventSleep(reason: "Screen recording in progress") }
        // Which part of the start-up failed, for the statistics
        var step = "capture"
        do {
            // 所有回调使用同一个串行队列，避免与停止流程竞争
            try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: SCContext.streamQueue)
            if #available(macOS 13, *) { try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: SCContext.streamQueue) }
            if !audioOnly {
                guard isStillOwned() else { await cleanupLostOwnership(); return }
                step = "output"
                try await MainActor.run {
                    guard isStillOwned() else { return }
                    try self.initVideo(conf: conf)
                    writerBox.writer = SCContext.vW
                }
                guard isStillOwned() else { await cleanupLostOwnership(); return }
            }
            // 写入器就绪后再启动麦克风；写入要等 startSession 之后（sessionStarted）才会发生
            if SCContext.recMic {
                guard isStillOwned() else { await cleanupLostOwnership(); return }
                step = "microphone"
                if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined && !SCContext.recQuiet {
                    let granted = await AVCaptureDevice.requestAccess(for: .audio)
                    Analytics.microphonePermission(granted: granted, context: "recording")
                }
                guard isStillOwned() else { await cleanupLostOwnership(); return }
                // Wait for any picker mic preview session to finish stopping before opening the mic hardware.
                await MicPreviewMonitor.shared.stopAllAndWait()
                guard isStillOwned() else { await cleanupLostOwnership(); return }
                try await MainActor.run { try self.startMicRecording() }
            }
            guard isStillOwned() else { await cleanupLostOwnership(); return }
            step = "capture"
            try await stream.startCapture()
            await MainActor.run {
                if isStillOwned() {
                    SCContext.stream = stream
                }
            }
        } catch {
            print("capture failed: \(error)")
            if isStillOwned() {
                abortRecording(reason: error.localizedDescription, step: step, error: error)
            } else {
                await cleanupLostOwnership()
            }
            return
        }
        // 启动期间用户可能已经停止或重启了录制
        guard isStillOwned() else {
            // stopRecording() 在 startCapture 完成前就执行了，那时停不掉这个 stream：在这里补停，
            // 否则它会一直采集（录制指示一直亮），回调还可能写进下一次录制
            await cleanupLostOwnership()
            return
        }
        let watchPath = await MainActor.run { SCContext.filePath }
        HiddenAppsWatcher.start(stream: stream, filter: filter)
        Analytics.recordingStarted(SCContext.streamType, id: attemptID)
        DispatchQueue.main.async {
            guard isStillOwned() else { return }
            // Open the chosen camera overlay only after capture is running (#119) so a failed
            // start never leaves the webcam preview/LED active.
            if !audioOnly, SCContext.streamType != .window, SCContext.streamType != .windows, SCContext.recordCam.isEmpty,
               let name = ud.string(forKey: "autoCamera"), !name.isEmpty,
               AVCaptureDevice.authorizationStatus(for: .video) == .authorized,
               let camera = SCContext.getCameras().first(where: { $0.localizedName == name }) {
                SCContext.recordCam = name
                self.recordingCamera(with: camera)
            }
            if !audioOnly { self.registerGlobalMouseMonitor() }
            if let watchPath {
                DiskSpace.startMonitoring(watchPath) { free in
                    let msg = String(format: "The output disk is almost full, only %@ left.".local, DiskSpace.formatted(free))
                    SCContext.showNotification(title: "Recording Stopped".local, body: msg, id: "quickrecorder.error.\(UUID().uuidString)")
                    SCContext.stopRecording(reason: "lowDiskSpace")
                }
            }
            updateStatusBar()
        }
    }

    func prepareAudioRecording() throws {
        var fileEnding = audioFormat.rawValue
        var fileType = AVFileType.m4a
        let encorder = fileEnding == AudioFormat.mp3.rawValue ? "aac" : fileEnding
        switch fileEnding { // todo: I'd like to store format info differently
            case AudioFormat.mp3.rawValue: fallthrough
            case AudioFormat.aac.rawValue: fallthrough
            case AudioFormat.alac.rawValue: fileEnding = "m4a"
            case AudioFormat.flac.rawValue: fileEnding = "flac"; fileType = .caf
            case AudioFormat.opus.rawValue: fileEnding = "caf"; fileType = .caf
            default: assertionFailure("loaded unknown audio format: ".local + fileEnding)
        }
        let pathExts: [String]
        if SCContext.recMic && SCContext.streamType == .systemaudio {
            pathExts = ["qma", fileEnding, "mp3"]
        } else if audioFormat == .mp3 {
            pathExts = ["mp3", "m4a"]
        } else {
            pathExts = [fileEnding]
        }
        let path = SCContext.uniqueFilePath(extensions: pathExts)
        if SCContext.recMic && SCContext.streamType == .systemaudio {
            var packagePath = "\(path).qma"
            if SCContext.recRemuxAudio {
                // Keep the intended output base for the mixed file, and pick a non-colliding
                // staging `.qma` package if a sibling `.qma` already exists (e.g. script `-o foo.m4a`).
                SCContext.recAudioOutputBase = path
                if fd.fileExists(atPath: packagePath) {
                    var n = 2
                    repeat {
                        packagePath = "\(path) (\(n)).qma"
                        n += 1
                    } while fd.fileExists(atPath: packagePath)
                }
            }
            SCContext.filePath = packagePath
            SCContext.filePath1 = "\(packagePath)/sys.\(fileEnding)"
            SCContext.filePath2 = "\(packagePath)/mic.\(fileEnding)"
            let infoJsonURL = "\(packagePath)/info.json".url
            let jsonString = "{\"format\": \"\(fileEnding)\", \"encoder\": \"\(encorder)\", \"exportMP3\": \(audioFormat.rawValue == AudioFormat.mp3.rawValue), \"sysVol\": 1.0, \"micVol\": 1.0}"
            do {
                try fd.createDirectory(at: packagePath.url, withIntermediateDirectories: true, attributes: nil)
                try jsonString.write(to: infoJsonURL, atomically: true, encoding: .utf8)
                
                SCContext.audioFile = try AVAudioFile(forWriting: SCContext.filePath1.url, settings: SCContext.updateAudioSettings(), commonFormat: .pcmFormatFloat32, interleaved: false)

                let sampleRate = (micDevice == "default" && enableAEC) ? 48000 : (SCContext.getSampleRate() ?? 48000)
                let settings = SCContext.updateAudioSettings(rate: sampleRate)
                let writer = try AVAssetWriter(outputURL: SCContext.filePath2.url, fileType: fileType)
                if fileType == .m4a {
                    writer.movieFragmentInterval = CMTime(seconds: 10, preferredTimescale: 600)
                }
                let micInput = AVAssetWriterInput(mediaType: AVMediaType.audio, outputSettings: settings)
                micInput.expectsMediaDataInRealTime = true
                guard writer.canAdd(micInput) else { throw RecordingError("Unable to add the microphone track to the recording.", code: "micTrack") }
                writer.add(micInput)
                guard writer.startWriting() else {
                    throw writer.error ?? RecordingError("Unable to start writing the microphone track.", code: "micWriterStart")
                }
                SCContext.micInput = micInput
                SCContext.vW = writer
            } catch {
                // 清理半成品文件包，避免留下无法打开的 .qma
                SCContext.audioFile = nil
                try? fd.removeItem(atPath: packagePath)
                throw error
            }
            //SCContext.audioFile2 = try! AVAudioFile(forWriting: SCContext.filePath2.url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        } else if audioFormat == .mp3 {
            // Write the intermediate M4A to a unique temporary file so an existing sibling
            // `<base>.m4a` is never overwritten or deleted after MP3 conversion.
            SCContext.filePath = "\(path).mp3"
            SCContext.filePath1 = fd.temporaryDirectory.appendingPathComponent("tinyrecorder-\(UUID().uuidString).m4a").path
            SCContext.audioFile = try AVAudioFile(forWriting: SCContext.filePath1.url, settings: SCContext.updateAudioSettings(), commonFormat: .pcmFormatFloat32, interleaved: false)
        } else {
            SCContext.filePath = "\(path).\(fileEnding)"
            SCContext.filePath1 = SCContext.filePath
            SCContext.audioFile = try AVAudioFile(forWriting: SCContext.filePath.url, settings: SCContext.updateAudioSettings(), commonFormat: .pcmFormatFloat32, interleaved: false)
        }
    }
}

/// 让「App 排除列表」（UserDefaults 键 hiddenApps）对录制中途才启动（或重新启动）的 App 也生效。
/// prepRecord() 建过滤器时只能排除当时已在运行的 App。「全屏」「屏幕区域」录制期间，这里观察运行中的
/// App 列表（App 一开始启动就会出现在列表里，比「启动完成」通知早得多，Edge 要早两秒多），并低频轮询兜底；
/// 发现名单内 App 有未被排除的进程时，重新获取 SCShareableContent，按原过滤器（同一显示器、原来的
/// exceptingWindows 和 includeMenuBar）补上排除，再用 updateContentFilter 应用。
/// 名单内 App 已经有窗口、排除却还没生效的那一小段（实测约 0.15 秒）不写入画面，录像短暂停在上一帧，
/// 保证一帧都不漏。除 holdUntil（加锁）外，所有状态只在主线程读写。
final class HiddenAppsWatcher {
    private static var shared: HiddenAppsWatcher?

    // 定格：采集时间早于 holdUntil 的画面帧不写入；等待排除生效时为 +∞。录制回调线程也会读，所以加锁
    private static let holdLock = NSLock()
    private static var holdUntil = CMTime.zero
    private var holdTimeout: DispatchWorkItem?

    private let filter: SCContentFilter          // prepRecord() 建的过滤器，用来认出是哪一次录制
    private let display: SCDisplay
    private let except: [SCWindow]
    private let extraBundleIDs: Set<String>      // 本次录制开启的系统级排除（控制中心 / 系统通知）
    private var excluded: [SCRunningApplication] // 当前过滤器排除的 App
    private var stream: SCStream?
    private var appsObservation: NSKeyValueObservation?
    private var pollTimer: Timer?
    private var windowTimer: Timer?
    private var windowTimerInterval: TimeInterval = 0
    private var firstSeen = [pid_t: CFTimeInterval]()      // 在运行但还没被排除的名单内进程 → 第一次发现的单调时间
    private var windowSeen = Set<pid_t>()                  // 其中已经有窗口出现在屏幕上的
    private var lastFetch: CFTimeInterval = -.infinity
    private var isUpdating = false
    private var needsCheck = false

    private init(filter: SCContentFilter, display: SCDisplay, excluded: [SCRunningApplication], except: [SCWindow], extraBundleIDs: Set<String>) {
        self.filter = filter
        self.display = display
        self.excluded = excluded
        self.except = except
        self.extraBundleIDs = extraBundleIDs
    }

    /// prepRecord() 建好「全屏」「屏幕区域」的过滤器后调用（主线程）
    static func prepare(filter: SCContentFilter, display: SCDisplay, excluded: [SCRunningApplication], except: [SCWindow], extraBundleIDs: Set<String> = []) {
        stop()
        shared = HiddenAppsWatcher(filter: filter, display: display, excluded: excluded, except: except, extraBundleIDs: extraBundleIDs)
    }

    /// stream 用 filter 开始采集后调用（任意线程）；filter 不是 prepare() 登记的那个就什么都不做
    static func start(stream: SCStream, filter: SCContentFilter) {
        DispatchQueue.main.async {
            guard let watcher = shared, watcher.filter === filter, watcher.stream == nil,
                  SCContext.stream === stream else { return }
            watcher.stream = stream
            // App 一开始启动（向 LaunchServices 登记）就会加进这个列表；KVO 在主 run loop 上回调
            watcher.appsObservation = NSWorkspace.shared.observe(\.runningApplications) { [weak watcher] _, _ in
                DispatchQueue.main.async { watcher?.check() }
            }
            // 兜底：漏掉的变化，以及迟迟没出现在 SCShareableContent 里的 App
            let timer = Timer(timeInterval: 2, repeats: true) { [weak watcher] _ in watcher?.check() }
            RunLoop.main.add(timer, forMode: .common)
            watcher.pollTimer = timer
            // 选择屏幕/区域之后、开始采集之前启动的 App 也不在过滤器里
            watcher.check()
        }
    }

    /// 录制回调（streamQueue）里对每一帧画面调用：是否要丢掉这一帧（定格）
    static func shouldDropFrame(_ sample: CMSampleBuffer) -> Bool {
        holdLock.lock(); defer { holdLock.unlock() }
        return CMTimeCompare(CMSampleBufferGetPresentationTimeStamp(sample), holdUntil) < 0
    }

    /// 开始定格：名单内 App 已经有窗口（或窗口已在屏幕上），排除还没生效
    private func hold() {
        Self.holdLock.lock()
        let wasHolding = Self.holdUntil == .positiveInfinity
        Self.holdUntil = .positiveInfinity
        Self.holdLock.unlock()
        guard !wasHolding else { return }
        // 保底：2 秒内排除还没生效也恢复写入，画面不会一直卡住
        let timeout = DispatchWorkItem { [weak self] in
            print("Hidden app not excluded after 2 s, writing frames again")
            self?.releaseHold(margin: 0)
        }
        holdTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: timeout)
    }

    /// 结束定格：只写采集时间晚于「现在 + margin」的画面（之前采集的可能还是旧过滤器的画面）
    private func releaseHold(margin: Double) {
        holdTimeout?.cancel()
        holdTimeout = nil
        Self.holdLock.lock()
        if Self.holdUntil == .positiveInfinity {
            Self.holdUntil = CMTimeAdd(CMClockGetTime(CMClockGetHostTimeClock()), CMTime(seconds: margin, preferredTimescale: 1000))
        }
        Self.holdLock.unlock()
    }

    private static func resetHold() {
        holdLock.lock()
        holdUntil = .zero
        holdLock.unlock()
    }

    /// 录制停止时调用（任意线程安全：立即解除帧定格，主线程清理计时器与观察者）
    static func stop() {
        resetHold()
        let tearDown = {
            guard let watcher = shared else { return }
            shared = nil
            watcher.holdTimeout?.cancel()
            watcher.holdTimeout = nil
            watcher.appsObservation?.invalidate()
            watcher.appsObservation = nil
            watcher.pollTimer?.invalidate()
            watcher.pollTimer = nil
            watcher.windowTimer?.invalidate()
            watcher.windowTimer = nil
            watcher.stream = nil
        }
        if Thread.isMainThread { tearDown() } else { DispatchQueue.main.async(execute: tearDown) }
    }

    /// 要排除的 bundle ID：当前的排除名单，加上本次录制已经排除的与系统级排除（控制中心 / 系统通知）
    private var bundleIDs: Set<String> {
        var ids = Set(excluded.map { $0.bundleIdentifier })
        ids.formUnion(extraBundleIDs)
        if let data = ud.data(forKey: "hiddenApps"),
           let apps = try? JSONDecoder().decode([AppInfo].self, from: data) {
            ids.formUnion(apps.map { $0.bundleID })
        }
        return ids
    }

    /// 找出在运行但还没被排除的名单内 App，有的话更新过滤器
    private func check(retry: Bool = false) {
        guard Self.shared === self, let stream = stream else { return }
        guard SCContext.stream === stream else { Self.stop(); return }
        let ids = bundleIDs
        let known = Set(excluded.map { $0.processID })
        let missing = Set(NSWorkspace.shared.runningApplications.filter { app in
            guard let id = app.bundleIdentifier else { return false }
            return ids.contains(id) && !known.contains(app.processIdentifier)
        }.map { $0.processIdentifier })
        let now = CACurrentMediaTime()
        firstSeen = firstSeen.filter { missing.contains($0.key) }
        windowSeen.formIntersection(missing)
        var isNew = false
        for pid in missing where firstSeen[pid] == nil {
            firstSeen[pid] = now
            isNew = true
        }
        watchWindows(!missing.isEmpty)
        // 窗口观察触发的定格，在没有待排除的进程后就可以结束了
        if missing.isEmpty { releaseHold(margin: 0.1) }
        // 新发现的马上查，刚发现 10 秒内反复查（见 finish()），之后仍找不到的（比如没有窗口的进程）每 10 秒查一次
        guard !missing.isEmpty, isNew || retry || (now - lastFetch) >= 10 else { return }
        guard !isUpdating else { needsCheck = true; return }
        // 没有权限时不碰 SCK（会弹授权框）
        guard CGPreflightScreenCaptureAccess() else { return }
        isUpdating = true
        lastFetch = now
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: false) { content, error in
            DispatchQueue.main.async {
                let fresh = content?.applications.filter { ids.contains($0.bundleIdentifier) } ?? []
                let found = fresh.filter { !known.contains($0.processID) }
                guard Self.shared === self, SCContext.stream === stream, !found.isEmpty else {
                    if let error = error { print("Failed to get shareable content: \(error.localizedDescription)") }
                    self.finish()
                    return
                }
                // 实测能列出来时它通常已经建好窗口，窗口随时会出现在屏幕上：排除生效前先定格
                self.hold()
                // 已排除且还在运行的 App 保留（关掉所有窗口的 App 可能暂时不在 SCShareableContent 里）
                let freshPIDs = Set(fresh.map { $0.processID })
                let apps = fresh + self.excluded.filter {
                    !freshPIDs.contains($0.processID) && NSRunningApplication(processIdentifier: $0.processID) != nil
                }
                // 与 prepRecord() 建的过滤器相同，只是排除的 App 换成最新的
                let newFilter = SCContentFilter(display: self.display, excludingApplications: apps, exceptingWindows: self.except)
                if #available(macOS 14.2, *) { newFilter.includeMenuBar = self.filter.includeMenuBar }
                stream.updateContentFilter(newFilter) { error in
                    DispatchQueue.main.async {
                        guard Self.shared === self, SCContext.stream === stream else { return }
                        if let error = error {
                            print("Failed to update the content filter: \(error.localizedDescription)")
                            self.releaseHold(margin: 0)
                        } else {
                            self.excluded = apps
                            // 刚排除的进程不再算「待排除」，免得窗口观察又为它们定格
                            let excludedPIDs = Set(apps.map { $0.processID })
                            self.firstSeen = self.firstSeen.filter { !excludedPIDs.contains($0.key) }
                            self.windowSeen.subtract(excludedPIDs)
                            print("Excluded hidden app launched during the recording: pid \(found.map { "\($0.processID)" }.joined(separator: ","))")
                            // 余量 0.1 秒：兜住更新前采集、更新后才送到的画面
                            self.releaseHold(margin: 0.1)
                        }
                        self.finish()
                    }
                }
            }
        }
    }

    /// 一次获取/更新结束：期间有新情况就马上再查；名单内 App 刚发现不久就 0.1 秒后重试
    private func finish() {
        isUpdating = false
        if needsCheck { needsCheck = false; check(retry: true); return }
        let now = CACurrentMediaTime()
        if firstSeen.values.contains(where: { (now - $0) < 10 }) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.check(retry: true) }
        }
    }

    /// 有名单内 App 没被排除时看它的窗口有没有出现在屏幕上（刚发现 10 秒内每 20 ms 看一次，之后每 0.5 秒），
    /// 出现了就马上重新获取 SCShareableContent。读窗口列表很便宜（实测约 0.25 ms），也不需要录屏权限。
    private func watchWindows(_ on: Bool) {
        guard on else {
            windowTimer?.invalidate()
            windowTimer = nil
            windowTimerInterval = 0
            return
        }
        let now = CACurrentMediaTime()
        let desiredInterval: TimeInterval = firstSeen.values.contains(where: { (now - $0) < 10 }) ? 0.02 : 0.5
        guard windowTimer == nil || windowTimerInterval != desiredInterval else { return }
        windowTimer?.invalidate()
        let timer = Timer(timeInterval: desiredInterval, repeats: true) { [weak self] _ in self?.checkWindows() }
        RunLoop.main.add(timer, forMode: .common)
        windowTimer = timer
        windowTimerInterval = desiredInterval
    }

    private func checkWindows() {
        let known = Set(excluded.map { $0.processID })
        let pending = firstSeen.filter { !windowSeen.contains($0.key) && !known.contains($0.key) }
        guard !pending.isEmpty else { watchWindows(false); return }
        let now = CACurrentMediaTime()
        let desiredInterval: TimeInterval = pending.values.contains(where: { (now - $0) < 10 }) ? 0.02 : 0.5
        if windowTimerInterval != desiredInterval {
            watchWindows(true)
        }
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let owners = Set(windows.compactMap { $0[kCGWindowOwnerPID as String] as? pid_t })
        let appeared = Set(pending.keys).intersection(owners)
        guard !appeared.isEmpty else { return }
        windowSeen.formUnion(appeared)
        hold()
        check(retry: true)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        return deviceDescription[NSDeviceDescriptionKey(rawValue: "NSScreenNumber")] as? CGDirectDisplayID
    }
    var isMainScreen: Bool {
        guard let id = self.displayID else { return false }
        return (CGDisplayIsMain(id) == 1)
    }
}

extension SCDisplay {
    var nsScreen: NSScreen? {
        return NSScreen.screens.first(where: { $0.displayID == self.displayID })
    }
}

extension AppDelegate {
    func initVideo(conf: SCStreamConfiguration) throws {
        SCContext.startTime = nil

        let fileEnding = videoFormat.rawValue
        var fileType: AVFileType?
        switch fileEnding {
            case VideoFormat.mov.rawValue: fileType = AVFileType.mov
            case VideoFormat.mp4.rawValue: fileType = AVFileType.mp4
            default: assertionFailure("loaded unknown video format".local)
        }

        guard let videoFileType = fileType else { throw RecordingError(String(format: "Unknown video format: %@".local, fileEnding), code: "videoFormat") }
        let basePath = SCContext.uniqueFilePath(extensions: [
            fileEnding,
            "\(fileEnding).\(fileEnding)",
            "\(fileEnding).\(fileEnding).\(fileEnding)",
        ])
        if SCContext.recRemuxAudio && SCContext.recMic && SCContext.recWinSound {
            // Stage in a same-folder hidden dotfile so Desktop recordings never show a visible
            // `.mp4.mp4.mp4` temp file while keeping same-volume atomic move and crash recovery.
            let baseURL = URL(fileURLWithPath: basePath)
            let hiddenName = ".\(baseURL.lastPathComponent).\(fileEnding).\(fileEnding).\(fileEnding)"
            SCContext.filePath = baseURL.deletingLastPathComponent().appendingPathComponent(hiddenName).path
        } else {
            SCContext.filePath = "\(basePath).\(fileEnding)"
        }
        let writer = try AVAssetWriter(outputURL: SCContext.filePath.url, fileType: videoFileType)
        // Write the movie in 10-second fragments: if the app crashes, is killed or the Mac
        // loses power, everything up to the last fragment stays playable instead of the
        // whole file being lost ("moov atom not found", #129 #120 #256 ...).
        writer.movieFragmentInterval = CMTime(seconds: 10, preferredTimescale: 600)
        writer.metadata = SCContext.recordingMetadata()
        SCContext.vW = writer
        let encoderIsH265 = (encoder.rawValue == Encoder.h265.rawValue) || recordHDR
        let fpsMultiplier: Double = Double(frameRate)/8
        let encoderMultiplier: Double = encoderIsH265 ? 0.5 : 0.9
        let resolution = Double(max(600, conf.width)) * Double(max(600, conf.height))
        var qualityMultiplier = 1 - (log10(sqrt(resolution) * fpsMultiplier) / 5)
        switch videoQuality {
            case 0.3: qualityMultiplier = max(0.1, qualityMultiplier)
            case 0.7: qualityMultiplier = max(0.4, min(0.6, qualityMultiplier * 3))
            default: qualityMultiplier = 1.0
        }
        let h264Level = AVVideoProfileLevelH264HighAutoLevel
        let h265Level = recordHDR ? kVTProfileLevel_HEVC_Main10_AutoLevel : kVTProfileLevel_HEVC_Main_AutoLevel

        let targetBitrate = resolution * fpsMultiplier * encoderMultiplier * qualityMultiplier * (recordHDR ? 2 : 1)
        print("framerate set in app: \(frameRate)")
        print("target bitrate: \(targetBitrate/1000000)")

        var videoSettings: [String: Any] = [
            AVVideoCodecKey: encoderIsH265 ? ((withAlpha && !recordHDR) ? AVVideoCodecType.hevcWithAlpha : AVVideoCodecType.hevc) : AVVideoCodecType.h264,
            // yes, not ideal if we want more than these encoders in the future, but it's ok for now
            AVVideoWidthKey: conf.width,
            AVVideoHeightKey: conf.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoProfileLevelKey: encoderIsH265 ? h265Level : h264Level,
                AVVideoAverageBitRateKey: max(200000, Int(targetBitrate)),
                AVVideoExpectedSourceFrameRateKey: frameRate,
                // No B-frames by default: ScreenCaptureKit only delivers frames when the screen
                // changes, and with frame reordering a long still period produced huge composition
                // offsets that make ffmpeg-based players (IINA, mpv, LosslessCut) drop all audio
                // (#291). Settings › Video › "Smaller Files (B-Frames)" turns them back on.
                AVVideoAllowFrameReorderingKey: ud.bool(forKey: "allowBFrames"),
            ] as [String : Any]
        ]
        
        if recordHDR {
            // Tag HDR files as BT.2020 / PQ; untagged files were reported as incompatible (#149)
            videoSettings[AVVideoColorPropertiesKey] = [
                AVVideoTransferFunctionKey: AVVideoTransferFunction_SMPTE_ST_2084_PQ,
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020] as [String : Any]
        } else {
            videoSettings[AVVideoColorPropertiesKey] = [
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2] as [String : Any]
        }
        
        let videoInput = AVAssetWriterInput(mediaType: AVMediaType.video, outputSettings: videoSettings)
        videoInput.expectsMediaDataInRealTime = true
        guard writer.canAdd(videoInput) else { throw RecordingError("Unable to add the video track with the current encoder settings.", code: "videoTrack") }
        writer.add(videoInput)
        SCContext.vwInput = videoInput

        // Only add the system audio track when system audio is captured; otherwise the file
        // got an empty audio track (#51)
        if #available(macOS 13, *), conf.capturesAudio {
            var audioSettings = SCContext.updateAudioSettings(forVideo: true)
            if !writer.canApply(outputSettings: audioSettings, forMediaType: .audio) {
                audioSettings = SCContext.updateAudioSettings(format: AudioFormat.aac.rawValue, forVideo: true)
            }
            let audioInput = AVAssetWriterInput(mediaType: AVMediaType.audio, outputSettings: audioSettings)
            audioInput.expectsMediaDataInRealTime = true
            guard writer.canAdd(audioInput) else { throw RecordingError("Unable to add the audio track to the recording.", code: "audioTrack") }
            writer.add(audioInput)
            SCContext.awInput = audioInput
        }

        if SCContext.recMic {
            let sampleRate = (micDevice == "default" && enableAEC) ? 48000 : (SCContext.getSampleRate() ?? 48000)
            var settings = SCContext.updateAudioSettings(rate: sampleRate, forVideo: true)
            if !writer.canApply(outputSettings: settings, forMediaType: .audio) {
                settings = SCContext.updateAudioSettings(format: AudioFormat.aac.rawValue, rate: sampleRate, forVideo: true)
            }
            
            let micInput = AVAssetWriterInput(mediaType: AVMediaType.audio, outputSettings: settings)
            micInput.expectsMediaDataInRealTime = true
            guard writer.canAdd(micInput) else { throw RecordingError("Unable to add the microphone track to the recording.", code: "micTrack") }
            writer.add(micInput)
            SCContext.micInput = micInput
        }
        guard writer.startWriting() else {
            throw writer.error ?? RecordingError("Unable to start writing the video file.", code: "videoWriterStart")
        }
        // The microphone is started by record() right after this
    }
    
    func startMicRecording() throws {
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            throw RecordingError("TinyRecorder needs permission to record your microphone.", code: "micPermission")
        }
        if micDevice == "default" {
            if enableAEC {
                var level = AUVoiceIOOtherAudioDuckingLevel.mid
                switch AECLevel {
                    case "min": level = .min
                    case "max": level = .max
                    default: level = .mid
                }
                try SCContext.AECEngine.startAudioStream(enableAEC: enableAEC, duckingLevel: level, audioBufferHandler: { pcmBuffer in
                    // 在回调线程上立即转换（会拷贝数据），再交给串行队列写入
                    guard let sample = pcmBuffer.sampleBuffer(hostTime: nil) else { return }
                    SCContext.streamQueue.async { SCContext.appendMicSample(sample) }
                })
                SCContext.aecStarted = true
            } else {
                try SCContext.startMicTap()
            }
        } else if SCContext.getCurrentMic() != nil {
            guard AudioRecorder.shared.setupAudioCapture() else {
                throw RecordingError("Unable to access the selected microphone.", code: "micDevice")
            }
            AudioRecorder.shared.start()
        } else {
            // Selected external mic is disconnected (e.g. unplugged before a hotkey/CLI/URL start):
            // fall back cleanly to the default microphone instead of aborting the recording.
            do {
                try SCContext.startMicTap()
                Analytics.micFallback(trigger: "startMissing", result: "ok")
            } catch {
                Analytics.micFallback(trigger: "startMissing", result: "failed")
                throw error
            }
            if !SCContext.recQuiet {
                SCContext.showNotification(
                    title: "Switched to Default Microphone".local,
                    body: "The selected microphone disconnected. Recording continues with the default microphone.".local,
                    id: "quickrecorder.mic.fallback"
                )
            }
        }
    }
    
    func outputVideoEffectDidStart(for stream: SCStream) {
        let id = ObjectIdentifier(stream)
        let delay = TimeInterval(poSafeDelay)
        DispatchQueue.main.async {
            if !SCContext.recordCam.isEmpty {
                SCContext.suspendedCameraNameForPresenter = SCContext.recordCam
            }
            if SCContext.captureSession != nil || camWindow.isVisible {
                SCContext.stopWebcamOverlaySession()
            }
        }
        print("[Presenter Overlay ON]")
        SCContext.streamQueue.async {
            guard SCContext.activeStream == id else { return }
            SCContext.isPresenterON = true
            SCContext.isCameraReady = false
            SCContext.streamQueue.asyncAfter(deadline: .now() + delay) {
                guard SCContext.activeStream == id, SCContext.isPresenterON else { return }
                SCContext.isCameraReady = true
            }
        }
    }
    
    func outputVideoEffectDidStop(for stream: SCStream) {
        let id = ObjectIdentifier(stream)
        print("[Presenter Overlay OFF]")
        SCContext.streamQueue.async {
            guard SCContext.activeStream == id else { return }
            SCContext.presenterType = "OFF"
            SCContext.isPresenterON = false
            SCContext.isCameraReady = false
        }
        DispatchQueue.main.async {
            guard SCContext.stream != nil,
                  let savedCam = SCContext.suspendedCameraNameForPresenter,
                  !savedCam.isEmpty else { return }
            SCContext.suspendedCameraNameForPresenter = nil
            if let camera = SCContext.getCameras().first(where: { $0.localizedName == savedCam }) {
                SCContext.recordCam = savedCam
                self.recordingCamera(with: camera)
            }
        }
    }
    
    private static let frameSaveCIContext = CIContext()
    private static let frameSaveQueue = DispatchQueue(label: "com.33to9.TinyRecorder.frameSave", qos: .userInitiated)

    /// Renders a screen `CVPixelBuffer` immediately (so SCStream's IOSurface isn't pinned) and
    /// writes PNG off `streamQueue`, then notifies the user whether the frame was saved.
    func saveFrameBuffer(_ imageBuffer: CVPixelBuffer, isHDR: Bool) {
        let url = "\(SCContext.uniqueFilePath(capture: true, extensions: ["png"])).png".url
        let baseCI = CIImage(cvPixelBuffer: imageBuffer)
        if !isHDR {
            guard let cgImage = Self.frameSaveCIContext.createCGImage(baseCI, from: baseCI.extent) else {
                SCContext.showNotification(title: "Failed to save file".local, body: "Unable to render the current frame.".local, id: "quickrecorder.error.\(UUID().uuidString)")
                return
            }
            Self.frameSaveQueue.async {
                if let error = ScriptTargets.writeImage(cgImage, to: url.path) {
                    print("Error saving frame: \(error)")
                    SCContext.showNotification(title: "Failed to save file".local, body: error, id: "quickrecorder.error.\(UUID().uuidString)")
                } else {
                    SCContext.showNotification(title: "Frame Saved".local, body: String(format: "File saved to: %@".local, url.path), id: "quickrecorder.frame.\(UUID().uuidString)")
                }
            }
        } else {
            let colorSpace = CGColorSpace(name: CGColorSpace.itur_2100_PQ) ?? CGColorSpaceCreateDeviceRGB()
            // Image exposure needs to be increased by one stop to match the original
            let adjusted = baseCI.applyingFilter("CIExposureAdjust", parameters: ["inputEV": 1.0])
            guard let cgImage = Self.frameSaveCIContext.createCGImage(adjusted, from: adjusted.extent, format: .RGBA16, colorSpace: colorSpace) else {
                SCContext.showNotification(title: "Failed to save file".local, body: "Unable to render the current frame.".local, id: "quickrecorder.error.\(UUID().uuidString)")
                return
            }
            Self.frameSaveQueue.async {
                let outCI = CIImage(cgImage: cgImage)
                do {
                    if #available(macOS 14.0, *) {
                        try Self.frameSaveCIContext.writePNGRepresentation(of: outCI, to: url, format: .RGB10, colorSpace: colorSpace)
                    } else {
                        try Self.frameSaveCIContext.writePNGRepresentation(of: outCI, to: url, format: .RGBA8, colorSpace: colorSpace)
                    }
                    SCContext.showNotification(title: "Frame Saved".local, body: String(format: "File saved to: %@".local, url.path), id: "quickrecorder.frame.\(UUID().uuidString)")
                } catch {
                    print("Error saving HDR frame: \(error)")
                    SCContext.showNotification(title: "Failed to save file".local, body: error.localizedDescription, id: "quickrecorder.error.\(UUID().uuidString)")
                }
            }
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of outputType: SCStreamOutputType) {
        // 运行在 streamQueue 上：只处理当前录制的 stream，忽略已放弃的旧 stream
        if SCContext.activeStream != ObjectIdentifier(stream) { return }
        // 本回调运行在 SCContext.streamQueue（串行）上
        if SCContext.isStopping { return }
        // 纯音频录制时的屏幕帧没有用处，也不能参与暂停偏移计算
        if outputType == .screen && SCContext.streamType == .systemaudio { return }
        if SCContext.isPaused { return }
        guard sampleBuffer.isValid else { return }
        // 写入器在录制中途失败：停止录制并提示（只触发一次）
        if let writer = SCContext.vW, writer.status == .failed {
            SCContext.handleWriterFailure(writer.error)
            return
        }
        let streamID = ObjectIdentifier(stream)
        var SampleBuffer = sampleBuffer
        switch outputType {
        case .screen:
            if (SCContext.screen == nil && SCContext.window == nil && SCContext.application == nil) || SCContext.streamType == .systemaudio { break }
            guard let attachmentsArray = CMSampleBufferGetSampleAttachmentsArray(SampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
                  let attachments = attachmentsArray.first else { return }
            guard let statusRawValue = attachments[SCStreamFrameInfo.status] as? Int,
                  let status = SCFrameStatus(rawValue: statusRawValue),
                  status == .complete else { return }
            // 名单内 App 正在被排除：这段画面不写入，录像停在上一帧（见 HiddenAppsWatcher）
            if HiddenAppsWatcher.shouldDropFrame(SampleBuffer) { return }
            if let imageBuffer = SampleBuffer.imageBuffer {
                SCContext.latestScreenPixelBuffer = imageBuffer
                if SCContext.saveFrame {
                    SCContext.saveFrame = false
                    saveFrameBuffer(imageBuffer, isHDR: recordHDR)
                }
            }
            if !SCContext.consumeResume(SampleBuffer) { return }
            
            guard let writer = SCContext.vW, writer.status == .writing, let videoInput = SCContext.vwInput else { return }
            if !SCContext.sessionStarted {
                let startPTS = CMSampleBufferGetPresentationTimeStamp(SampleBuffer)
                guard startPTS.isNumeric else { return }
                writer.startSession(atSourceTime: startPTS)
                SCContext.sessionStartTime = startPTS
                SCContext.markSessionStarted()
            }
            if CMTimeCompare(SCContext.timeOffset, CMTime.zero) > 0 {
                guard let adjusted = SCContext.adjustTime(sample: SampleBuffer, by: SCContext.timeOffset) else { return }
                SampleBuffer = adjusted
            }
            let pts = CMSampleBufferGetPresentationTimeStamp(SampleBuffer)
            guard pts.isNumeric else { return }
            if let start = SCContext.sessionStartTime, CMTimeCompare(pts, start) < 0 { return }
            if let prev = SCContext.lastVideoPTS, CMTimeCompare(pts, prev) <= 0 { print("Skip this frame"); return }
            var end = pts
            let dur = CMSampleBufferGetDuration(SampleBuffer)
            if dur.isNumeric && dur.value > 0 { end = CMTimeAdd(end, dur) }
            if videoInput.isReadyForMoreMediaData {
                if #available(macOS 14.2, *) {
                    if let rect = attachments[.presenterOverlayContentRect] as? [String: Any],
                       let x = rect["X"] as? CGFloat {
                        var type = "np"
                        let off = (x == .infinity)
                        let small = (x == 0.0)
                        let big = (!off && !small)
                        if off { type = "OFF" } else if small { type = "Small" } else if big { type = "Big" }
                        if type != SCContext.presenterType {
                            print("Presenter Overlay set to \"\(type)\"!")
                            SCContext.isCameraReady = false
                            let delay = TimeInterval(poSafeDelay)
                            SCContext.streamQueue.asyncAfter(deadline: .now() + delay) {
                                guard SCContext.activeStream == streamID else { return }
                                SCContext.isCameraReady = true
                            }
                            SCContext.presenterType = type
                        }
                    }
                }
                if SCContext.isPresenterON && !SCContext.isCameraReady { break }
                if SCContext.firstFrame == nil { SCContext.firstFrame = SampleBuffer }
                if videoInput.append(SampleBuffer) {
                    SCContext.lastVideoPTS = pts
                    SCContext.updateLastPTS(end)
                } else {
                    SCContext.handleWriterFailure(writer.error)
                }
            }
            break
        case .audio:
            if !SCContext.consumeResume(SampleBuffer) { return }
            let hasOffset = CMTimeCompare(SCContext.timeOffset, CMTime.zero) > 0
            var end = CMSampleBufferGetPresentationTimeStamp(SampleBuffer)
            let audioDur = CMSampleBufferGetDuration(SampleBuffer)
            if audioDur.isNumeric && audioDur.value > 0 { end = CMTimeAdd(end, audioDur) }
            // lastPTS 记录的是扣除暂停偏移后的时间线
            if hasOffset { end = CMTimeSubtract(end, SCContext.timeOffset) }
            if SCContext.streamType == .systemaudio { // write directly to file if not video recording
                if !SCContext.sessionStarted {
                    let startPTS = CMSampleBufferGetPresentationTimeStamp(SampleBuffer)
                    // qma 模式下 vW 是麦克风写入器，以首个系统音频时间戳开始会话
                    if let writer = SCContext.vW {
                        guard writer.status == .writing, startPTS.isNumeric else { return }
                        writer.startSession(atSourceTime: startPTS)
                        SCContext.sessionStartTime = startPTS
                    }
                    SCContext.markSessionStarted()
                }
                if !SCContext.recMic {
                    AudioLevelMonitor.shared.pushSystemLevel(AudioMeter.measureLevel(from: SampleBuffer))
                }
                guard let samples = SampleBuffer.asPCMBuffer else { return }
                do {
                    try SCContext.audioFile?.write(from: samples)
                    SCContext.updateLastPTS(end)
                } catch {
                    print("audio file writing issue: \(error)")
                    SCContext.recordSystemAudioWriteError(error)
                    SCContext.handleWriterFailure(error)
                }
            } else {
                if SCContext.lastPTS == nil || !SCContext.sessionStarted { return }
                guard let writer = SCContext.vW, writer.status == .writing, let audioInput = SCContext.awInput else { return }
                if hasOffset {
                    guard let adjusted = SCContext.adjustTime(sample: SampleBuffer, by: SCContext.timeOffset) else { return }
                    SampleBuffer = adjusted
                }
                let audioPTS = CMSampleBufferGetPresentationTimeStamp(SampleBuffer)
                guard audioPTS.isNumeric else { return }
                if let start = SCContext.sessionStartTime, CMTimeCompare(audioPTS, start) < 0 { return }
                if let prev = SCContext.lastAudioPTS, CMTimeCompare(audioPTS, prev) <= 0 { return }
                if audioInput.isReadyForMoreMediaData {
                    if audioInput.append(SampleBuffer) {
                        SCContext.lastAudioPTS = audioPTS
                        SCContext.updateLastPTS(end)
                    } else {
                        SCContext.handleWriterFailure(writer.error)
                    }
                }
            }
#if compiler(>=6.0)
        case .microphone:
            break
#endif
        @unknown default:
            print("unknown stream output type")
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) { // stream error
        print("closing stream with error:\n".local, error,
              "\nthis might be due to the window closing or the user stopping from the sonoma ui".local)
        let id = ObjectIdentifier(stream)
        DispatchQueue.main.async {
            // 旧 stream 迟到的错误或已开始主动停止时，不能再弹出系统中断提示或停掉新录制
            guard SCContext.streamQueue.sync(execute: { SCContext.activeStream == id && !SCContext.isStopping }) else { return }
            // Stopping from the system's screen sharing indicator is the user's own choice;
            // anything else (sleep, lock, display change, -3821 ...) used to end the recording
            // with only "Recording Completed", so say why it stopped (#222 #142 #290).
            let nsError = error as NSError
            let fromIndicator = nsError.domain == SCStreamErrorDomain && nsError.code == SCStreamError.Code.userStopped.rawValue
            if !fromIndicator {
                SCContext.showNotification(title: "Recording Stopped by macOS".local,
                                           body: String(format: "Reason: %@\nWhat was recorded until then has been saved.".local, error.localizedDescription),
                                           id: "quickrecorder.error.\(UUID().uuidString)")
            }
            SCContext.stream = nil
            SCContext.stopRecording(reason: fromIndicator ? "systemIndicator" : "system", error: fromIndicator ? nil : error)
        }
    }
}

class AudioRecorder: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
    static let shared = AudioRecorder()
    private var captureSession: AVCaptureSession?
    private var audioInput: AVCaptureDeviceInput?
    private var audioDataOutput: AVCaptureAudioDataOutput?
    private var disconnectObserver: NSObjectProtocol?
    /// Incremented whenever recording stops cleanly so a queued disconnect fallback is cancelled.
    private var fallbackGeneration = 0

    @discardableResult
    func setupAudioCapture() -> Bool {
        stop()
        let session = AVCaptureSession()

        // Get the selected audio device (microphone)
        guard let audioDevice = SCContext.getCurrentMic() else {
            print("Unable to access microphone")
            return false
        }
        
        // Create audio input
        let input: AVCaptureDeviceInput
        do {
            input = try AVCaptureDeviceInput(device: audioDevice)
        } catch {
            print("Unable to create audio input: \(error)")
            return false
        }
        
        // Add audio input to capture session
        if session.canAddInput(input) {
            session.addInput(input)
        } else {
            print("Unable to add audio input to capture session")
            return false
        }

        // Create audio data output
        let output = AVCaptureAudioDataOutput()
        // Normalize external microphones (including multi-channel interfaces #133 and 24-bit USB mics)
        // to at most stereo 32-bit float PCM with an explicit channel layout and record that exact
        // format in SCContext.micTapFormat. If this microphone disconnects mid-recording,
        // SCContext.startMicTap() converts the fallback default microphone into the exact same format
        // and channel layout so AVAssetWriterInput keeps recording seamlessly.
        if let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(audioDevice.activeFormat.formatDescription)?.pointee,
           asbd.mSampleRate > 0, asbd.mChannelsPerFrame > 0 {
            let channels = min(max(1, Int(asbd.mChannelsPerFrame)), 2)
            var layout = AudioChannelLayout()
            layout.mChannelLayoutTag = (channels == 1) ? kAudioChannelLayoutTag_Mono : kAudioChannelLayoutTag_Stereo
            let layoutData = Data(bytes: &layout, count: MemoryLayout<AudioChannelLayout>.size)
            output.audioSettings = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: asbd.mSampleRate,
                AVNumberOfChannelsKey: channels,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
                AVChannelLayoutKey: layoutData,
            ]
            if let avLayout = AVAudioChannelLayout(layoutTag: layout.mChannelLayoutTag) {
                SCContext.micTapFormat = AVAudioFormat(
                    commonFormat: .pcmFormatFloat32,
                    sampleRate: asbd.mSampleRate,
                    interleaved: true,
                    channelLayout: avLayout
                )
            } else {
                SCContext.micTapFormat = AVAudioFormat(
                    commonFormat: .pcmFormatFloat32,
                    sampleRate: asbd.mSampleRate,
                    channels: AVAudioChannelCount(channels),
                    interleaved: true
                )
            }
        }
        // 与 SCStream 回调共用串行队列，避免与停止流程竞争
        output.setSampleBufferDelegate(self, queue: SCContext.streamQueue)
        
        // Add audio data output to capture session
        if session.canAddOutput(output) {
            session.addOutput(output)
        } else {
            print("Unable to add audio data output to capture session")
            return false
        }
        captureSession = session
        audioInput = input
        audioDataOutput = output
        let generation = fallbackGeneration
        disconnectObserver = NotificationCenter.default.addObserver(forName: .AVCaptureDeviceWasDisconnected, object: audioDevice, queue: .main) { [weak self] _ in
            guard let self, self.captureSession === session else { return }
            self.stopCaptureOnly()
            AudioLevelMonitor.shared.resetLive()
            self.attemptDefaultMicFallback(generation: generation, attempt: 1)
        }
        return true
    }

    /// Gives CoreAudio a brief moment to settle the system default input after unplugging,
    /// retrying once more if the default device isn't ready yet (common on USB hubs / Bluetooth).
    private func attemptDefaultMicFallback(generation: Int, attempt: Int) {
        let delay: TimeInterval = (attempt == 1) ? 0.25 : 0.5
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.fallbackGeneration == generation else { return }
            let stillRecording = SCContext.streamType != nil && SCContext.streamQueue.sync { !SCContext.isStopping }
            guard stillRecording else { return }
            do {
                try SCContext.startMicTap()
                Analytics.micFallback(trigger: "disconnected", result: "ok")
                SCContext.showNotification(
                    title: "Switched to Default Microphone".local,
                    body: "The selected microphone disconnected. Recording continues with the default microphone.".local,
                    id: "quickrecorder.mic.fallback"
                )
            } catch {
                if attempt < 2 {
                    self.attemptDefaultMicFallback(generation: generation, attempt: attempt + 1)
                } else {
                    Analytics.micFallback(trigger: "disconnected", result: "failed")
                    SCContext.showNotification(
                        title: "Microphone Unavailable".local,
                        body: "The microphone changed during recording and could not be resumed. The rest of this recording has no microphone audio.".local,
                        id: "quickrecorder.error.\(UUID().uuidString)"
                    )
                }
            }
        }
    }
    
    func start() {
        if let session = captureSession, !session.isRunning {
            session.startRunning()
        }
    }

    private func stopCaptureOnly() {
        if let observer = disconnectObserver {
            NotificationCenter.default.removeObserver(observer)
            disconnectObserver = nil
        }
        audioDataOutput?.setSampleBufferDelegate(nil, queue: nil)
        if let session = captureSession {
            if session.isRunning { session.stopRunning() }
        }
        captureSession = nil
        audioInput = nil
        audioDataOutput = nil
    }
    
    func stop() {
        fallbackGeneration += 1
        stopCaptureOnly()
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        // 回调运行在 SCContext.streamQueue 上
        guard !SCContext.isStopping else { return }
        if SCContext.micTapFormat == nil,
           let desc = CMSampleBufferGetFormatDescription(sampleBuffer),
           var asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc)?.pointee {
            var layoutSize = 0
            if let layoutPtr = CMAudioFormatDescriptionGetChannelLayout(desc, sizeOut: &layoutSize),
               layoutSize >= MemoryLayout<AudioChannelLayout>.size {
                let avLayout = AVAudioChannelLayout(layout: layoutPtr)
                SCContext.micTapFormat = AVAudioFormat(streamDescription: &asbd, channelLayout: avLayout)
            } else {
                SCContext.micTapFormat = AVAudioFormat(streamDescription: &asbd)
            }
        }
        SCContext.appendMicSample(sampleBuffer)
    }
}

// https://developer.apple.com/documentation/screencapturekit/capturing_screen_content_in_macos
// For Sonoma updated to https://developer.apple.com/forums/thread/727709
extension CMSampleBuffer {
    var asPCMBuffer: AVAudioPCMBuffer? {
        try? self.withAudioBufferList { audioBufferList, _ -> AVAudioPCMBuffer? in
            guard var absd = self.formatDescription?.audioStreamBasicDescription,
                  let format = AVAudioFormat(streamDescription: &absd) else { return nil }
            let frameCount = AVAudioFrameCount(CMSampleBufferGetNumSamples(self))
            guard frameCount > 0,
                  let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return nil }
            copy.frameLength = frameCount
            let dstList = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
            guard audioBufferList.count == dstList.count else { return nil }
            for i in 0..<audioBufferList.count {
                guard let srcData = audioBufferList[i].mData, let dstData = dstList[i].mData else { return nil }
                let byteCount = min(Int(audioBufferList[i].mDataByteSize), Int(dstList[i].mDataByteSize))
                memcpy(dstData, srcData, byteCount)
                dstList[i].mDataByteSize = UInt32(byteCount)
            }
            return copy
        }
    }
    
    var nsImage: NSImage? {
        return autoreleasepool {
            guard let pixelBuffer = CMSampleBufferGetImageBuffer(self) else { return nil }
            CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
            let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
            let ciContext = CIContext()
            if let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) {
                return NSImage(cgImage: cgImage, size: .zero)
            }
            return nil
        }
    }
}

// Based on https://gist.github.com/aibo-cora/c57d1a4125e145e586ecb61ebecff47c
extension AVAudioPCMBuffer {
    var asSampleBuffer: CMSampleBuffer? { sampleBuffer(hostTime: nil) }

    /// Wraps the buffer in a CMSampleBuffer stamped with the time its first sample was
    /// captured. `hostTime` is the capture time from the audio engine (AVAudioTime.hostTime);
    /// without it the start is estimated as "now minus the buffer length". Stamping with the
    /// time of the callback instead made the microphone drift against the system audio (#247).
    func sampleBuffer(hostTime: UInt64?) -> CMSampleBuffer? {
        let asbd = self.format.streamDescription
        var sampleBuffer: CMSampleBuffer? = nil
        // AVAudioFormat.formatDescription natively handles variable-length AudioChannelLayouts
        // (including kAudioChannelLayoutTag_UseChannelDescriptions with >= 2 channels).
        let format: CMFormatDescription = self.format.formatDescription

        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: Int32(asbd.pointee.mSampleRate)),
            presentationTimeStamp: {
                if let hostTime = hostTime, hostTime > 0 { return CMClockMakeHostTimeFromSystemUnits(hostTime) }
                let length = CMTime(value: CMTimeValue(self.frameLength), timescale: Int32(asbd.pointee.mSampleRate))
                return CMTimeSubtract(CMClockGetTime(CMClockGetHostTimeClock()), length)
            }(),
            decodeTimeStamp: .invalid
        )

        guard CMSampleBufferCreate(
            allocator: kCFAllocatorDefault,
            dataBuffer: nil,
            dataReady: false,
            makeDataReadyCallback: nil,
            refcon: nil,
            formatDescription: format,
            sampleCount: CMItemCount(self.frameLength),
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleSizeEntryCount: 0,
            sampleSizeArray: nil,
            sampleBufferOut: &sampleBuffer
        ) == noErr else { return nil }

        guard CMSampleBufferSetDataBufferFromAudioBufferList(
            sampleBuffer!,
            blockBufferAllocator: kCFAllocatorDefault,
            blockBufferMemoryAllocator: kCFAllocatorDefault,
            flags: 0,
            bufferList: self.mutableAudioBufferList
        ) == noErr else { return nil }

        return sampleBuffer
    }
}

// MARK: - Microphone & System Audio Waveform Meter, Soft-Clip Gain & Pre-Record Preview

/// 4-bar normalized waveform snapshot (values in 0...1) shared between audio callbacks and UI.
struct WaveformBars: Equatable {
    var b0: Float
    var b1: Float
    var b2: Float
    var b3: Float

    static let zero = WaveformBars(b0: 0, b1: 0, b2: 0, b3: 0)

    var isActive: Bool {
        b0 > 0.03 || b1 > 0.03 || b2 > 0.03 || b3 > 0.03
    }

    var peak: Float {
        max(max(b0, b1), max(b2, b3))
    }

    subscript(index: Int) -> Float {
        switch index {
        case 0: return b0
        case 1: return b1
        case 2: return b2
        default: return b3
        }
    }
}

/// Lock-protected rolling waveform store bridging real-time audio callbacks to low-frequency
/// (16 Hz) SwiftUI meters without touching MainActor or dispatching per audio buffer.
final class AudioLevelMonitor: @unchecked Sendable {
    static let shared = AudioLevelMonitor()

    private struct ChannelState {
        var history: (Float, Float, Float, Float) = (0, 0, 0, 0)
        var pendingPeak: Float = 0
        var lastPushAt: CFTimeInterval = 0
        var lastShiftAt: CFTimeInterval = 0

        mutating func push(_ rawLevel: Float, at now: CFTimeInterval) {
            let clamped = min(max(rawLevel, 0), 1)
            if lastPushAt == 0 || (now - lastPushAt) >= 0.26 {
                history = (0, 0, 0, clamped)
                pendingPeak = 0
                lastShiftAt = now
                lastPushAt = now
                return
            }
            // Advance the 4-bar window every ~50 ms so speech/audio visibly ripples across bars
            // without duplicating boundary spikes into two adjacent bars.
            if (now - lastShiftAt) >= 0.05 {
                let slot = max(pendingPeak, clamped)
                history = (history.1, history.2, history.3, slot)
                pendingPeak = 0
                lastShiftAt = now
            } else if clamped > pendingPeak {
                pendingPeak = clamped
            }
            lastPushAt = now
        }

        func read(at now: CFTimeInterval) -> WaveformBars {
            let age = now - lastPushAt
            guard lastPushAt > 0, age >= 0, age < 0.26 else { return .zero }
            let decay: Float = age > 0.06 ? expf(-Float(age - 0.06) / 0.07) : 1.0
            let latest = max(history.3, pendingPeak)
            // Subtle center-weighted silhouette keeps steady tones expressive while speech ripples naturally.
            return WaveformBars(
                b0: min(1, history.0 * 0.76 * decay),
                b1: min(1, history.1 * 1.00 * decay),
                b2: min(1, history.2 * 0.92 * decay),
                b3: min(1, latest * 0.76 * decay)
            )
        }

        mutating func reset() {
            history = (0, 0, 0, 0)
            pendingPeak = 0
            lastPushAt = 0
            lastShiftAt = 0
        }
    }

    private let lock: os_unfair_lock_t
    private var live = ChannelState()
    private var system = ChannelState()
    private var preview = ChannelState()
    private var _gain: Float = 1.0

    private init() {
        lock = .allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock())
        syncGainFromDefaults()
    }

    deinit {
        lock.deinitialize(count: 1)
        lock.deallocate()
    }

    var currentGain: Float {
        os_unfair_lock_lock(lock)
        let g = _gain
        os_unfair_lock_unlock(lock)
        return g
    }

    func setGain(_ value: Double) {
        let clamped = Float(min(max(value, 1.0), 2.0))
        os_unfair_lock_lock(lock)
        _gain = clamped
        os_unfair_lock_unlock(lock)
    }

    func syncGainFromDefaults() {
        let stored = ud.object(forKey: micGainKey) as? Double ?? 1.0
        setGain(stored)
    }

    func pushLiveLevel(_ level: Float) {
        os_unfair_lock_lock(lock)
        live.push(level, at: CACurrentMediaTime())
        os_unfair_lock_unlock(lock)
    }

    func readLiveBars() -> WaveformBars {
        os_unfair_lock_lock(lock)
        let bars = live.read(at: CACurrentMediaTime())
        os_unfair_lock_unlock(lock)
        return bars
    }

    func resetLive() {
        os_unfair_lock_lock(lock)
        live.reset()
        os_unfair_lock_unlock(lock)
    }

    func pushSystemLevel(_ level: Float) {
        os_unfair_lock_lock(lock)
        system.push(level, at: CACurrentMediaTime())
        os_unfair_lock_unlock(lock)
    }

    func readSystemBars() -> WaveformBars {
        os_unfair_lock_lock(lock)
        let bars = system.read(at: CACurrentMediaTime())
        os_unfair_lock_unlock(lock)
        return bars
    }

    func resetSystem() {
        os_unfair_lock_lock(lock)
        system.reset()
        os_unfair_lock_unlock(lock)
    }

    func pushPreviewLevel(_ level: Float) {
        os_unfair_lock_lock(lock)
        preview.push(level, at: CACurrentMediaTime())
        os_unfair_lock_unlock(lock)
    }

    func readPreviewBars() -> WaveformBars {
        os_unfair_lock_lock(lock)
        let bars = preview.read(at: CACurrentMediaTime())
        os_unfair_lock_unlock(lock)
        return bars
    }

    func resetPreview() {
        os_unfair_lock_lock(lock)
        preview.reset()
        os_unfair_lock_unlock(lock)
    }
}

/// Zero-allocation PCM peak meter supporting 16-bit, 24-bit packed, 32-bit int, and
/// 32/64-bit float buffers (both interleaved and non-interleaved, little or big endian).
enum AudioMeter {
    @inline(__always)
    static func softClip(_ x: Float) -> Float {
        let ax = abs(x)
        let knee: Float = 0.7
        if ax <= knee { return x }
        let ceiling: Float = 1.0 - knee
        let compressed = knee + ceiling * tanhf((ax - knee) / ceiling)
        return x >= 0 ? compressed : -compressed
    }

    static func measureLevel(from sample: CMSampleBuffer, gain: Float = 1.0) -> Float {
        guard let desc = CMSampleBufferGetFormatDescription(sample),
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc)?.pointee,
              asbd.mFormatID == kAudioFormatLinearPCM else { return 0 }
        let flags = asbd.mFormatFlags
        let isFloat = (flags & kAudioFormatFlagIsFloat) != 0
        let isSignedInt = (flags & kAudioFormatFlagIsSignedInteger) != 0
        let isBigEndian = (flags & kAudioFormatFlagIsBigEndian) != 0
        let isPacked = (flags & kAudioFormatFlagIsPacked) != 0
        let isNonInterleaved = (flags & kAudioFormatFlagIsNonInterleaved) != 0
        let bits = Int(asbd.mBitsPerChannel)
        let channelsPerBuf = isNonInterleaved ? 1 : max(1, Int(asbd.mChannelsPerFrame))
        let bytesPerFrame = Int(asbd.mBytesPerFrame)
        let bytesPerChannel = bytesPerFrame / channelsPerBuf
        // Guard against unpacked formats (e.g. 24-in-32 with mBitsPerChannel == 24, bytesPerChannel == 4).
        guard isPacked, bits > 0, bits % 8 == 0, bytesPerChannel == bits / 8,
              bytesPerFrame == bytesPerChannel * channelsPerBuf else { return 0 }
        let applyGain = gain > 1.001

        let peak: Float = (try? sample.withAudioBufferList { audioBufferList, _ -> Float in
            var maxAbs: Float = 0
            for buf in audioBufferList {
                guard let base = buf.mData else { continue }
                let byteSize = Int(buf.mDataByteSize)
                let frameCount = byteSize / bytesPerFrame
                guard frameCount > 0 else { continue }
                let frameStride = max(1, frameCount / 256)
                // Step by frame and inspect every channel at each sampled frame so interleaved
                // stereo Channel 2 (Right / XLR Input 2) is never skipped.
                var frame = 0
                while frame < frameCount {
                    let frameOffset = frame * bytesPerFrame
                    for ch in 0..<channelsPerBuf {
                        let o = frameOffset + ch * bytesPerChannel
                        let f: Float
                        if isFloat && bits == 32 {
                            var raw: UInt32 = 0
                            memcpy(&raw, base.advanced(by: o), 4)
                            f = Float(bitPattern: isBigEndian ? raw.byteSwapped : raw)
                        } else if isFloat && bits == 64 {
                            var raw: UInt64 = 0
                            memcpy(&raw, base.advanced(by: o), 8)
                            f = Float(Double(bitPattern: isBigEndian ? raw.byteSwapped : raw))
                        } else if isSignedInt && bits == 16 {
                            var raw: Int16 = 0
                            memcpy(&raw, base.advanced(by: o), 2)
                            f = Float(isBigEndian ? raw.byteSwapped : raw) / 32768.0
                        } else if isSignedInt && bits == 24 {
                            let bytes = base.assumingMemoryBound(to: UInt8.self)
                            let b0 = Int32(bytes[o])
                            let b1 = Int32(bytes[o + 1])
                            let b2 = Int32(bytes[o + 2])
                            let combined = isBigEndian ? ((b0 << 16) | (b1 << 8) | b2) : ((b2 << 16) | (b1 << 8) | b0)
                            f = Float((combined << 8) >> 8) / 8388608.0
                        } else if isSignedInt && bits == 32 {
                            var raw: Int32 = 0
                            memcpy(&raw, base.advanced(by: o), 4)
                            f = Float(isBigEndian ? raw.byteSwapped : raw) / 2147483648.0
                        } else {
                            return 0
                        }
                        if f.isFinite {
                            let v = applyGain ? softClip(f * gain) : f
                            let a = abs(v)
                            if a > maxAbs { maxAbs = a }
                        }
                    }
                    frame += frameStride
                }
            }
            return maxAbs
        }) ?? 0

        guard peak >= 1e-4 else { return 0 }
        let db = 20.0 * log10f(min(peak, 1.0))
        return min(1.0, max(0.0, (db + 50.0) / 49.0))
    }
}

/// Applies linear microphone gain with C¹ smooth soft-knee limiting above -3 dB.
/// Zero-cost pass-through when gain <= 1.001 (default 100%).
enum MicGainProcessor {
    static func applyGain(_ gain: Float, to sample: CMSampleBuffer) -> CMSampleBuffer {
        guard gain > 1.001,
              let formatDesc = CMSampleBufferGetFormatDescription(sample),
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(formatDesc)?.pointee,
              asbd.mFormatID == kAudioFormatLinearPCM else { return sample }
        let sampleCount = CMSampleBufferGetNumSamples(sample)
        guard sampleCount > 0 else { return sample }

        let flags = asbd.mFormatFlags
        let isFloat = (flags & kAudioFormatFlagIsFloat) != 0
        let isSignedInt = (flags & kAudioFormatFlagIsSignedInteger) != 0
        let isBigEndian = (flags & kAudioFormatFlagIsBigEndian) != 0
        let isPacked = (flags & kAudioFormatFlagIsPacked) != 0
        let isNonInterleaved = (flags & kAudioFormatFlagIsNonInterleaved) != 0
        let bits = Int(asbd.mBitsPerChannel)
        let channelsPerBuf = isNonInterleaved ? 1 : max(1, Int(asbd.mChannelsPerFrame))
        let bytesPerFrame = Int(asbd.mBytesPerFrame)
        let bytesPerChannel = bytesPerFrame / channelsPerBuf
        // Pass through untouched for unpacked formats (e.g. 24-in-32) rather than mis-striding.
        guard isPacked, bits > 0, bits % 8 == 0, bytesPerChannel == bits / 8,
              bytesPerFrame == bytesPerChannel * channelsPerBuf else { return sample }

        var timingCount: CMItemCount = 0
        guard CMSampleBufferGetSampleTimingInfoArray(sample, entryCount: 0, arrayToFill: nil, entriesNeededOut: &timingCount) == noErr,
              timingCount > 0 else { return sample }
        var timingInfo = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: timingCount)
        guard CMSampleBufferGetSampleTimingInfoArray(sample, entryCount: timingCount, arrayToFill: &timingInfo, entriesNeededOut: &timingCount) == noErr else {
            return sample
        }

        let processed: CMSampleBuffer? = try? sample.withAudioBufferList { srcList, _ -> CMSampleBuffer? in
            let totalBytes = srcList.reduce(0) { $0 + Int($1.mDataByteSize) }
            guard totalBytes > 0 else { return nil }

            let dstABL = AudioBufferList.allocate(maximumBuffers: srcList.count)
            defer { free(dstABL.unsafeMutablePointer) }
            let rawMem = UnsafeMutableRawPointer.allocate(byteCount: totalBytes, alignment: 16)
            defer { rawMem.deallocate() }

            var cursor = 0
            for idx in 0..<srcList.count {
                let srcBuf = srcList[idx]
                let byteSize = Int(srcBuf.mDataByteSize)
                guard let srcPtr = srcBuf.mData, byteSize > 0, byteSize % bytesPerChannel == 0 else { return nil }
                let dstPtr = rawMem.advanced(by: cursor)
                cursor += byteSize
                dstABL[idx] = AudioBuffer(
                    mNumberChannels: srcBuf.mNumberChannels,
                    mDataByteSize: srcBuf.mDataByteSize,
                    mData: dstPtr
                )

                if isFloat && bits == 32 {
                    let count = byteSize / 4
                    for i in 0..<count {
                        var raw: UInt32 = 0
                        memcpy(&raw, srcPtr.advanced(by: i * 4), 4)
                        let f = Float(bitPattern: isBigEndian ? raw.byteSwapped : raw)
                        let y = f.isFinite ? AudioMeter.softClip(f * gain) : 0
                        var outBits = isBigEndian ? y.bitPattern.byteSwapped : y.bitPattern
                        memcpy(dstPtr.advanced(by: i * 4), &outBits, 4)
                    }
                } else if isFloat && bits == 64 {
                    let count = byteSize / 8
                    for i in 0..<count {
                        var raw: UInt64 = 0
                        memcpy(&raw, srcPtr.advanced(by: i * 8), 8)
                        let d = Double(bitPattern: isBigEndian ? raw.byteSwapped : raw)
                        let y = d.isFinite ? Double(AudioMeter.softClip(Float(d) * gain)) : 0
                        var outBits = isBigEndian ? y.bitPattern.byteSwapped : y.bitPattern
                        memcpy(dstPtr.advanced(by: i * 8), &outBits, 8)
                    }
                } else if isSignedInt && bits == 16 {
                    let count = byteSize / 2
                    for i in 0..<count {
                        var raw: Int16 = 0
                        memcpy(&raw, srcPtr.advanced(by: i * 2), 2)
                        let s = isBigEndian ? raw.byteSwapped : raw
                        let y = AudioMeter.softClip((Float(s) / 32768.0) * gain)
                        let scaled = Int16(min(32767.0, max(-32768.0, (y * 32767.0).rounded())))
                        var out = isBigEndian ? scaled.byteSwapped : scaled
                        memcpy(dstPtr.advanced(by: i * 2), &out, 2)
                    }
                } else if isSignedInt && bits == 24 {
                    let count = byteSize / 3
                    let srcBytes = srcPtr.assumingMemoryBound(to: UInt8.self)
                    let dstBytes = dstPtr.assumingMemoryBound(to: UInt8.self)
                    for i in 0..<count {
                        let o = i * 3
                        let b0 = Int32(srcBytes[o])
                        let b1 = Int32(srcBytes[o + 1])
                        let b2 = Int32(srcBytes[o + 2])
                        let combined = isBigEndian ? ((b0 << 16) | (b1 << 8) | b2) : ((b2 << 16) | (b1 << 8) | b0)
                        let signed24 = (combined << 8) >> 8
                        let y = AudioMeter.softClip((Float(signed24) / 8388608.0) * gain)
                        let scaled = Int32(min(8388607.0, max(-8388608.0, (y * 8388607.0).rounded())))
                        if isBigEndian {
                            dstBytes[o] = UInt8(truncatingIfNeeded: scaled >> 16)
                            dstBytes[o + 1] = UInt8(truncatingIfNeeded: scaled >> 8)
                            dstBytes[o + 2] = UInt8(truncatingIfNeeded: scaled)
                        } else {
                            dstBytes[o] = UInt8(truncatingIfNeeded: scaled)
                            dstBytes[o + 1] = UInt8(truncatingIfNeeded: scaled >> 8)
                            dstBytes[o + 2] = UInt8(truncatingIfNeeded: scaled >> 16)
                        }
                    }
                } else if isSignedInt && bits == 32 {
                    let count = byteSize / 4
                    for i in 0..<count {
                        var raw: Int32 = 0
                        memcpy(&raw, srcPtr.advanced(by: i * 4), 4)
                        let s = isBigEndian ? raw.byteSwapped : raw
                        let y = AudioMeter.softClip((Float(s) / 2147483648.0) * gain)
                        let scaled = Int32(min(2147483647.0, max(-2147483648.0, (Double(y) * 2147483647.0).rounded())))
                        var out = isBigEndian ? scaled.byteSwapped : scaled
                        memcpy(dstPtr.advanced(by: i * 4), &out, 4)
                    }
                } else {
                    return nil
                }
            }

            var outBuffer: CMSampleBuffer?
            guard CMSampleBufferCreate(
                allocator: kCFAllocatorDefault,
                dataBuffer: nil,
                dataReady: false,
                makeDataReadyCallback: nil,
                refcon: nil,
                formatDescription: formatDesc,
                sampleCount: sampleCount,
                sampleTimingEntryCount: timingInfo.count,
                sampleTimingArray: &timingInfo,
                sampleSizeEntryCount: 0,
                sampleSizeArray: nil,
                sampleBufferOut: &outBuffer
            ) == noErr, let created = outBuffer else { return nil }

            guard CMSampleBufferSetDataBufferFromAudioBufferList(
                created,
                blockBufferAllocator: kCFAllocatorDefault,
                blockBufferMemoryAllocator: kCFAllocatorDefault,
                flags: kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment,
                bufferList: dstABL.unsafePointer
            ) == noErr else { return nil }
            return created
        }

        return processed ?? sample
    }
}

/// Lightweight pre-record microphone monitor active ONLY while a picker with microphone
/// enabled is open AND microphone permission is already granted. Automatically skips
/// Bluetooth headsets (avoiding HFP/SCO telephony mode switches during passive preview)
/// and tears down synchronously before recording starts.
final class MicPreviewMonitor: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    static let shared = MicPreviewMonitor()

    private let queue = DispatchQueue(label: "com.33to9.TinyRecorder.micPreview", qos: .utility)
    private let stateLock: os_unfair_lock_t
    private var _recordingSuspended = false
    private var activeClients = Set<UUID>()
    private var session: AVCaptureSession?
    private var audioOutput: AVCaptureAudioDataOutput?
    private var activeDeviceID: String?
    private var pendingReconcile: DispatchWorkItem?
    private var pendingForceRestart = false

    override private init() {
        stateLock = .allocate(capacity: 1)
        stateLock.initialize(to: os_unfair_lock())
        super.init()
    }

    deinit {
        stateLock.deinitialize(count: 1)
        stateLock.deallocate()
    }

    private var isRecordingSuspended: Bool {
        os_unfair_lock_lock(stateLock)
        let s = _recordingSuspended
        os_unfair_lock_unlock(stateLock)
        return s
    }

    func setRecordingSuspended(_ suspended: Bool) {
        os_unfair_lock_lock(stateLock)
        _recordingSuspended = suspended
        os_unfair_lock_unlock(stateLock)
        if suspended {
            stopAll()
        }
    }

    func setClient(_ id: UUID, active: Bool) {
        queue.async { [weak self] in
            guard let self else { return }
            if active {
                self.activeClients.insert(id)
                self.scheduleReconcileOnQueue(forceRestart: false)
            } else {
                self.activeClients.remove(id)
                if self.activeClients.isEmpty {
                    // Wait briefly across AreaSelector display switches before tearing down.
                    self.scheduleReconcileOnQueue(forceRestart: false)
                }
            }
        }
    }

    func refreshDevice() {
        queue.async { [weak self] in
            self?.scheduleReconcileOnQueue(forceRestart: true)
        }
    }

    func stopAll() {
        queue.async { [weak self] in
            guard let self else { return }
            self.pendingReconcile?.cancel()
            self.pendingReconcile = nil
            self.pendingForceRestart = false
            self.activeClients.removeAll()
            self.tearDownOnQueue()
        }
    }

    func stopAllAndWait() async {
        setRecordingSuspended(true)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async { [weak self] in
                if let self {
                    self.pendingReconcile?.cancel()
                    self.pendingReconcile = nil
                    self.pendingForceRestart = false
                    self.activeClients.removeAll()
                    self.tearDownOnQueue()
                }
                continuation.resume()
            }
        }
    }

    private func scheduleReconcileOnQueue(forceRestart: Bool) {
        if forceRestart { pendingForceRestart = true }
        pendingReconcile?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let force = self.pendingForceRestart
            self.pendingForceRestart = false
            self.pendingReconcile = nil
            self.reconcileOnQueue(forceRestart: force)
        }
        pendingReconcile = work
        queue.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    private func tearDownOnQueue() {
        audioOutput?.setSampleBufferDelegate(nil, queue: nil)
        audioOutput = nil
        if let s = session {
            if s.isRunning { s.stopRunning() }
        }
        session = nil
        activeDeviceID = nil
        AudioLevelMonitor.shared.resetPreview()
    }

    private func reconcileOnQueue(forceRestart: Bool = false) {
        let shouldRun = !activeClients.isEmpty
            && !isRecordingSuspended
            && ud.bool(forKey: "recordMic")
            && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        guard shouldRun else {
            tearDownOnQueue()
            return
        }
        let chosenName = ud.string(forKey: "micDevice") ?? "default"
        let device: AVCaptureDevice?
        if chosenName == "default" {
            device = AVCaptureDevice.default(for: .audio)
        } else {
            device = SCContext.getCurrentMic() ?? AVCaptureDevice.default(for: .audio)
        }
        guard let device else {
            tearDownOnQueue()
            return
        }
        // Skip passive preview on Bluetooth headsets (e.g. AirPods) so opening a picker never
        // switches system playback from A2DP stereo into HFP/SCO telephony mode.
        if Self.isBluetoothAudioDevice(uniqueID: device.uniqueID) {
            tearDownOnQueue()
            return
        }
        if !forceRestart, session != nil, activeDeviceID == device.uniqueID, session?.isRunning == true {
            return
        }
        tearDownOnQueue()
        let newSession = AVCaptureSession()
        guard let input = try? AVCaptureDeviceInput(device: device),
              newSession.canAddInput(input) else { return }
        newSession.addInput(input)
        let output = AVCaptureAudioDataOutput()
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMBitDepthKey: 32,
        ]
        output.setSampleBufferDelegate(self, queue: queue)
        guard newSession.canAddOutput(output) else { return }
        newSession.addOutput(output)
        session = newSession
        audioOutput = output
        activeDeviceID = device.uniqueID
        newSession.startRunning()
        if isRecordingSuspended || activeClients.isEmpty {
            tearDownOnQueue()
        }
    }

    private static func isBluetoothAudioDevice(uniqueID: String) -> Bool {
        var prop = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &prop, 0, nil, &size) == noErr,
              size > 0 else { return false }
        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var devices = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &prop, 0, nil, &size, &devices) == noErr else {
            return false
        }
        for devID in devices {
            var uidProp = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceUID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var uidRef: Unmanaged<CFString>?
            var uidSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(devID, &uidProp, 0, nil, &uidSize, &uidRef) == noErr,
                  let uid = uidRef?.takeRetainedValue() as String?,
                  uid == uniqueID else { continue }
            var transport: UInt32 = 0
            var transportSize = UInt32(MemoryLayout<UInt32>.size)
            var transportProp = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyTransportType,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            guard AudioObjectGetPropertyData(devID, &transportProp, 0, nil, &transportSize, &transport) == noErr else {
                return false
            }
            return transport == kAudioDeviceTransportTypeBluetooth
                || transport == kAudioDeviceTransportTypeBluetoothLE
        }
        return false
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard session != nil, !isRecordingSuspended else {
            tearDownOnQueue()
            return
        }
        let level = AudioMeter.measureLevel(from: sampleBuffer, gain: AudioLevelMonitor.shared.currentGain)
        AudioLevelMonitor.shared.pushPreviewLevel(level)
    }
}
