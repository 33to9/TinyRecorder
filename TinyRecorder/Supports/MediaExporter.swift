//
//  MediaExporter.swift
//  TinyRecorder
//
//  Built-in, zero-dependency exporters for quick sharing right after recording:
//  - Animated GIF (AVAssetReader + CoreImage + ImageIO, adaptive static-frame delay)
//  - Compact MP4 (NV12 GPU CoreImage + VideoToolbox H.264, sized for GitHub/Discord/Slack)
//

import AppKit
import AVFoundation
import CoreImage
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers

final class ExportCancellation {
    private let lock = NSLock()
    private var cancelled = false
    private var handlers: [() -> Void] = []

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func onCancel(_ handler: @escaping () -> Void) {
        lock.lock()
        let alreadyCancelled = cancelled
        if !alreadyCancelled {
            handlers.append(handler)
        }
        lock.unlock()
        if alreadyCancelled {
            handler()
        }
    }

    func cancel() {
        lock.lock()
        let wasCancelled = cancelled
        cancelled = true
        let pending = handlers
        handlers.removeAll()
        lock.unlock()
        if !wasCancelled {
            for handler in pending {
                handler()
            }
        }
    }
}

enum MediaExportError: LocalizedError {
    case cancelled
    case lowDiskSpace
    case noVideoTrack
    case alreadyCompact
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Export was cancelled.".local
        case .lowDiskSpace:
            return "Not enough free disk space to export this file.".local
        case .noVideoTrack:
            return "The selected file contains no video track.".local
        case .alreadyCompact:
            return "This recording is already compact enough for sharing.".local
        case .failed(let message):
            return message
        }
    }
}

enum MediaExporter {
    private static let gifQueue = DispatchQueue(label: "com.33to9.TinyRecorder.gifExport", qos: .userInitiated)
    private static let compactQueue = DispatchQueue(label: "com.33to9.TinyRecorder.compactExport", qos: .userInitiated)
    private static let thumbQueue = DispatchQueue(label: "com.33to9.TinyRecorder.thumbnail", qos: .userInitiated)

    /// Returns a unique output URL in the same folder as `sourceURL`, never overwriting an existing file.
    static func uniqueOutputURL(near sourceURL: URL, suffix: String, extension ext: String) -> URL {
        let dir = sourceURL.deletingLastPathComponent()
        let stem = sourceURL.deletingPathExtension().lastPathComponent
        var candidate = dir.appendingPathComponent("\(stem)\(suffix).\(ext)")
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            if suffix.hasSuffix(")") {
                let trimmed = String(suffix.dropLast())
                candidate = dir.appendingPathComponent("\(stem)\(trimmed) \(index)).\(ext)")
            } else {
                candidate = dir.appendingPathComponent("\(stem)\(suffix) \(index).\(ext)")
            }
            index += 1
        }
        return candidate
    }

    /// Returns a human-readable file size string (e.g. "4.2 MB") for a file or package (.qma) on disk.
    static func formattedFileSize(atPath path: String) -> String? {
        let resolvedURL = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: resolvedURL.path) else { return nil }
        let bytes: Int64
        if (attrs[.type] as? FileAttributeType) == .typeDirectory {
            guard let enumerator = FileManager.default.enumerator(
                at: resolvedURL,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            ) else { return nil }
            var total: Int64 = 0
            for case let fileURL as URL in enumerator {
                if let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                   vals.isRegularFile == true,
                   let size = vals.fileSize {
                    total += Int64(size)
                }
            }
            bytes = total
        } else {
            bytes = (attrs[.size] as? Int64) ?? 0
        }
        guard bytes > 0 else { return nil }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    /// Returns video duration in seconds (0 if unreadable).
    static func videoDuration(at url: URL) -> Double {
        let asset = AVURLAsset(url: url)
        let d = CMTimeGetSeconds(asset.duration)
        if d.isFinite && d > 0 { return d }
        if let track = asset.tracks(withMediaType: .video).first {
            let td = CMTimeGetSeconds(track.timeRange.duration)
            if td.isFinite && td > 0 { return td }
        }
        return 0
    }

    /// Asynchronously reads video duration on a background queue so UI never stalls.
    static func loadVideoDuration(at url: URL, completion: @escaping (Double) -> Void) {
        thumbQueue.async {
            let duration = videoDuration(at: url)
            DispatchQueue.main.async { completion(duration) }
        }
    }

    /// Asynchronously loads a preview thumbnail for any video or image file.
    static func loadThumbnail(for url: URL, completion: @escaping (NSImage?) -> Void) {
        thumbQueue.async {
            let ext = url.pathExtension.lowercased()
            if ext == "gif" || ext == "png" || ext == "jpg" || ext == "jpeg" {
                let img = NSImage(contentsOf: url)
                DispatchQueue.main.async { completion(img) }
                return
            }
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 640, height: 420)
            let cgImage = try? generator.copyCGImage(at: .zero, actualTime: nil)
            let image = cgImage.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
            DispatchQueue.main.async { completion(image) }
        }
    }

    // MARK: - Orientation Helpers

    private static func exifOrientation(for transform: CGAffineTransform) -> CGImagePropertyOrientation {
        let a = Int(transform.a.rounded())
        let b = Int(transform.b.rounded())
        let c = Int(transform.c.rounded())
        let d = Int(transform.d.rounded())
        if a == 0 && b == 1 && c == -1 && d == 0 { return .right }
        if a == 0 && b == -1 && c == 1 && d == 0 { return .left }
        if a == -1 && b == 0 && c == 0 && d == -1 { return .down }
        return .up
    }

    private static func displayedSize(for track: AVAssetTrack) -> (width: CGFloat, height: CGFloat, orientation: CGImagePropertyOrientation) {
        let orientation = exifOrientation(for: track.preferredTransform)
        let natural = track.naturalSize
        if orientation == .left || orientation == .right {
            return (abs(natural.height), abs(natural.width), orientation)
        }
        return (abs(natural.width), abs(natural.height), orientation)
    }

    private static func makeCIContext(colorSpace: CGColorSpace) -> CIContext {
        let options: [CIContextOption: Any] = [
            .workingColorSpace: colorSpace,
            .outputColorSpace: colorSpace,
            .useSoftwareRenderer: false
        ]
        if let device = MTLCreateSystemDefaultDevice() {
            return CIContext(mtlDevice: device, options: options)
        }
        return CIContext(options: options)
    }

    // MARK: - Native Built-in GIF Export

    /// Exports a video file to an animated GIF using Apple native frameworks.
    /// Merges unchanged VFR screen frames into longer frame delays to cut file size and speed up export.
    static func exportGIF(
        from sourceURL: URL,
        maxWidth: CGFloat = 960,
        cancellation: ExportCancellation,
        progress: @escaping (Double) -> Void,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        SCContext.beginFinalization()
        gifQueue.async {
            let finish: (Result<URL, Error>) -> Void = { result in
                DispatchQueue.main.async {
                    completion(result)
                    SCContext.endFinalization()
                }
            }

            let outDir = sourceURL.deletingLastPathComponent().path
            if let free = DiskSpace.availableBytes(at: outDir), free < 50 * 1024 * 1024 {
                finish(.failure(MediaExportError.lowDiskSpace))
                return
            }

            let asset = AVURLAsset(url: sourceURL)
            guard let videoTrack = asset.tracks(withMediaType: .video).first else {
                finish(.failure(MediaExportError.noVideoTrack))
                return
            }

            let rawDuration = CMTimeGetSeconds(asset.duration)
            let trackDuration = CMTimeGetSeconds(videoTrack.timeRange.duration)
            let duration = (rawDuration.isFinite && rawDuration > 0) ? rawDuration : (trackDuration.isFinite && trackDuration > 0 ? trackDuration : 0)
            guard duration > 0 else {
                finish(.failure(MediaExportError.noVideoTrack))
                return
            }

            let (srcW, srcH, orientation) = displayedSize(for: videoTrack)
            guard srcW >= 2, srcH >= 2 else {
                finish(.failure(MediaExportError.noVideoTrack))
                return
            }

            let scale = srcW > maxWidth ? (maxWidth / srcW) : 1.0
            let outW = max(2, Int((srcW * scale).rounded()) & ~1)
            let outH = max(2, Int((srcH * scale).rounded()) & ~1)

            // Exact centisecond steps (GIF stores frame delays in 1/100 s) so playback speed never drifts.
            let step: Double
            if duration <= 15 {
                step = 0.08 // 12.5 fps
            } else if duration <= 45 {
                step = 0.10 // 10.0 fps
            } else {
                step = 0.12 // 8.33 fps
            }
            let maxMergedDelay = 1.50

            let outputURL = uniqueOutputURL(near: sourceURL, suffix: "", extension: "gif")
            guard let destination = CGImageDestinationCreateWithURL(
                outputURL as CFURL,
                UTType.gif.identifier as CFString,
                0,
                nil
            ) else {
                finish(.failure(MediaExportError.failed("Unable to create GIF file.".local)))
                return
            }

            let fileProps: [String: Any] = [
                kCGImagePropertyGIFDictionary as String: [
                    kCGImagePropertyGIFLoopCount as String: 0
                ]
            ]
            CGImageDestinationSetProperties(destination, fileProps as CFDictionary)

            let reader: AVAssetReader
            do {
                reader = try AVAssetReader(asset: asset)
            } catch {
                try? FileManager.default.removeItem(at: outputURL)
                finish(.failure(error))
                return
            }

            let outputSettings: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferMetalCompatibilityKey as String: true
            ]
            let readerOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: outputSettings)
            readerOutput.alwaysCopiesSampleData = false
            guard reader.canAdd(readerOutput) else {
                try? FileManager.default.removeItem(at: outputURL)
                finish(.failure(MediaExportError.failed("Unable to read video frames.".local)))
                return
            }
            reader.add(readerOutput)

            guard reader.startReading() else {
                try? FileManager.default.removeItem(at: outputURL)
                finish(.failure(reader.error ?? MediaExportError.failed("Unable to read video frames.".local)))
                return
            }

            let sRGB = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            let ciContext = makeCIContext(colorSpace: sRGB)
            let outRect = CGRect(x: 0, y: 0, width: outW, height: outH)

            func readNextFrame() -> (CVPixelBuffer, Double)? {
                while let sample = readerOutput.copyNextSampleBuffer() {
                    if let pb = CMSampleBufferGetImageBuffer(sample) {
                        let pts = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample))
                        return (pb, pts.isFinite ? pts : 0)
                    }
                }
                return nil
            }

            guard var current = readNextFrame() else {
                reader.cancelReading()
                try? FileManager.default.removeItem(at: outputURL)
                finish(.failure(MediaExportError.noVideoTrack))
                return
            }
            var next = readNextFrame()
            let basePTS = current.1

            func renderCGImage(from pb: CVPixelBuffer) -> CGImage? {
                autoreleasepool {
                    var ci = CIImage(cvPixelBuffer: pb)
                    if orientation != .up {
                        ci = ci.oriented(orientation)
                    }
                    if ci.extent.origin != .zero {
                        ci = ci.transformed(by: CGAffineTransform(translationX: -ci.extent.origin.x, y: -ci.extent.origin.y))
                    }
                    if scale < 0.999 {
                        // Single constant scale factor for the whole GIF: sharp text and zero cache bloat.
                        if let lanczos = CIFilter(name: "CILanczosScaleTransform") {
                            lanczos.setValue(ci.clampedToExtent(), forKey: kCIInputImageKey)
                            lanczos.setValue(scale, forKey: kCIInputScaleKey)
                            lanczos.setValue(1.0, forKey: kCIInputAspectRatioKey)
                            if let scaled = lanczos.outputImage { ci = scaled }
                        } else {
                            ci = ci.clampedToExtent().transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                        }
                    } else {
                        ci = ci.clampedToExtent()
                    }
                    return ciContext.createCGImage(ci.cropped(to: outRect), from: outRect, format: .RGBA8, colorSpace: sRGB)
                }
            }

            func writeGIFFrame(_ image: CGImage, delay: Double) {
                let clampedDelay = (max(0.02, delay) * 100.0).rounded() / 100.0
                let frameProps: [String: Any] = [
                    kCGImagePropertyGIFDictionary as String: [
                        kCGImagePropertyGIFDelayTime as String: clampedDelay,
                        kCGImagePropertyGIFUnclampedDelayTime as String: clampedDelay
                    ],
                    kCGImageDestinationOptimizeColorForSharing as String: true
                ]
                CGImageDestinationAddImage(destination, image, frameProps as CFDictionary)
            }

            var pendingImage: CGImage?
            var pendingDelay: Double = 0
            var lastRenderedPTS: Double = -.infinity
            var framesWritten = 0
            var lastReportedProgress: Double = -1

            let totalSteps = max(1, Int((duration / step).rounded(.up)))
            for idx in 0..<totalSteps {
                if cancellation.isCancelled {
                    reader.cancelReading()
                    try? FileManager.default.removeItem(at: outputURL)
                    finish(.failure(MediaExportError.cancelled))
                    return
                }

                let t = Double(idx) * step
                while let upcoming = next, (upcoming.1 - basePTS) <= t + 0.0005 {
                    current = upcoming
                    next = readNextFrame()
                }

                if current.1 == lastRenderedPTS, pendingImage != nil, pendingDelay + step <= maxMergedDelay {
                    pendingDelay += step
                } else {
                    if let prev = pendingImage {
                        writeGIFFrame(prev, delay: pendingDelay)
                        framesWritten += 1
                        pendingImage = nil
                        pendingDelay = 0
                    }
                    if let rendered = renderCGImage(from: current.0) {
                        pendingImage = rendered
                        pendingDelay = step
                        lastRenderedPTS = current.1
                    }
                }

                let p = min(0.95, Double(idx + 1) / Double(totalSteps) * 0.95)
                if p - lastReportedProgress >= 0.02 {
                    lastReportedProgress = p
                    DispatchQueue.main.async { progress(p) }
                }
            }

            if let prev = pendingImage {
                writeGIFFrame(prev, delay: pendingDelay)
                framesWritten += 1
            }

            if cancellation.isCancelled {
                reader.cancelReading()
                try? FileManager.default.removeItem(at: outputURL)
                finish(.failure(MediaExportError.cancelled))
                return
            }

            if reader.status == .failed {
                let readerErr = reader.error ?? MediaExportError.failed("Unable to read video frames.".local)
                reader.cancelReading()
                try? FileManager.default.removeItem(at: outputURL)
                finish(.failure(readerErr))
                return
            }

            reader.cancelReading()
            guard framesWritten > 0, CGImageDestinationFinalize(destination) else {
                try? FileManager.default.removeItem(at: outputURL)
                finish(.failure(MediaExportError.failed("Failed to finalize GIF file.".local)))
                return
            }

            if cancellation.isCancelled {
                try? FileManager.default.removeItem(at: outputURL)
                finish(.failure(MediaExportError.cancelled))
                return
            }

            DispatchQueue.main.async { progress(1.0) }
            finish(.success(outputURL))
        }
    }

    // MARK: - Built-in Compact MP4 Export (<10 MB Sharing Preset)

    /// Re-encodes a recording into a compact, web-compatible H.264 MP4 aimed at staying under
    /// typical chat / issue-tracker upload limits (target ~8.5 MB), while leaving the original untouched.
    static func exportCompactMP4(
        from sourceURL: URL,
        targetMaxBytes: Int64 = 8_500_000,
        cancellation: ExportCancellation,
        progress: @escaping (Double) -> Void,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        SCContext.beginFinalization()
        compactQueue.async {
            let finish: (Result<URL, Error>) -> Void = { result in
                DispatchQueue.main.async {
                    completion(result)
                    SCContext.endFinalization()
                }
            }

            let outDir = sourceURL.deletingLastPathComponent().path
            let minFree = max(50 * 1024 * 1024, targetMaxBytes * 3)
            if let free = DiskSpace.availableBytes(at: outDir), free < minFree {
                finish(.failure(MediaExportError.lowDiskSpace))
                return
            }

            let asset = AVURLAsset(url: sourceURL)
            guard let videoTrack = asset.tracks(withMediaType: .video).first else {
                finish(.failure(MediaExportError.noVideoTrack))
                return
            }

            let rawDuration = CMTimeGetSeconds(asset.duration)
            let trackDuration = CMTimeGetSeconds(videoTrack.timeRange.duration)
            let duration = (rawDuration.isFinite && rawDuration > 0) ? rawDuration : (trackDuration.isFinite && trackDuration > 0 ? trackDuration : 0)
            guard duration > 0 else {
                finish(.failure(MediaExportError.noVideoTrack))
                return
            }

            let (srcW, srcH, orientation) = displayedSize(for: videoTrack)
            guard srcW >= 2, srcH >= 2 else {
                finish(.failure(MediaExportError.noVideoTrack))
                return
            }

            let maxWidth: CGFloat = duration <= 60 ? 1280 : 960
            let scale = srcW > maxWidth ? (maxWidth / srcW) : 1.0
            let outW = max(2, Int((srcW * scale).rounded()) & ~1)
            let outH = max(2, Int((srcH * scale).rounded()) & ~1)

            // Ignore empty/zero-duration audio tracks so AVAssetReaderAudioMixOutput never fails.
            let audioTracks = asset.tracks(withMediaType: .audio).filter {
                let d = $0.timeRange.duration
                return d.isNumeric && CMTimeCompare(d, .zero) > 0
            }
            let hasAudio = !audioTracks.isEmpty
            let audioBitrate = duration > 120 ? 64_000 : 96_000
            let audioBytes = hasAudio ? (Double(audioBitrate) / 8.0) * duration : 0
            let availableVideoBytes = max(Double(targetMaxBytes) * 0.90 - audioBytes, 0)
            let budgetVideoBitrate = Int((availableVideoBytes * 8.0) / max(1.0, duration))

            // Cap bitrate by output pixel area AND by the source's own data rate so short/small
            // recordings are never inflated into larger files.
            let areaFactor = min(1.3, max(0.25, Double(outW * outH) / Double(1280 * 720)))
            let areaCapBitrate = Int(2_200_000.0 * areaFactor)
            let sourceFileSize = DiskSpace.fileSize(at: sourceURL.path) ?? 0
            let estimatedSourceVideoRate: Double = {
                let trackRate = Double(videoTrack.estimatedDataRate)
                if trackRate > 0 { return trackRate }
                if sourceFileSize > 0 {
                    return max(0, (Double(sourceFileSize) * 8.0 / max(1.0, duration)) - (hasAudio ? 128_000.0 : 0))
                }
                return 0
            }()
            var effectiveCap = min(areaCapBitrate, budgetVideoBitrate)
            if estimatedSourceVideoRate > 0 {
                effectiveCap = min(effectiveCap, Int(estimatedSourceVideoRate * 0.72))
            }
            let minReadableBitrate = estimatedSourceVideoRate > 0
                ? min(350_000, max(180_000, Int(estimatedSourceVideoRate * 0.72)))
                : 350_000
            let videoBitrate = max(minReadableBitrate, effectiveCap)

            let outputURL = uniqueOutputURL(near: sourceURL, suffix: " (Compact)".local, extension: "mp4")
            let sourceCodecIsH264: Bool = {
                guard let first = videoTrack.formatDescriptions.first else { return false }
                let desc = first as! CMFormatDescription
                return CMFormatDescriptionGetMediaSubType(desc) == kCMVideoCodecType_H264
            }()
            let sourceAlreadyUniversalMP4 = sourceURL.pathExtension.lowercased() == "mp4"
                && sourceCodecIsH264
                && audioTracks.count <= 1
                && outW == max(2, Int(srcW.rounded()) & ~1)
                && outH == max(2, Int(srcH.rounded()) & ~1)

            let reader: AVAssetReader
            let writer: AVAssetWriter
            do {
                reader = try AVAssetReader(asset: asset)
                writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
            } catch {
                try? FileManager.default.removeItem(at: outputURL)
                finish(.failure(error))
                return
            }
            writer.shouldOptimizeForNetworkUse = true
            writer.metadata = SCContext.recordingMetadata()

            // Video reader (NV12 zero-copy GPU path).
            let videoReadSettings: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                kCVPixelBufferMetalCompatibilityKey as String: true
            ]
            let videoOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: videoReadSettings)
            videoOutput.alwaysCopiesSampleData = false
            guard reader.canAdd(videoOutput) else {
                try? FileManager.default.removeItem(at: outputURL)
                finish(.failure(MediaExportError.failed("Unable to read video frames.".local)))
                return
            }
            reader.add(videoOutput)

            // Video writer (universal H.264 High, Rec.709, no B-frames, 2s max GOP).
            let videoWriteSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: outW,
                AVVideoHeightKey: outH,
                AVVideoColorPropertiesKey: [
                    AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                    AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                    AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
                ] as [String: Any],
                AVVideoCompressionPropertiesKey: [
                    AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                    AVVideoAverageBitRateKey: videoBitrate,
                    AVVideoExpectedSourceFrameRateKey: 30,
                    AVVideoMaxKeyFrameIntervalDurationKey: 2.0,
                    AVVideoAllowFrameReorderingKey: false
                ] as [String: Any]
            ]
            let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoWriteSettings)
            videoInput.expectsMediaDataInRealTime = false
            let adaptorAttrs: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                kCVPixelBufferWidthKey as String: outW,
                kCVPixelBufferHeightKey as String: outH,
                kCVPixelBufferMetalCompatibilityKey as String: true
            ]
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoInput, sourcePixelBufferAttributes: adaptorAttrs)
            guard writer.canAdd(videoInput) else {
                try? FileManager.default.removeItem(at: outputURL)
                finish(.failure(MediaExportError.failed("Unable to configure video encoder.".local)))
                return
            }
            writer.add(videoInput)

            // Audio reader & writer (mixes 1 or 2+ tracks into one universal AAC track).
            var audioOutput: AVAssetReaderAudioMixOutput?
            var audioInput: AVAssetWriterInput?
            if hasAudio {
                let pcmSettings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatLinearPCM,
                    AVSampleRateKey: 48000,
                    AVNumberOfChannelsKey: 2,
                    AVLinearPCMBitDepthKey: 16,
                    AVLinearPCMIsFloatKey: false,
                    AVLinearPCMIsBigEndianKey: false,
                    AVLinearPCMIsNonInterleaved: false
                ]
                let aOut = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: pcmSettings)
                aOut.alwaysCopiesSampleData = false
                let aacSettings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 48000,
                    AVNumberOfChannelsKey: 2,
                    AVEncoderBitRateKey: audioBitrate
                ]
                let aIn = AVAssetWriterInput(mediaType: .audio, outputSettings: aacSettings)
                aIn.expectsMediaDataInRealTime = false
                if reader.canAdd(aOut) && writer.canAdd(aIn) {
                    reader.add(aOut)
                    writer.add(aIn)
                    audioOutput = aOut
                    audioInput = aIn
                }
            }

            guard reader.startReading() else {
                try? FileManager.default.removeItem(at: outputURL)
                finish(.failure(reader.error ?? MediaExportError.failed("Unable to read video frames.".local)))
                return
            }
            guard writer.startWriting() else {
                reader.cancelReading()
                try? FileManager.default.removeItem(at: outputURL)
                finish(.failure(writer.error ?? MediaExportError.failed("Unable to start video export.".local)))
                return
            }
            writer.startSession(atSourceTime: .zero)

            let rec709 = CGColorSpace(name: CGColorSpace.itur_709) ?? CGColorSpaceCreateDeviceRGB()
            let ciContext = makeCIContext(colorSpace: rec709)
            let outRect = CGRect(x: 0, y: 0, width: outW, height: outH)
            let minFrameInterval: Double = 1.0 / 30.0 - 0.002

            let group = DispatchGroup()
            let errorLock = NSLock()
            var renderError: Error?
            func setError(_ err: Error) {
                errorLock.lock()
                if renderError == nil { renderError = err }
                errorLock.unlock()
            }
            func hasError() -> Bool {
                errorLock.lock()
                defer { errorLock.unlock() }
                return renderError != nil
            }

            let videoPumpQueue = DispatchQueue(label: "com.33to9.TinyRecorder.compactVideo", qos: .userInitiated)
            var videoDone = false
            var lastWrittenPTS: Double = -.infinity
            var lastSourcePB: CVPixelBuffer? = nil
            var lastSourcePTSSec: Double = -.infinity
            var frameCount = 0
            var lastReportedProgress: Double = -1

            func renderAndAppend(_ srcPB: CVPixelBuffer, at pts: CMTime) -> Bool {
                autoreleasepool {
                    guard let pool = adaptor.pixelBufferPool else {
                        setError(MediaExportError.failed("Unable to allocate video frame buffer.".local))
                        return false
                    }
                    var dstPB: CVPixelBuffer?
                    let status = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &dstPB)
                    guard status == kCVReturnSuccess, let dst = dstPB else {
                        setError(MediaExportError.failed("Unable to allocate video frame buffer.".local))
                        return false
                    }
                    var ci = CIImage(cvPixelBuffer: srcPB)
                    if orientation != .up {
                        ci = ci.oriented(orientation)
                    }
                    if ci.extent.origin != .zero {
                        ci = ci.transformed(by: CGAffineTransform(translationX: -ci.extent.origin.x, y: -ci.extent.origin.y))
                    }
                    if scale < 0.999 {
                        // Single constant scale factor keeps 4K->1280p screen text crisp with zero cache growth.
                        if let lanczos = CIFilter(name: "CILanczosScaleTransform") {
                            lanczos.setValue(ci.clampedToExtent(), forKey: kCIInputImageKey)
                            lanczos.setValue(scale, forKey: kCIInputScaleKey)
                            lanczos.setValue(1.0, forKey: kCIInputAspectRatioKey)
                            if let scaled = lanczos.outputImage { ci = scaled }
                        } else {
                            ci = ci.clampedToExtent().transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                        }
                    } else {
                        ci = ci.clampedToExtent()
                    }
                    ciContext.render(ci.cropped(to: outRect), to: dst, bounds: outRect, colorSpace: rec709)
                    return adaptor.append(dst, withPresentationTime: pts)
                }
            }

            let pumpLock = NSLock()
            let hasAudioTrack = (audioOutput != nil && audioInput != nil)
            let audioPumpQueue: DispatchQueue? = hasAudioTrack
                ? DispatchQueue(label: "com.33to9.TinyRecorder.compactAudio", qos: .userInitiated)
                : nil
            var audioDone = !hasAudioTrack

            let isVideoDone = { () -> Bool in
                pumpLock.lock(); defer { pumpLock.unlock() }
                return videoDone
            }
            let isAudioDone = { () -> Bool in
                pumpLock.lock(); defer { pumpLock.unlock() }
                return audioDone
            }
            let finishVideoOnce = { (markFinished: Bool) in
                pumpLock.lock()
                if videoDone {
                    pumpLock.unlock()
                    return
                }
                videoDone = true
                pumpLock.unlock()
                if markFinished && writer.status == .writing {
                    videoInput.markAsFinished()
                }
                group.leave()
            }
            let finishAudioOnce = { (markFinished: Bool) in
                pumpLock.lock()
                if audioDone {
                    pumpLock.unlock()
                    return
                }
                audioDone = true
                pumpLock.unlock()
                if markFinished, let aIn = audioInput, writer.status == .writing {
                    aIn.markAsFinished()
                }
                group.leave()
            }
            let abortAllTracks = {
                finishVideoOnce(false)
                finishAudioOnce(false)
            }

            group.enter()
            if hasAudioTrack {
                group.enter()
            }
            cancellation.onCancel {
                abortAllTracks()
            }

            videoInput.requestMediaDataWhenReady(on: videoPumpQueue) {
                if isVideoDone() { return }
                if cancellation.isCancelled || writer.status == .failed || hasError() {
                    abortAllTracks()
                    return
                }
                while videoInput.isReadyForMoreMediaData {
                    if isVideoDone() { return }
                    if cancellation.isCancelled || writer.status == .failed || hasError() {
                        abortAllTracks()
                        return
                    }
                    guard let sample = videoOutput.copyNextSampleBuffer() else {
                        // Emit a final frame if the last source frame was decimated or if a static
                        // screen ended well before the audio track finished.
                        if let tailPB = lastSourcePB, lastWrittenPTS.isFinite {
                            let desiredEnd = max(lastSourcePTSSec, duration - 0.033)
                            let missedLastSource = lastSourcePTSSec > lastWrittenPTS + 0.001
                            let staticTailGap = (duration - lastWrittenPTS) > 0.25
                            if (missedLastSource || staticTailGap) && desiredEnd > lastWrittenPTS + 0.001 {
                                let tailTime = CMTime(seconds: desiredEnd, preferredTimescale: 600)
                                if !renderAndAppend(tailPB, at: tailTime), let err = writer.error {
                                    setError(err)
                                    abortAllTracks()
                                    return
                                }
                            }
                        }
                        lastSourcePB = nil
                        finishVideoOnce(true)
                        return
                    }
                    guard let srcPB = CMSampleBufferGetImageBuffer(sample) else { continue }
                    let pts = CMSampleBufferGetPresentationTimeStamp(sample)
                    let ptsSec = CMTimeGetSeconds(pts)
                    guard pts.isNumeric, ptsSec.isFinite, CMTimeCompare(pts, .zero) >= 0 else { continue }

                    lastSourcePB = srcPB
                    lastSourcePTSSec = ptsSec

                    // Decimate >30fps bursts while preserving VFR timing on static segments.
                    if ptsSec - lastWrittenPTS < minFrameInterval { continue }

                    let appended = renderAndAppend(srcPB, at: pts)

                    if !appended {
                        setError(writer.error ?? MediaExportError.failed("Unable to finish video export.".local))
                        abortAllTracks()
                        return
                    }

                    lastWrittenPTS = ptsSec
                    frameCount += 1
                    if frameCount % 240 == 0, let pool = adaptor.pixelBufferPool {
                        CVPixelBufferPoolFlush(pool, .excessBuffers)
                    }
                    let p = min(0.95, max(0, ptsSec / duration) * 0.95)
                    if p - lastReportedProgress >= 0.02 {
                        lastReportedProgress = p
                        DispatchQueue.main.async { progress(p) }
                    }
                }
            }

            if let aOut = audioOutput, let aIn = audioInput, let audioPumpQueue {
                aIn.requestMediaDataWhenReady(on: audioPumpQueue) {
                    if isAudioDone() { return }
                    if cancellation.isCancelled || writer.status == .failed || hasError() {
                        abortAllTracks()
                        return
                    }
                    while aIn.isReadyForMoreMediaData {
                        if isAudioDone() { return }
                        if cancellation.isCancelled || writer.status == .failed || hasError() {
                            abortAllTracks()
                            return
                        }
                        guard let sample = aOut.copyNextSampleBuffer() else {
                            finishAudioOnce(true)
                            return
                        }
                        if !aIn.append(sample) {
                            setError(writer.error ?? MediaExportError.failed("Unable to finish video export.".local))
                            abortAllTracks()
                            return
                        }
                    }
                }
            }

            group.notify(queue: compactQueue) {
                // Drain any in-flight pump callback on the serial queues before touching reader/writer.
                videoPumpQueue.sync { lastSourcePB = nil }
                audioPumpQueue?.sync {}

                errorLock.lock()
                let capturedError = renderError
                errorLock.unlock()

                if cancellation.isCancelled {
                    reader.cancelReading()
                    writer.cancelWriting()
                    try? FileManager.default.removeItem(at: outputURL)
                    finish(.failure(MediaExportError.cancelled))
                    return
                }
                if let err = capturedError ?? reader.error ?? writer.error {
                    reader.cancelReading()
                    writer.cancelWriting()
                    try? FileManager.default.removeItem(at: outputURL)
                    finish(.failure(err))
                    return
                }
                if frameCount == 0 {
                    reader.cancelReading()
                    writer.cancelWriting()
                    try? FileManager.default.removeItem(at: outputURL)
                    finish(.failure(MediaExportError.noVideoTrack))
                    return
                }
                writer.finishWriting {
                    if cancellation.isCancelled {
                        try? FileManager.default.removeItem(at: outputURL)
                        finish(.failure(MediaExportError.cancelled))
                        return
                    }
                    if writer.status == .completed {
                        // Only reject as "already compact" when the source is ALREADY a single-track
                        // H.264 MP4 at the same dimensions; always keep H.265/MOV -> H.264 conversions.
                        if sourceAlreadyUniversalMP4,
                           sourceFileSize > 0,
                           let outSize = DiskSpace.fileSize(at: outputURL.path),
                           outSize >= sourceFileSize {
                            try? FileManager.default.removeItem(at: outputURL)
                            finish(.failure(MediaExportError.alreadyCompact))
                            return
                        }
                        DispatchQueue.main.async { progress(1.0) }
                        finish(.success(outputURL))
                    } else {
                        try? FileManager.default.removeItem(at: outputURL)
                        finish(.failure(writer.error ?? MediaExportError.failed("Unable to finish video export.".local)))
                    }
                }
            }
        }
    }
}
