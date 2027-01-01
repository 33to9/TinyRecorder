import UniformTypeIdentifiers
import UserNotifications
import SwiftUI
import Combine
import AVKit

class RecorderPlayerModel: NSObject, ObservableObject {
    @Published var playerView: AVPlayerView
    @Published var isExporting: Bool = false
    @Published var exportProgress: Double = 0
    var asset: AVAsset?
    var fileUrl: URL?
    var playerItem: AVPlayerItem!
    weak var nsWindow: NSWindow?
    var fromAutoTrim: Bool = false
    var recordingType: StreamType? = nil
    var copyToClipboardOverride: Bool = false
    private var observedItem: AVPlayerItem?
    private var trimmingCancellable: AnyCancellable?
    private var exportProgressTimer: Timer?
    private weak var activeExportSession: AVAssetExportSession?
    private var didBeginTrimming = false
    private var didResolveAutoTrim = false
    
    override init() {
        self.playerView = AVPlayerView()
        super.init()
        self.playerView.player = AVPlayer()
    }
    
    deinit {
        removeObservers()
    }
    
    /// 移除 KVO 与 Combine 观察者（可重复调用）
    private func removeObservers() {
        if let item = observedItem {
            item.removeObserver(self, forKeyPath: #keyPath(AVPlayerItem.status))
            observedItem = nil
        }
        trimmingCancellable?.cancel()
        trimmingCancellable = nil
        exportProgressTimer?.invalidate()
        exportProgressTimer = nil
    }
    
    func loadVideo(fromUrl: URL, completion: @escaping () -> Void) {
        removeObservers()
        didBeginTrimming = false
        didResolveAutoTrim = false
        fileUrl = fromUrl
        asset = AVAsset(url: fromUrl)
        guard let asset = asset else { return }
        playerItem = AVPlayerItem(asset: asset)
        playerView.player?.replaceCurrentItem(with: playerItem)
        playerView.controlsStyle = .inline
        
        playerItem.addObserver(self, forKeyPath: #keyPath(AVPlayerItem.status), options: [.new], context: nil)
        observedItem = playerItem
        
        trimmingCancellable = playerView.publisher(for: \.canBeginTrimming)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] canTrim in
                guard let self, canTrim, self.playerItem?.status == .readyToPlay else { return }
                self.startTrimmingIfReady()
                completion()
            }
    }
    
    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey : Any]?, context: UnsafeMutableRawPointer?) {
        guard let playerItem = object as? AVPlayerItem, keyPath == #keyPath(AVPlayerItem.status) else {
            super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
            return
        }
        
        let status = playerItem.status
        guard status == .readyToPlay || status == .failed else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.observedItem === playerItem {
                playerItem.removeObserver(self, forKeyPath: #keyPath(AVPlayerItem.status))
                self.observedItem = nil
            }
            if status == .failed {
                let err = playerItem.error?.localizedDescription ?? "Unknown Error".local
                SCContext.showNotification(title: "Failed to open file".local, body: err, id: "quickrecorder.error.\(UUID().uuidString)")
                self.resolveAutoTrimWithOriginal(showCompletionFeedback: false)
                self.nsWindow?.close()
                return
            }
            if self.playerView.canBeginTrimming {
                self.startTrimmingIfReady()
            }
        }
    }

    private func resolveAutoTrimWithOriginal(showCompletionFeedback: Bool) {
        guard fromAutoTrim, !didResolveAutoTrim, let originalURL = fileUrl else { return }
        didResolveAutoTrim = true
        SCContext.copyRecordingToClipboard(originalURL, force: copyToClipboardOverride)
        if fd.fileExists(atPath: originalURL.path) {
            PostRecordAction.runIfConfigured(for: originalURL, type: recordingType)
        }
        guard showCompletionFeedback else { return }
        if ud.bool(forKey: "showPreview") {
            DispatchQueue.main.async {
                SCContext.showPreview(path: originalURL.path)
            }
        } else {
            SCContext.showNotification(
                title: "Recording Completed".local,
                body: String(format: "File saved to: %@".local, originalURL.path),
                id: "quickrecorder.completed.\(UUID().uuidString)"
            )
        }
    }

    private func startTrimmingIfReady() {
        guard !didBeginTrimming, let playerItem = self.playerItem, self.playerView.canBeginTrimming else { return }
        didBeginTrimming = true
        trimmingCancellable?.cancel()
        trimmingCancellable = nil
        self.playerView.beginTrimming { [weak self] result in
            guard let self = self else { return }
            if result == .okButton {
                guard let fileUrl = self.fileUrl, let asset = self.asset else {
                    self.nsWindow?.close()
                    return
                }
                // Untouched trim handles stay kCMTimeInvalid (meaning 0 and duration respectively).
                let startTime = playerItem.reversePlaybackEndTime.isNumeric ? playerItem.reversePlaybackEndTime : .zero
                let endTime = playerItem.forwardPlaybackEndTime.isNumeric ? playerItem.forwardPlaybackEndTime : playerItem.duration
                guard endTime.isNumeric, CMTimeCompare(endTime, startTime) > 0 else {
                    self.resolveAutoTrimWithOriginal(showCompletionFeedback: true)
                    self.nsWindow?.close()
                    return
                }
                let timeRange = CMTimeRangeFromTimeToTime(start: startTime, end: endTime)
                let fileEnding = fileUrl.pathExtension.lowercased()
                let fileType: AVFileType
                switch fileEnding {
                case VideoFormat.mov.rawValue: fileType = .mov
                case VideoFormat.mp4.rawValue: fileType = .mp4
                default:
                    SCContext.showNotification(title: "Failed to save file".local, body: "Unsupported video format.".local, id: "quickrecorder.error.\(UUID().uuidString)")
                    self.resolveAutoTrimWithOriginal(showCompletionFeedback: false)
                    self.nsWindow?.close()
                    return
                }
                let outputURL = MediaExporter.uniqueOutputURL(near: fileUrl, suffix: " (Trimmed)".local, extension: fileEnding)
                let filePath = outputURL.path
                guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
                    SCContext.showNotification(title: "Failed to save file".local, body: "Unable to create export session.".local, id: "quickrecorder.error.\(UUID().uuidString)")
                    self.resolveAutoTrimWithOriginal(showCompletionFeedback: false)
                    self.nsWindow?.close()
                    return
                }
                session.outputURL = outputURL
                session.outputFileType = fileType
                session.timeRange = timeRange
                self.activeExportSession = session
                self.isExporting = true
                self.exportProgress = 0
                self.playerView.player?.pause()
                self.exportProgressTimer?.invalidate()
                self.exportProgressTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self, weak session] _ in
                    guard let self, let session else { return }
                    self.exportProgress = Double(session.progress)
                }
                SCContext.beginFinalization()
                session.exportAsynchronously { [weak self] in
                    defer { SCContext.endFinalization() }
                    let status = session.status
                    let error = session.error
                    DispatchQueue.main.async {
                        self?.exportProgressTimer?.invalidate()
                        self?.exportProgressTimer = nil
                        self?.activeExportSession = nil
                        self?.isExporting = false
                        self?.exportProgress = 1.0
                        if status != .completed {
                            if fd.fileExists(atPath: filePath) {
                                try? fd.removeItem(atPath: filePath)
                            }
                            if status != .cancelled {
                                let err = error?.localizedDescription ?? "Unknown Error".local
                                print("Error: \(err)")
                                SCContext.showNotification(title: "Failed to save file".local, body: err, id: "quickrecorder.error.\(UUID().uuidString)")
                            }
                            self?.resolveAutoTrimWithOriginal(showCompletionFeedback: status == .cancelled)
                        } else {
                            print("Trimmed video exported successfully.")
                            let isAuto = self?.fromAutoTrim ?? false
                            let recType = self?.recordingType
                            let forceCopy = self?.copyToClipboardOverride ?? false
                            self?.didResolveAutoTrim = true
                            SCContext.copyRecordingToClipboard(outputURL, force: forceCopy)
                            if isAuto && fd.fileExists(atPath: filePath) {
                                PostRecordAction.runIfConfigured(for: outputURL, type: recType)
                            }
                            if ud.bool(forKey: "showPreview") {
                                SCContext.showPreview(path: filePath)
                            } else {
                                SCContext.showNotification(
                                    title: "Clip Saved".local,
                                    body: String(format: "File saved to: %@".local, filePath),
                                    id: "quickrecorder.completed.\(UUID().uuidString)"
                                )
                            }
                        }
                        self?.nsWindow?.close()
                    }
                }
            } else {
                self.resolveAutoTrimWithOriginal(showCompletionFeedback: true)
                self.nsWindow?.close()
            }
        }
    }
    
    func cleanup() {
        if let session = activeExportSession, session.status == .exporting || session.status == .waiting {
            session.cancelExport()
            activeExportSession = nil
        }
        resolveAutoTrimWithOriginal(showCompletionFeedback: true)
        // 移除所有观察者
        removeObservers()
        isExporting = false
        playerView.player?.pause()
        playerView.player = nil // 移除 player 对象
        playerItem = nil
        asset = nil
        fileUrl = nil
    }
}

struct RecorderPlayerView: NSViewRepresentable {
    typealias NSViewType = AVPlayerView

    var playerView: AVPlayerView

    func makeNSView(context: Context) -> AVPlayerView {
        return playerView
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {}

}

struct VideoTrimmerView: View {
    let videoURL: URL
    var fromAutoTrim: Bool = false
    var recordingType: StreamType? = nil
    var copyToClipboardOverride: Bool = false
    @StateObject var playerViewModel: RecorderPlayerModel = .init()

    var body: some View {
        VStack {
            HStack {
                Image(systemName: "timeline.selection")
                    .font(.system(size: 13, weight: .bold))
                    .offset(y: 0.5)
                Text(videoURL.lastPathComponent)
                    .font(.system(size: 13, weight: .bold))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 76)
            ZStack {
                RecorderPlayerView(playerView: playerViewModel.playerView)
                    .onAppear {
                        playerViewModel.fromAutoTrim = fromAutoTrim
                        playerViewModel.recordingType = recordingType
                        playerViewModel.copyToClipboardOverride = copyToClipboardOverride
                        playerViewModel.loadVideo(fromUrl: videoURL) {}
                    }
                    .padding(4)
                    .background(
                        Rectangle()
                            .foregroundStyle(.black)
                            .cornerRadius(5)
                    )
                    .disabled(playerViewModel.isExporting)
                if playerViewModel.isExporting {
                    VStack(spacing: 10) {
                        ProgressView(value: min(1.0, max(0.02, playerViewModel.exportProgress)))
                            .progressViewStyle(.linear)
                            .frame(width: 220)
                        Text("Exporting trimmed clip…")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                }
            }.padding([.bottom, .leading, .trailing])
        }
        .padding(.top, -22)
        .background(WindowAccessor(onWindowOpen: { window in
            let stdURL = videoURL.standardizedFileURL
            window?.styleMask.insert(.resizable)
            window?.representedURL = stdURL
            playerViewModel.nsWindow = window
            if !SCContext.trimingList.contains(stdURL) {
                SCContext.trimingList.append(stdURL)
            }
        }, onWindowClose: {
            let stdURL = videoURL.standardizedFileURL
            playerViewModel.cleanup()
            playerViewModel.nsWindow = nil
            SCContext.trimingList.removeAll(where: { $0 == stdURL })
        }))
        //.navigationTitle(videoURL.lastPathComponent)
        //.preferredColorScheme(.dark)
    }
}
