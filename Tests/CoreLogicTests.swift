import AVFoundation
import CoreVideo
import Foundation

// Minimal stubs for the 3 SCContext symbols referenced by MediaExporter.swift.
extension String {
    var local: String { self }
}

enum SCContext {
    private static let lock = NSLock()
    private static var _pendingMixes = 0

    static var pendingMixes: Int {
        lock.lock(); defer { lock.unlock() }
        return _pendingMixes
    }

    static func beginFinalization() {
        lock.lock(); _pendingMixes += 1; lock.unlock()
    }

    static func endFinalization() {
        lock.lock(); _pendingMixes -= 1; lock.unlock()
    }

    static func recordingMetadata() -> [AVMetadataItem] {
        []
    }
}

private var passed = 0
private var failed = 0

private func check(_ condition: @autoclosure () -> Bool, _ name: String) {
    if condition() {
        print("  PASS: \(name)")
        passed += 1
    } else {
        fputs("  FAIL: \(name)\n", stderr)
        failed += 1
    }
}

private func makeSyntheticVideo(at url: URL) throws {
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let videoSettings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: 160,
        AVVideoHeightKey: 120,
    ]
    let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: videoInput,
        sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 160,
            kCVPixelBufferHeightKey as String: 120,
        ]
    )
    writer.add(videoInput)
    guard writer.startWriting() else {
        throw writer.error ?? NSError(domain: "CoreLogicTests", code: 1)
    }
    writer.startSession(atSourceTime: .zero)

    let group = DispatchGroup()
    group.enter()
    let queue = DispatchQueue(label: "test.synth.video")
    var frame = 0
    let totalFrames = 12
    videoInput.requestMediaDataWhenReady(on: queue) {
        while videoInput.isReadyForMoreMediaData {
            if frame >= totalFrames {
                videoInput.markAsFinished()
                group.leave()
                return
            }
            var pb: CVPixelBuffer?
            CVPixelBufferCreate(kCFAllocatorDefault, 160, 120, kCVPixelFormatType_32BGRA, nil, &pb)
            if let pb {
                CVPixelBufferLockBaseAddress(pb, [])
                if let base = CVPixelBufferGetBaseAddress(pb) {
                    let byteCount = CVPixelBufferGetBytesPerRow(pb) * 120
                    memset(base, Int32((frame * 20) & 0xFF), byteCount)
                }
                CVPixelBufferUnlockBaseAddress(pb, [])
                _ = adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 24))
            }
            frame += 1
        }
    }
    group.wait()

    let finishGroup = DispatchGroup()
    finishGroup.enter()
    writer.finishWriting { finishGroup.leave() }
    finishGroup.wait()
    if writer.status != .completed {
        throw writer.error ?? NSError(domain: "CoreLogicTests", code: 2)
    }
}

@main
struct CoreLogicTests {
    static func main() {
        let fm = FileManager.default
        let tmpDir = fm.temporaryDirectory.appendingPathComponent("tinyrecorder-core-tests-\(UUID().uuidString)")
        try! fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmpDir) }

        print("== 1. DiskSpace ==")
        let nestedMissing = tmpDir.appendingPathComponent("does/not/exist/file.mp4").path
        let avail = DiskSpace.availableBytes(at: nestedMissing)
        check((avail ?? 0) > 0, "DiskSpace.availableBytes walks up missing ancestors")
        let sampleFile = tmpDir.appendingPathComponent("sample.bin")
        try! Data(repeating: 0xAB, count: 4096).write(to: sampleFile)
        check(DiskSpace.fileSize(at: sampleFile.path) == 4096, "DiskSpace.fileSize reads exact byte length")
        check(!DiskSpace.formatted(4096).isEmpty, "DiskSpace.formatted returns non-empty label")

        print("== 2. SleepPreventer ==")
        SleepPreventer.shared.preventSleep(reason: "TinyRecorder unit test")
        SleepPreventer.shared.preventSleep(reason: "TinyRecorder unit test idempotent")
        SleepPreventer.shared.allowSleep()
        SleepPreventer.shared.allowSleep()
        check(true, "SleepPreventer idempotent prevent/allow completes cleanly")

        print("== 3. ExportCancellation ==")
        do {
            let token = ExportCancellation()
            var fireCount = 0
            let lock = NSLock()
            token.onCancel {
                lock.lock(); fireCount += 1; lock.unlock()
            }
            check(!token.isCancelled, "ExportCancellation starts uncancelled")
            token.cancel()
            token.cancel()
            check(token.isCancelled, "ExportCancellation flips to cancelled")
            check(fireCount == 1, "ExportCancellation invokes registered onCancel handler once")

            var lateFire = 0
            token.onCancel { lateFire += 1 }
            check(lateFire == 1, "ExportCancellation invokes late onCancel handler immediately")
        }

        print("== 4. MediaExporter.uniqueOutputURL & formattedFileSize ==")
        do {
            let src = tmpDir.appendingPathComponent("Clip.mp4")
            try! Data(repeating: 1, count: 16).write(to: src)
            let u1 = MediaExporter.uniqueOutputURL(near: src, suffix: " (compact)", extension: "mp4")
            check(u1.lastPathComponent == "Clip (compact).mp4", "uniqueOutputURL appends suffix cleanly")
            try! Data(repeating: 1, count: 16).write(to: u1)
            let u2 = MediaExporter.uniqueOutputURL(near: src, suffix: " (compact)", extension: "mp4")
            check(u2.lastPathComponent == "Clip (compact 2).mp4", "uniqueOutputURL increments parenthesized suffix")

            let pkg = tmpDir.appendingPathComponent("Audio.qma")
            try! fm.createDirectory(at: pkg, withIntermediateDirectories: true)
            try! Data(repeating: 0, count: 2048).write(to: pkg.appendingPathComponent("sys.m4a"))
            try! Data(repeating: 0, count: 1024).write(to: pkg.appendingPathComponent("mic.m4a"))
            check(DiskSpace.fileSize(at: pkg.path) == 3072, "DiskSpace.fileSize sums regular files inside .qma package")
            check(MediaExporter.formattedFileSize(atPath: pkg.path) != nil, "formattedFileSize handles .qma package directory")
        }

        print("== 5. MediaExporter.exportGIF & exportCompactMP4 cancellation/cleanup ==")
        do {
            let synthURL = tmpDir.appendingPathComponent("Synthetic.mov")
            try! makeSyntheticVideo(at: synthURL)
            check(fm.fileExists(atPath: synthURL.path), "synthetic test video generated")

            let waitMain: (TimeInterval, () -> Bool) -> Bool = { timeout, predicate in
                let deadline = Date(timeIntervalSinceNow: timeout)
                while !predicate() && Date() < deadline {
                    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
                }
                return predicate()
            }

            // Test pre-cancelled exportCompactMP4 finishes quickly without deadlock or leaked finalization
            let cancelToken = ExportCancellation()
            cancelToken.cancel()
            var cancelResult: Result<URL, Error>?
            MediaExporter.exportCompactMP4(from: synthURL, cancellation: cancelToken, progress: { _ in }) { res in
                cancelResult = res
            }
            let cancelDone = waitMain(10) { cancelResult != nil && SCContext.pendingMixes == 0 }
            check(cancelDone, "exportCompactMP4 cancellation resolves without deadlock")
            if case .failure(let err)? = cancelResult, case MediaExportError.cancelled = err {
                check(true, "exportCompactMP4 reports .cancelled error")
            } else {
                check(false, "exportCompactMP4 reports .cancelled error")
            }
            check(SCContext.pendingMixes == 0, "exportCompactMP4 balances begin/endFinalization on cancel")

            // Test real GIF export produces a valid GIF89a file and balances finalization
            let gifToken = ExportCancellation()
            var gifResult: Result<URL, Error>?
            MediaExporter.exportGIF(from: synthURL, cancellation: gifToken, progress: { _ in }) { res in
                gifResult = res
            }
            let gifDone = waitMain(30) { gifResult != nil && SCContext.pendingMixes == 0 }
            check(gifDone, "exportGIF completes within timeout")
            if case .success(let gifURL)? = gifResult {
                let data = (try? Data(contentsOf: gifURL)) ?? Data()
                let header = String(data: data.prefix(6), encoding: .ascii)
                check(header == "GIF89a" || header == "GIF87a", "exportGIF outputs valid GIF file")
            } else {
                check(false, "exportGIF outputs valid GIF file")
            }
            check(SCContext.pendingMixes == 0, "exportGIF balances begin/endFinalization")

            // Test real compact MP4 conversion of a small .mov succeeds instead of falsely
            // rejecting as .alreadyCompact (non-MP4 / H.265 sources must still convert to H.264 MP4).
            let compactToken = ExportCancellation()
            var compactResult: Result<URL, Error>?
            MediaExporter.exportCompactMP4(from: synthURL, cancellation: compactToken, progress: { _ in }) { res in
                compactResult = res
            }
            let compactDone = waitMain(30) { compactResult != nil && SCContext.pendingMixes == 0 }
            check(compactDone, "exportCompactMP4 completes on .mov source within timeout")
            if case .success(let mp4URL)? = compactResult {
                check(mp4URL.pathExtension.lowercased() == "mp4" && (DiskSpace.fileSize(at: mp4URL.path) ?? 0) > 0, "exportCompactMP4 converts small .mov to non-empty .mp4")
            } else {
                check(false, "exportCompactMP4 converts small .mov to non-empty .mp4")
            }
            check(SCContext.pendingMixes == 0, "exportCompactMP4 balances begin/endFinalization")
        }

        print("== Swift Core Tests Summary: \(passed) passed, \(failed) failed ==")
        if failed > 0 { exit(1) }
    }
}
