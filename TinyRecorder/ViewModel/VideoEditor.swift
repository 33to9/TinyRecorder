import UniformTypeIdentifiers
import UserNotifications
import SwiftUI
import Combine
import AVKit

class RecorderPlayerModel: NSObject, ObservableObject {
    @Published var playerView: AVPlayerView
    var asset: AVAsset?
    var fileUrl: URL?
    var playerItem: AVPlayerItem!
    weak var nsWindow: NSWindow?
    private var observedItem: AVPlayerItem?
    private var trimmingCancellable: AnyCancellable?
    private var didBeginTrimming = false
    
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
    }
    
    func loadVideo(fromUrl: URL, completion: @escaping () -> Void) {
        removeObservers()
        didBeginTrimming = false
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
                self.nsWindow?.close()
                return
            }
            if self.playerView.canBeginTrimming {
                self.startTrimmingIfReady()
            }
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
                    SCContext.showNotification(title: "Failed to save file".local, body: "loaded unknown video format".local, id: "quickrecorder.error.\(UUID().uuidString)")
                    self.nsWindow?.close()
                    return
                }
                let dateFormatter = DateFormatter()
                dateFormatter.dateFormat = "y-MM-dd HH.mm.ss"
                let basePath = fileUrl.deletingPathExtension().path
                let stamp = dateFormatter.string(from: Date())
                var filePath = basePath + " (Cropped in ".local + "\(stamp))." + fileEnding
                if fd.fileExists(atPath: filePath) {
                    var n = 2
                    repeat {
                        filePath = basePath + " (Cropped in ".local + "\(stamp) \(n))." + fileEnding
                        n += 1
                    } while fd.fileExists(atPath: filePath)
                }
                guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
                    SCContext.showNotification(title: "Failed to save file".local, body: "Unable to create export session.".local, id: "quickrecorder.error.\(UUID().uuidString)")
                    self.nsWindow?.close()
                    return
                }
                session.outputURL = filePath.url
                session.outputFileType = fileType
                session.timeRange = timeRange
                SCContext.beginFinalization()
                session.exportAsynchronously {
                    defer { SCContext.endFinalization() }
                    if session.status != .completed {
                        if fd.fileExists(atPath: filePath) {
                            try? fd.removeItem(atPath: filePath)
                        }
                        let err = session.error?.localizedDescription ?? "Unknown Error".local
                        print("Error: \(err)")
                        SCContext.showNotification(title: "Failed to save file".local, body: err, id: "quickrecorder.error.\(UUID().uuidString)")
                    } else {
                        print("Trimmed video exported successfully.")
                        if ud.bool(forKey: "copyToClipboard") {
                            DispatchQueue.main.async {
                                if fd.fileExists(atPath: filePath) {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.writeObjects([filePath.url as NSURL])
                                }
                            }
                        }
                        if ud.bool(forKey: "showPreview") {
                            DispatchQueue.main.async {
                                SCContext.showPreview(path: filePath)
                            }
                        } else {
                            let content = UNMutableNotificationContent()
                            content.title = "Clip Saved".local
                            content.body = String(format: "File saved to: %@".local, filePath)
                            content.sound = UNNotificationSound.default
                            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
                            let request = UNNotificationRequest(identifier: "quickrecorder.completed.\(UUID().uuidString)", content: content, trigger: trigger)
                            UNUserNotificationCenter.current().add(request) { error in
                                if let error = error { print("Notification failed to send：\(error.localizedDescription)") }
                            }
                        }
                    }
                }
                self.nsWindow?.close()
            } else {
                self.nsWindow?.close()
            }
        }
    }
    
    func cleanup() {
        // 移除所有观察者
        removeObservers()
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
                    .onAppear {playerViewModel.loadVideo(fromUrl: videoURL) {}}
                    .padding(4)
                    .background(
                        Rectangle()
                            .foregroundStyle(.black)
                            .cornerRadius(5)
                    )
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
