//
//  qmaPlayer.swift
//  TinyRecorder
//
//  Created by apple on 2024/6/28.
//

import Foundation
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct qmaPlayerView: View {
    @State private var info: qmaPackageHandle.Info
    let fileURL: URL
    @State private var overPlay: Bool = false
    @State private var overStop: Bool = false
    @State private var overSave: Bool = false
    @State private var overExport: Bool = false
    @State private var savedFeedback: Bool = false
    @StateObject private var audioPlayerManager = AudioPlayerManager()

    private var hasUnsavedChanges: Bool {
        abs(info.sysVol - audioPlayerManager.sysVol) > 0.001 || abs(info.micVol - audioPlayerManager.micVol) > 0.001
    }

    init(info: qmaPackageHandle.Info, fileURL: URL) {
        self._info = State(initialValue: info)
        self.fileURL = fileURL
    }
    
    var body: some View {
        ZStack(alignment: .top) {
            VisualEffectView().ignoresSafeArea()
            VStack(spacing: 3) {
                Button {} label: {
                    PlayerSlider(percentage: $audioPlayerManager.progress, audioLength: $audioPlayerManager.audioLength){ editing in
                        if !editing {
                            let newTime = audioPlayerManager.progress * audioPlayerManager.getPlayerDuration()
                            audioPlayerManager.seek(to: newTime)
                            audioPlayerManager.shouldPlay = false
                        } else {
                            if audioPlayerManager.isPlaying {
                                audioPlayerManager.pause()
                                audioPlayerManager.shouldPlay = true
                            }
                        }
                    }.frame(height: 30)
                }
                .buttonStyle(.plain)
                .disabled(audioPlayerManager.exporting)
                
                HStack(spacing: 4) {
                    Rectangle().opacity(0.00001).frame(width: 30)
                    Spacer()
                    Button {
                        audioPlayerManager.stop()
                    } label: {
                        ZStack {
                            Rectangle()
                                .cornerRadius(6)
                                .foregroundColor(.secondary.opacity(overStop ? 0.1 : 0.00001))
                            Image(systemName: "stop.fill")
                                .font(.system(size: 20))
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Stop Play")
                    .accessibilityLabel(Text("Stop Play"))
                    .frame(width: 30, height: 30)
                    .disabled(audioPlayerManager.exporting)
                    .onHover { hovering in overStop = hovering }
                    
                    Button {
                        if audioPlayerManager.isPlaying {
                            audioPlayerManager.pause()
                        } else {
                            audioPlayerManager.play()
                        }
                    } label: {
                        ZStack {
                            Rectangle()
                                .cornerRadius(6)
                                .foregroundColor(.secondary.opacity(overPlay ? 0.1 : 0.00001))
                            Image(systemName: audioPlayerManager.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 30))
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Play / Pause")
                    .accessibilityLabel(Text("Play / Pause"))
                    .frame(width: 35, height: 35)
                    .padding(.leading, 2)
                    .disabled(audioPlayerManager.exporting || audioPlayerManager.loadError != nil)
                    .onHover { hovering in overPlay = hovering }
                    
                    Button {
                        saveQMA()
                    } label: {
                        ZStack {
                            Rectangle()
                                .cornerRadius(6)
                                .foregroundColor(.secondary.opacity(overSave ? 0.1 : 0.00001))
                            if savedFeedback {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.green)
                            } else {
                                Image("save")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 16.5)
                                    .foregroundColor(.primary)
                                    .opacity(hasUnsavedChanges ? 1.0 : 0.4)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .help(savedFeedback ? "Saved".local : "Save Changes".local)
                    .accessibilityLabel(Text(savedFeedback ? "Saved".local : "Save Changes".local))
                    .frame(width: 30, height: 30)
                    .disabled(audioPlayerManager.exporting || audioPlayerManager.loadError != nil || (!hasUnsavedChanges && !savedFeedback))
                    .onHover { hovering in overSave = hovering }
                    
                    Spacer()
                    
                    Button {
                        saveQMA()
                        audioPlayerManager.export()
                    } label: {
                        ZStack {
                            Rectangle()
                                .cornerRadius(6)
                                .foregroundColor(.secondary.opacity(overExport ? 0.1 : 0.00001))
                            if audioPlayerManager.exporting {
                                ActivityIndicator()
                            } else {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 18))
                                    .foregroundColor(.secondary)
                                    .offset(y: -2)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Export")
                    .accessibilityLabel(Text("Export"))
                    .frame(width: 30, height: 30)
                    .disabled(audioPlayerManager.exporting || audioPlayerManager.loadError != nil)
                    .onHover { hovering in overExport = hovering }
                }
                
                if let loadError = audioPlayerManager.loadError {
                    Label(loadError, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Button {} label: {
                        HStack(spacing: 14) {
                            HStack(spacing: 2) {
                                Image(systemName: "speaker.wave.2.fill")
                                Text("\(Int(audioPlayerManager.sysVol * 100))%").foregroundColor(.secondary).frame(width: 40)
                                VolumeSlider(percentage: $audioPlayerManager.sysVol, maxValue: 4){ editing in }
                                    .frame(height: 16)
                                    .disabled(audioPlayerManager.exporting)
                            }
                            HStack(spacing: 2) {
                                Image(systemName: "mic.fill")
                                Text("\(Int(audioPlayerManager.micVol * 100))%").foregroundColor(.secondary).frame(width: 40)
                                VolumeSlider(percentage: $audioPlayerManager.micVol, maxValue: 4){ editing in }
                                    .frame(height: 16)
                                    .disabled(audioPlayerManager.exporting)
                            }
                        }
                    }.buttonStyle(.plain)
                }
            }.padding().padding(.top, -14)
        }
        .onAppear {
            audioPlayerManager.loadAudioFiles(format: info.format, package: fileURL, encoder: info.encoder, saveMP3: info.exportMP3)
            audioPlayerManager.sysVol = info.sysVol
            audioPlayerManager.micVol = info.micVol
        }
        .background(WindowAccessor(onWindowOpen: { w in
            guard let w = w else { return }
            if abs(w.contentLayoutRect.height - 142) > 1 {
                w.setContentSize(CGSize(width: max(420, w.frame.width), height: 142))
            }
            w.isMovableByWindowBackground = true
            w.titlebarAppearsTransparent = true
        }, onWindowActive: { w in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { w?.titlebarAppearsTransparent = true }
        }, onWindowDeactivate: { w in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { w?.titlebarAppearsTransparent = true }
        }, onWindowClose: { audioPlayerManager.reset() }))
    }
    
    func saveQMA() {
        guard hasUnsavedChanges else { return }
        info.sysVol = audioPlayerManager.sysVol
        info.micVol = audioPlayerManager.micVol
        do {
            try qmaPackageHandle.saveInfo(info, to: fileURL)
            savedFeedback = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                savedFeedback = false
            }
        } catch {
            SCContext.showNotification(
                title: "Failed to save file".local,
                body: error.localizedDescription,
                id: "quickrecorder.error.\(UUID().uuidString)"
            )
        }
    }
}

struct VisualEffectView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let effectView = NSVisualEffectView()
        effectView.state = .active
        return effectView
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
    }
}

struct VolumeSlider: View {
    @Binding var percentage: Float
    @State var maxValue: Float = 1.0
    @State private var isDragging = false
    @State private var isHover = false

    var onEditingChanged: (Bool) -> Void // Callback for editing changes

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Group {
                    Rectangle()
                        .foregroundColor(.secondary.opacity(0.2))
                    Rectangle()
                        .foregroundColor(.accentColor)
                        .frame(width: geometry.size.width * CGFloat(min(1.0, self.percentage / maxValue)))
                }.frame(height: 5).cornerRadius(12)
                Circle()
                    .shadow(radius: 1)
                    .foregroundColor(.white)
                    .opacity(isHover || isDragging ? 1.0 : 0.00001)
                    .frame(width: 16, height: 16)
                    .offset(x: geometry.size.width * CGFloat(min(1.0, self.percentage / maxValue)) - 8)
            }.onHover { hovering in isHover = hovering }
                .compositingGroup()
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        self.percentage = min(max(0, Float(value.location.x / geometry.size.width) * maxValue), maxValue)
                        self.isDragging = true // Indicate dragging
                        self.onEditingChanged(true) // Notify that editing started
                    }
                    .onEnded { value in
                        // Update the bound percentage value when dragging ends
                        self.percentage = min(max(0, Float(value.location.x / geometry.size.width) * maxValue), maxValue)
                        self.isDragging = false // Indicate dragging ended
                        self.onEditingChanged(false) // Notify that editing ended
                    }
                )
        }
    }
}

struct PlayerSlider: View {
    @Binding var percentage: Double
    @Binding var audioLength: TimeInterval
    @State private var isDragging = false
    @State private var isHover = false
    @State private var temporaryPercentage: Double = 0.0 // Temporary value during dragging

    var onEditingChanged: (Bool) -> Void // Callback for editing changes

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 2) {
                HStack {
                    Text(hms(Int((isDragging ? temporaryPercentage : percentage) * audioLength)))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(hms(Int(audioLength)))
                        .foregroundColor(.secondary)
                }
                ZStack(alignment: .leading) {
                    Group {
                        Rectangle()
                            .foregroundColor(.secondary.opacity(0.5))
                        Rectangle()
                            .foregroundColor(.secondary)
                            .frame(width: geometry.size.width * CGFloat(min(1.0, self.isDragging ? self.temporaryPercentage : self.percentage)))
                    }.frame(height: 4).cornerRadius(12)
                    if isHover || isDragging {
                        Rectangle()
                            .foregroundColor(.black)
                            .blendMode(.destinationOut)
                            .frame(width: 6, height: 10)
                            .offset(x: geometry.size.width * CGFloat(min(1.0, self.isDragging ? self.temporaryPercentage : self.percentage)) - 3)
                    }
                    Rectangle()
                        .cornerRadius(12)
                        .foregroundColor(.primary)
                        .opacity(isHover || isDragging ? 1.0 : 0.00001)
                        .frame(width: 4, height: 12)
                        .offset(x: geometry.size.width * CGFloat(min(1.0, self.isDragging ? self.temporaryPercentage : self.percentage)) - 2)
                }.onHover { hovering in isHover = hovering }
                    .compositingGroup()
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            // Update temporary percentage during dragging
                            self.temporaryPercentage = min(max(0, Double(value.location.x / geometry.size.width)), 1)
                            self.isDragging = true // Indicate dragging
                            self.onEditingChanged(true) // Notify that editing started
                        }
                        .onEnded { value in
                            // Update the bound percentage value when dragging ends
                            self.percentage = self.temporaryPercentage
                            self.isDragging = false // Indicate dragging ended
                            self.onEditingChanged(false) // Notify that editing ended
                        }
                    )
            }
        }
    }
}

struct qmaPackageHandle {
    struct Info: Codable {
        var format: String
        var encoder: String
        var exportMP3: Bool
        var sysVol: Float
        var micVol: Float
    }

    static func loadInfo(from url: URL) throws -> Info {
        let infoURL = url.appendingPathComponent("info.json")
        let infoData = try Data(contentsOf: infoURL)
        let info = try JSONDecoder().decode(Info.self, from: infoData)
        let sysURL = url.appendingPathComponent("sys.\(info.format)")
        let micURL = url.appendingPathComponent("mic.\(info.format)")
        guard fd.fileExists(atPath: sysURL.path), fd.fileExists(atPath: micURL.path) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return info
    }

    static func saveInfo(_ info: Info, to url: URL) throws {
        let infoURL = url.appendingPathComponent("info.json")
        let data = try JSONEncoder().encode(info)
        try data.write(to: infoURL, options: .atomic)
    }
}

class AudioPlayerManager: ObservableObject {
    @Published var progress: Double = 0.0
    @Published var isPlaying: Bool = false
    @Published var shouldPlay: Bool = false
    @Published var exporting: Bool = false
    @Published var audioLength: TimeInterval = 0
    @Published var loadError: String? = nil
    @Published var sysVol: Float = 1.0 {
        didSet {
            updateSysVol()
        }
    }
    @Published var micVol: Float = 1.0 {
        didSet {
            updateMicVol()
        }
    }
    
    private var engine = AVAudioEngine()
    private var playerNode1 = AVAudioPlayerNode()
    private var playerNode2 = AVAudioPlayerNode()
    private var mixerNode = AVAudioMixerNode()
    private var timer: Timer?
    /// 当前已调度片段在文件中的起始时间（秒）
    private var lastStartTime: Double = 0
    /// 播放节点上是否已有调度好的音频（暂停后继续播放时不应重复调度）
    private var isScheduled = false
    private var audioFile1: AVAudioFile?
    private var audioFile2: AVAudioFile?
    private var isSeeking = false
    private var exportMP3 = false
    private var pendingPanelExportMP3 = false
    private var fileFormat = "m4a"
    private var fileEncoder = "aac"
    private var packageURL: URL?
    private var seekTime: Double = 0
    private var playbackGeneration = 0
    private let cancelLock = NSLock()
    private var _exportCancelled = false
    private var _mp3ExportTask: Task<Void, Never>?
    private var exportCancelled: Bool {
        get { cancelLock.lock(); defer { cancelLock.unlock() }; return _exportCancelled }
        set { cancelLock.lock(); defer { cancelLock.unlock() }; _exportCancelled = newValue }
    }
    private func clearMP3ExportTask() {
        cancelLock.lock()
        _mp3ExportTask = nil
        cancelLock.unlock()
    }
    private let exportQueue = DispatchQueue(label: "com.33to9.TinyRecorder.qmaexport")
    /// Created on demand in showSavePanel(). Never create it in init(): this object is built by
    /// @StateObject during a SwiftUI view update, and NSSavePanel's init runs layout through its
    /// remote view bridge, which aborts in AttributeGraph on newer macOS (issue #6).
    private var panel: NSSavePanel?
    
    init() {
        setupAudioEngine(startEngine: false)
    }

    deinit {
        timer?.invalidate()
        engine.stop()
    }
    
    private func setupAudioEngine(startEngine: Bool = true) {
        // 导出后会再次调用本方法，节点已挂载时不能重复 attach
        if playerNode1.engine == nil { engine.attach(playerNode1) }
        if playerNode2.engine == nil { engine.attach(playerNode2) }
        if mixerNode.engine == nil { engine.attach(mixerNode) }
        
        let mixerFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48000, channels: 2, interleaved: false)!
        // Connect each player node using its own file's processing format so microphones
        // recorded at non-48 kHz rates (e.g. 44.1 kHz USB or 16 kHz Bluetooth) are resampled
        // cleanly by AVAudioMixerNode instead of crashing or shifting pitch.
        let format1 = audioFile1?.processingFormat ?? mixerFormat
        let format2 = audioFile2?.processingFormat ?? mixerFormat
        engine.connect(playerNode1, to: mixerNode, format: format1)
        engine.connect(playerNode2, to: mixerNode, format: format2)
        engine.connect(mixerNode, to: engine.mainMixerNode, format: mixerFormat)
        
        guard startEngine else { return }
        do {
            try engine.start()
        } catch {
            print("Audio engine start error: \(error)")
        }
    }
    
    func loadAudioFiles(format: String, package: URL, encoder: String, saveMP3: Bool) {
        do {
            loadError = nil
            fileFormat = format
            fileEncoder = encoder
            exportMP3 = saveMP3
            packageURL = package
            audioFile1 = try AVAudioFile(forReading: package.appendingPathComponent("sys.\(format)"))
            audioFile2 = try AVAudioFile(forReading: package.appendingPathComponent("mic.\(format)"))
            
            let rate1 = audioFile1?.processingFormat.sampleRate ?? 0
            let rate2 = audioFile2?.processingFormat.sampleRate ?? 0
            let dur1 = rate1 > 0 ? Double(audioFile1?.length ?? 0) / rate1 : 0
            let dur2 = rate2 > 0 ? Double(audioFile2?.length ?? 0) / rate2 : 0
            audioLength = max(dur1, dur2)
            
            engine.stop()
            setupAudioEngine(startEngine: false)
            updateSysVol()
            updateMicVol()
        } catch {
            print("Error loading audio data: \(error)")
            loadError = error.localizedDescription
        }
    }
    
    @discardableResult
    private func ensureEngineRunning() -> Bool {
        if engine.isRunning { return true }
        do {
            try engine.start()
            return engine.isRunning
        } catch {
            print("Audio engine start error: \(error)")
            return false
        }
    }

    func play() {
        guard let audioFile1 = audioFile1, let audioFile2 = audioFile2 else { return }
        guard ensureEngineRunning() else { return }
        if !isScheduled {
            // 只有在停止/播放结束后才重新调度整段文件；暂停后继续播放直接 play()
            playerNode1.scheduleFile(audioFile1, at: nil, completionHandler: nil)
            playerNode2.scheduleFile(audioFile2, at: nil, completionHandler: nil)
            lastStartTime = 0
            isScheduled = true
        }
        playbackGeneration += 1
        playerNode1.play()
        playerNode2.play()
        stopProgressTimer()
        startProgressTimer()
        isPlaying = true
    }
    
    func pause() {
        playerNode1.pause()
        playerNode2.pause()
        if engine.isRunning { engine.pause() }
        stopProgressTimer()
        isPlaying = false
    }
    
    func stop() {
        playbackGeneration += 1
        playerNode1.stop()
        playerNode2.stop()
        if engine.isRunning { engine.stop() }
        stopProgressTimer()
        lastStartTime = 0
        isScheduled = false
        progress = 0.0
        isPlaying = false
    }
    
    func seek(to time: Double) {
        guard let audioFile1 = audioFile1, let audioFile2 = audioFile2 else { return }
        playerNode1.stop()
        playerNode2.stop()
        stopProgressTimer()
        
        seekTime = max(0, time)
        isSeeking = true
        isScheduled = false
        
        // 两个文件的采样率/长度可能不同，分别计算
        let rate1 = audioFile1.processingFormat.sampleRate
        let rate2 = audioFile2.processingFormat.sampleRate
        let startFrame1 = rate1 > 0 ? AVAudioFramePosition(seekTime * rate1) : audioFile1.length
        let startFrame2 = rate2 > 0 ? AVAudioFramePosition(seekTime * rate2) : audioFile2.length
        let remaining1 = audioFile1.length - startFrame1
        let remaining2 = audioFile2.length - startFrame2
        let maxCount = AVAudioFramePosition(AVAudioFrameCount.max)
        
        if remaining1 > 0 || remaining2 > 0 {
            lastStartTime = seekTime
            if remaining1 > 0 {
                playerNode1.scheduleSegment(audioFile1, startingFrame: startFrame1, frameCount: AVAudioFrameCount(min(remaining1, maxCount)), at: nil, completionHandler: nil)
            }
            if remaining2 > 0 {
                playerNode2.scheduleSegment(audioFile2, startingFrame: startFrame2, frameCount: AVAudioFrameCount(min(remaining2, maxCount)), at: nil, completionHandler: nil)
            }
            isScheduled = true
            progress = audioLength > 0 ? min(1.0, seekTime / audioLength) : 0
            if isPlaying || shouldPlay {
                guard ensureEngineRunning() else {
                    isPlaying = false
                    return
                }
                playbackGeneration += 1
                if remaining1 > 0 { playerNode1.play() }
                if remaining2 > 0 { playerNode2.play() }
                startProgressTimer()
                isPlaying = true
            }
        } else {
            stop()
        }
    }
    
    private func startProgressTimer() {
        let gen = playbackGeneration
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self = self, self.playbackGeneration == gen else { return }
            let activeNode: AVAudioPlayerNode = self.playerNode1.isPlaying ? self.playerNode1 : self.playerNode2
            if let lastRenderTime = activeNode.lastRenderTime,
               let playerTime = activeNode.playerTime(forNodeTime: lastRenderTime),
               playerTime.sampleRate > 0 {
                let currentTime = self.lastStartTime + Double(playerTime.sampleTime) / playerTime.sampleRate
                self.progress = self.audioLength > 0 ? min(1.0, max(0.0, currentTime / self.audioLength)) : 0
                if currentTime >= self.audioLength {
                    self.stopProgressTimer()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                        guard let self, self.playbackGeneration == gen else { return }
                        self.stop()
                    }
                }
            }
        }
    }
    
    private func stopProgressTimer() {
        timer?.invalidate()
        timer = nil
    }
    
    func getPlayerDuration() -> TimeInterval {
        return audioLength
    }
    
    func reset() {
        cancelLock.lock()
        _exportCancelled = true
        let task = _mp3ExportTask
        _mp3ExportTask = nil
        cancelLock.unlock()
        task?.cancel()
        stop()
        exportQueue.async { [weak self] in
            guard let self else { return }
            self.playerNode1.reset()
            self.playerNode2.reset()
            self.engine.stop()
            self.audioFile1 = nil
            self.audioFile2 = nil
        }
    }
    
    func export() {
        guard let packageURL = packageURL else { return }
        stop()
        let format = exportMP3 ? "mp3" : self.fileFormat
        showSavePanel(defaultFileName: "\(packageURL.deletingPathExtension().appendingPathExtension(format).lastPathComponent)", exportMP3: exportMP3) { url, saveAsMP3 in
            if let url = url { self.saveFile(url, saveAsMP3: saveAsMP3) }
        }
    }

    /// Moves `sourceURL` into `destinationURL` atomically without destroying an existing file
    /// at `destinationURL` if rendering or cross-volume copying fails.
    private static func installExportedFile(from sourceURL: URL, to destinationURL: URL) throws {
        let destDir = destinationURL.deletingLastPathComponent()
        if fd.fileExists(atPath: destinationURL.path) {
            do {
                _ = try fd.replaceItemAt(destinationURL, withItemAt: sourceURL)
                return
            } catch {
                let staged = destDir.appendingPathComponent(".\(destinationURL.lastPathComponent).\(UUID().uuidString).tmp")
                defer { try? fd.removeItem(at: staged) }
                try fd.copyItem(at: sourceURL, to: staged)
                _ = try fd.replaceItemAt(destinationURL, withItemAt: staged)
                try? fd.removeItem(at: sourceURL)
                return
            }
        }
        do {
            try fd.moveItem(at: sourceURL, to: destinationURL)
        } catch {
            let staged = destDir.appendingPathComponent(".\(destinationURL.lastPathComponent).\(UUID().uuidString).tmp")
            defer { try? fd.removeItem(at: staged) }
            try fd.copyItem(at: sourceURL, to: staged)
            try fd.moveItem(at: staged, to: destinationURL)
            try? fd.removeItem(at: sourceURL)
        }
    }
    
    func saveFile(_ url: URL, saveAsMP3: Bool = false, quiet: Bool = false, notifyOnCompletion: Bool = true, completion: ((URL?, Error?) -> Void)? = nil) {
        let finalURL: URL
        if saveAsMP3 {
            let base = url.pathExtension.lowercased() == "mp3" ? url.deletingPathExtension() : url
            finalURL = base.appendingPathExtension("mp3")
        } else {
            finalURL = url.pathExtension.isEmpty ? url.appendingPathExtension(self.fileFormat) : url
        }
        // Always render to a unique temporary file first so cancelling or failing never
        // truncates or deletes a pre-existing file chosen in NSSavePanel.
        let renderURL = fd.temporaryDirectory.appendingPathComponent("tinyrecorder-qma-\(UUID().uuidString).\(self.fileFormat)")
        let restoreRealtimeEngine = (completion == nil)
        let trackFinalization = (completion == nil)
        if trackFinalization {
            SCContext.beginFinalization()
        }
        final class FinalizationGate: @unchecked Sendable {
            private let lock = NSLock()
            private let enabled: Bool
            private var ended = false
            init(enabled: Bool) { self.enabled = enabled }
            func endOnce() {
                guard enabled else { return }
                lock.lock()
                let shouldEnd = !ended
                ended = true
                lock.unlock()
                if shouldEnd { SCContext.endFinalization() }
            }
        }
        let finalizationGate = FinalizationGate(enabled: trackFinalization)
        let finishFinalizationOnce: @Sendable () -> Void = { finalizationGate.endOnce() }
        exportCancelled = false
        DispatchQueue.main.async { self.exporting = true }
        
        exportQueue.async {
            do {
                guard let audioFile1 = self.audioFile1, let audioFile2 = self.audioFile2 else {
                    throw NSError(domain: "QmaExportError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Audio files are not loaded.".local])
                }
                let audioSettings = SCContext.updateAudioSettings(format: self.fileEncoder)
                let outputFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48000, channels: 2, interleaved: false)!
                let rate1 = audioFile1.processingFormat.sampleRate
                let rate2 = audioFile2.processingFormat.sampleRate
                let dur1 = rate1 > 0 ? Double(audioFile1.length) / rate1 : 0
                let dur2 = rate2 > 0 ? Double(audioFile2.length) / rate2 : 0
                let totalFrames = AVAudioFramePosition(ceil(max(dur1, dur2) * outputFormat.sampleRate))

                // Inner scope ensures `outputFile` is deallocated and flushed to disk
                // before moving into place or running MP3 conversion.
                do {
                    let outputFile = try AVAudioFile(forWriting: renderURL, settings: audioSettings, commonFormat: .pcmFormatFloat32, interleaved: false)
                    self.engine.stop()
                    self.setupAudioEngine(startEngine: false)
                    try self.engine.enableManualRenderingMode(.offline, format: outputFormat, maximumFrameCount: 4096)
                    try self.engine.start()
                    
                    self.playerNode1.scheduleFile(audioFile1, at: nil, completionHandler: nil)
                    self.playerNode2.scheduleFile(audioFile2, at: nil, completionHandler: nil)
                    self.playerNode1.play()
                    self.playerNode2.play()
                    
                    guard let buffer = AVAudioPCMBuffer(pcmFormat: self.engine.manualRenderingFormat, frameCapacity: self.engine.manualRenderingMaximumFrameCount) else {
                        throw NSError(domain: "QmaExportError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unable to create the render buffer.".local])
                    }
                    
                    while self.engine.manualRenderingSampleTime < totalFrames {
                        if self.exportCancelled {
                            throw CancellationError()
                        }
                        let framesToRender = min(UInt32(buffer.frameCapacity), UInt32(totalFrames - self.engine.manualRenderingSampleTime))
                        let status = try self.engine.renderOffline(framesToRender, to: buffer)
                        if status == .success {
                            try outputFile.write(from: buffer)
                        } else {
                            // 离线渲染无法继续：直接报错退出循环，避免死循环
                            let msg = String(format: "Offline rendering failed (status %d).".local, Int32(status.rawValue))
                            throw NSError(domain: "QmaExportError", code: status.rawValue, userInfo: [NSLocalizedDescriptionKey: msg])
                        }
                    }
                }
                if self.exportCancelled {
                    throw CancellationError()
                }
                
                self.restoreEngineAfterExport(startRealtime: restoreRealtimeEngine)
                
                if saveAsMP3 {
                    let tempMP3URL = fd.temporaryDirectory.appendingPathComponent("tinyrecorder-qma-\(UUID().uuidString).mp3")
                    let task = Task { [weak self] in
                        defer {
                            try? fd.removeItem(at: renderURL)
                            try? fd.removeItem(at: tempMP3URL)
                            if let self {
                                self.clearMP3ExportTask()
                                DispatchQueue.main.async { self.exporting = false }
                            }
                            finishFinalizationOnce()
                        }
                        do {
                            try await SCContext.m4a2mp3(inputUrl: renderURL, outputUrl: tempMP3URL)
                            if Task.isCancelled || self?.exportCancelled == true {
                                DispatchQueue.main.async { completion?(nil, nil) }
                                return
                            }
                            try Self.installExportedFile(from: tempMP3URL, to: finalURL)
                            if completion == nil {
                                SCContext.copyRecordingToClipboard(finalURL)
                            }
                            if !quiet && notifyOnCompletion {
                                SCContext.showNotification(
                                    title: "Export Completed".local,
                                    body: String(format: "File saved to: %@".local, finalURL.path),
                                    id: "quickrecorder.completed.\(UUID().uuidString)"
                                )
                            }
                            DispatchQueue.main.async { completion?(finalURL, nil) }
                        } catch is CancellationError {
                            DispatchQueue.main.async { completion?(nil, nil) }
                        } catch {
                            if self?.exportCancelled == true {
                                DispatchQueue.main.async { completion?(nil, nil) }
                                return
                            }
                            if notifyOnCompletion {
                                SCContext.showNotification(title: "Failed to save file".local, body: "\(error.localizedDescription)", id: "quickrecorder.error.\(UUID().uuidString)")
                            }
                            DispatchQueue.main.async { completion?(nil, error) }
                        }
                    }
                    self.cancelLock.lock()
                    self._mp3ExportTask = task
                    let cancelledAlready = self._exportCancelled
                    self.cancelLock.unlock()
                    if cancelledAlready { task.cancel() }
                } else {
                    try Self.installExportedFile(from: renderURL, to: finalURL)
                    DispatchQueue.main.async { self.exporting = false }
                    if completion == nil {
                        SCContext.copyRecordingToClipboard(finalURL)
                    }
                    if !quiet && notifyOnCompletion {
                        SCContext.showNotification(
                            title: "Export Completed".local,
                            body: String(format: "File saved to: %@".local, finalURL.path),
                            id: "quickrecorder.completed.\(UUID().uuidString)"
                        )
                    }
                    finishFinalizationOnce()
                    DispatchQueue.main.async { completion?(finalURL, nil) }
                }
            } catch is CancellationError {
                try? fd.removeItem(at: renderURL)
                self.restoreEngineAfterExport(startRealtime: false)
                finishFinalizationOnce()
                DispatchQueue.main.async {
                    self.exporting = false
                    completion?(nil, nil)
                }
            } catch {
                try? fd.removeItem(at: renderURL)
                self.restoreEngineAfterExport(startRealtime: restoreRealtimeEngine)
                finishFinalizationOnce()
                DispatchQueue.main.async { self.exporting = false }
                if notifyOnCompletion {
                    SCContext.showNotification(title: "Failed to save file".local, body: "\(error.localizedDescription)", id: "quickrecorder.error.\(UUID().uuidString)")
                }
                DispatchQueue.main.async { completion?(nil, error) }
            }
        }
    }
    
    /// 导出结束（成功或失败）后恢复为实时播放模式
    private func restoreEngineAfterExport(startRealtime: Bool = true) {
        playerNode1.stop()
        playerNode2.stop()
        if engine.isInManualRenderingMode { engine.disableManualRenderingMode() }
        engine.stop()
        if startRealtime {
            setupAudioEngine(startEngine: false)
        } else {
            audioFile1 = nil
            audioFile2 = nil
        }
        DispatchQueue.main.async { self.isScheduled = false }
    }
    
    private func updateSysVol() {
        playerNode1.volume = sysVol
    }
    
    private func updateMicVol() {
        playerNode2.volume = micVol
    }
    
    private static let knownAudioExtensions: Set<String> = ["m4a", "mp3", "flac", "caf", "ogg"]

    private func allowedContentType(exportAsMP3: Bool) -> UTType {
        if exportAsMP3 { return .mp3 }
        switch fileFormat.lowercased() {
        case "m4a": return .mpeg4Audio
        default: return UTType(filenameExtension: fileFormat) ?? .audio
        }
    }

    private func showSavePanel(defaultFileName: String, exportMP3: Bool, completion: @escaping (URL?, Bool) -> Void) {
        // ARC 已持有 panel；设为 true 会在 close() 时被 AppKit 再释放一次（勾选“导出为 MP3”时崩溃）
        let panel = NSSavePanel()
        self.panel = panel
        self.pendingPanelExportMP3 = exportMP3
        panel.isReleasedWhenClosed = false
        panel.directoryURL = packageURL?.deletingLastPathComponent()
        panel.nameFieldStringValue = defaultFileName
        panel.allowedContentTypes = [allowedContentType(exportAsMP3: exportMP3)]
        panel.allowsOtherFileTypes = false
        panel.canCreateDirectories = true
        panel.title = "Export Recording".local
        
        let checkBox = NSButton(checkboxWithTitle: "Export as MP3".local, target: self, action: #selector(checkBoxToggled(_:)))
        checkBox.state = exportMP3 ? .on : .off
        
        let accessoryView = NSView(frame: NSRect(x: 0, y: 0, width: checkBox.frame.width, height: checkBox.frame.height))
        accessoryView.addSubview(checkBox)
        
        panel.accessoryView = accessoryView
        
        panel.begin { [weak self] response in
            self?.panel = nil
            if response == .OK {
                let exportAsMP3 = (checkBox.state == .on)
                self?.exportMP3 = exportAsMP3
                completion(panel.url, exportAsMP3)
            } else {
                completion(nil, false)
            }
        }
    }
    
    @objc private func checkBoxToggled(_ sender: NSButton) {
        pendingPanelExportMP3 = (sender.state == .on)
        guard let panel else { return }
        let ext = pendingPanelExportMP3 ? "mp3" : fileFormat
        panel.allowedContentTypes = [allowedContentType(exportAsMP3: pendingPanelExportMP3)]
        let current = panel.nameFieldStringValue
        let currentExt = (current as NSString).pathExtension.lowercased()
        let base = Self.knownAudioExtensions.contains(currentExt) ? (current as NSString).deletingPathExtension : current
        if !base.isEmpty {
            panel.nameFieldStringValue = "\(base).\(ext)"
        }
    }
}

extension UTType {
    static let qma = UTType(exportedAs: "com.33to9.TinyRecorder.qma")
}

/// Formats seconds as HH:MM:SS (minutes wrap at 60, so 75 min shows 01:15:00).
fileprivate func hms(_ seconds: Int) -> String {
    let s = max(0, seconds)
    return String(format: "%.2d:%.2d:%.2d", s / 3600, (s / 60) % 60, s % 60)
}
