//
//  ScreenSelector.swift
//  TinyRecorder
//
//  Created by apple on 2024/4/18.
//

import SwiftUI
import ScreenCaptureKit

struct ScreenSelector: View {
    @Environment(\.colorScheme) var colorScheme
    @StateObject var viewModel = ScreenSelectorViewModel()
    
    @State private var selectedDisplayID: CGDirectDisplayID?
    @State private var isPopoverShowing = false
    @State private var autoStop = 0
    var appDelegate = AppDelegate.shared

    private var selectedScreen: SCDisplay? {
        guard let id = selectedDisplayID else { return nil }
        return viewModel.screenThumbnails.first(where: { $0.screen.displayID == id })?.screen
    }
    
    var body: some View {
        ZStack {
            VStack(spacing: 15) {
                Text("Please select the screen to record")
                Group {
                    switch viewModel.phase {
                    case .loading:
                        VStack(spacing: 10) {
                            ProgressView()
                            Text("Loading screens…")
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    case .needsPermission:
                        VStack(spacing: 12) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 32))
                                .foregroundStyle(.secondary)
                            Text("Screen recording permission is required.")
                                .foregroundStyle(.secondary)
                            Button("Open Settings") {
                                closeAllWindow()
                                AppDelegate.shared.showScreenPermissionGuide()
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    case .failed(let message):
                        VStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle")
                                .font(.system(size: 32))
                                .foregroundStyle(.secondary)
                            Text(verbatim: message)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 40)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    case .ready:
                        if viewModel.screenThumbnails.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "display")
                                    .font(.system(size: 32))
                                    .foregroundStyle(.secondary)
                                Text("No displays found.")
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            let count = viewModel.screenThumbnails.count
                            ScrollView(.vertical) {
                                VStack(spacing: 14){
                                    ForEach(0..<((count + 1) / 2), id: \.self) { rowIndex in
                                        HStack(spacing: 30) {
                                            ForEach(0..<2, id: \.self) { columnIndex in
                                                let index = 2 * rowIndex + columnIndex
                                                if index <= viewModel.screenThumbnails.count - 1 {
                                                    let item = viewModel.screenThumbnails[index]
                                                    let isSelected = selectedDisplayID == item.screen.displayID
                                                    Button(action: {
                                                        selectedDisplayID = item.screen.displayID
                                                        Analytics.pickerTargetSelected("screen")
                                                    }, label: {
                                                        ZStack {
                                                            VStack(spacing: 4) {
                                                                ZStack{
                                                                    if colorScheme == .light {
                                                                        Image(nsImage: item.image)
                                                                            .resizable()
                                                                            .aspectRatio(contentMode: .fit)
                                                                            .colorMultiply(.black)
                                                                            .blur(radius: 0.5)
                                                                            .opacity(1)
                                                                    } else {
                                                                        Image(nsImage: item.image)
                                                                            .resizable()
                                                                            .aspectRatio(contentMode: .fit)
                                                                            .colorMultiply(.black)
                                                                            .colorInvert()
                                                                            .blur(radius: 0.5)
                                                                            .opacity(1)
                                                                    }
                                                                    Image(nsImage: item.image)
                                                                        .resizable()
                                                                        .aspectRatio(contentMode: .fit)
                                                                }.frame(width: count == 1 ? 672 : 320, height: count == 1 ? 378 : 180, alignment: .center)
                                                                let screenName = NSScreen.screens.first(where: { $0.displayID == item.screen.displayID })?.localizedName ?? "Display ".local + "\(item.screen.displayID)"
                                                                Text(verbatim: screenName)
                                                                    .foregroundStyle(.secondary)
                                                                    .lineLimit(1)
                                                                    .truncationMode(.tail)
                                                                    .offset(y:count == 1 ? 5 : 2)
                                                            }
                                                            .padding(count == 1 ? 19 : 10)
                                                            .background(
                                                                Rectangle()
                                                                    .foregroundStyle(.blue)
                                                                    .cornerRadius(5)
                                                                    .opacity(isSelected ? 0.2 : 0.0)
                                                            )
                                                            Group {
                                                                Image(systemName: "circle.fill")
                                                                    .font(.system(size: count == 1 ? 62 : 31))
                                                                    .foregroundStyle(.white)
                                                                    .opacity(isSelected ? 1.0 : 0.0)
                                                                Image(systemName: "checkmark.circle.fill")
                                                                    .font(.system(size: count == 1 ? 54 : 27))
                                                                    .foregroundStyle(.green)
                                                                    .opacity(isSelected ? 1.0 : 0.0)
                                                            }.offset(x: count == 1 ? 270 : 120, y: count == 1 ? 130 : 50)
                                                        }
                                                    }).buttonStyle(.plain)
                                                }
                                            }
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.leading, 35)
                                    }
                                }
                            }
                        }
                    }
                }
                .frame(height: 445)
                
                HStack(spacing: 4) {
                    Button(action: {
                        viewModel.setupStreams()
                    }, label: {
                        VStack{
                            Image(systemName: "arrow.clockwise.circle.fill")
                                .font(.system(size: 36))
                                .foregroundStyle(.blue)
                            Text("Refresh")
                                .foregroundStyle(.secondary)
                                .font(.system(size: 12))
                        }
                        
                    }).buttonStyle(.plain)
                    Spacer()
                    OptionsView(isSystemWideAudio: true).padding(.leading, 18)
                    Spacer()
                    Button(action: {
                        isPopoverShowing = true
                    }, label: {
                        HStack(spacing: 2) {
                            Image(systemName: "timer")
                                .font(.system(size: 11, weight: .bold))
                            if autoStop > 0 {
                                Text(verbatim: "\(autoStop)m")
                                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            }
                        }
                        .foregroundStyle(autoStop > 0 ? .orange : .blue)
                    })
                    .buttonStyle(.plain)
                    .help("Auto Stop Timer".local)
                    .accessibilityLabel(Text("Auto Stop Timer".local))
                    .padding(.top, 42.5)
                    .popover(isPresented: $isPopoverShowing, arrowEdge: .bottom, content: {
                        HStack {
                            Text(" Stop after".local)
                            TextField("", value: $autoStop, formatter: NumberFormatter())
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                                .onChange(of: autoStop) { newValue in
                                    let clamped = min(max(newValue, 0), 1440)
                                    if clamped != newValue { autoStop = clamped }
                                }
                            Stepper("", value: $autoStop, in: 0...1440)
                                .padding(.leading, -10)
                            Text("minutes ".local)
                        }
                        .fixedSize()
                        .padding()
                    })
                    Button(action: {
                        startRecording()
                    }, label: {
                        VStack{
                            Image(systemName: "record.circle.fill")
                                .font(.system(size: 36))
                                .foregroundStyle(.red)
                            Text("Start")
                                .foregroundStyle(.secondary)
                                .font(.system(size: 12))
                        }
                    })
                    .buttonStyle(.plain)
                    .disabled(selectedScreen == nil)
                }.padding(.horizontal, 24)
                Spacer()
            }
            .padding(.top, -5)
        }.frame(width: 780, height:555)
        .onAppear {
            if viewModel.phase == .ready { restoreInitialSelection() }
        }
        .onChange(of: viewModel.phase) { phase in
            if phase == .ready { restoreInitialSelection() }
        }
        .onDisappear { viewModel.invalidate() }
    }

    private func restoreInitialSelection() {
        let screens = viewModel.screenThumbnails
        guard !screens.isEmpty else {
            selectedDisplayID = nil
            return
        }
        if let current = selectedDisplayID,
           screens.contains(where: { $0.screen.displayID == current }) {
            return
        }
        let saved = ud.integer(forKey: lastDisplayIDKey)
        if saved != 0,
           let matched = screens.first(where: { Int($0.screen.displayID) == saved }) {
            selectedDisplayID = matched.screen.displayID
            return
        }
        selectedDisplayID = screens.count == 1 ? screens[0].screen.displayID : nil
    }
    
    func startRecording() {
        // Before closing the picker, so its session ends as started rather than closed
        Analytics.recordingRequested(.screen, picker: "screen")
        viewModel.invalidate()
        closeAllWindow()
        if let screen = selectedScreen {
            ud.set(Int(screen.displayID), forKey: lastDisplayIDKey)
            appDelegate.createCountdownPanel(screen: screen) {
                SCContext.autoStop = autoStop
                appDelegate.prepRecord(type: "display", screens: screen, windows: nil, applications: nil)
            }
        } else {
            Analytics.startFailed(step: "content", type: .screen, reason: "targetUnavailable")
        }
    }
}

class ScreenSelectorViewModel: NSObject, ObservableObject, SCStreamDelegate, SCStreamOutput {
    @Published var phase: PickerLoadPhase = .loading
    @Published var screenThumbnails = [ScreenThumbnail]()
    // All of the state below is only touched on the main queue (stream output is
    // delivered on .main and setup runs on the main actor).
    private var allScreens = [SCDisplay]()
    private var streams = [SCStream]()
    private var streamScreens = [ObjectIdentifier: CGDirectDisplayID]()
    private var setupGeneration = 0
    private var isInvalidated = false
    
    override init() {
        super.init()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self, !self.isInvalidated else { return }
            self.setupStreams()
        }
    }

    deinit {
        for stream in streams {
            try? stream.removeStreamOutput(self, type: .screen)
            stream.stopCapture()
        }
    }
    
    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        if CMSampleBufferGetImageBuffer(sampleBuffer) == nil { return }
        let key = ObjectIdentifier(stream)
        guard let displayID = streamScreens[key] else { return }
        // Only the first frame is needed.
        streamScreens[key] = nil
        if let nsImage = sampleBuffer.nsImage,
           let idx = screenThumbnails.firstIndex(where: { $0.screen.displayID == displayID }) {
            screenThumbnails[idx].image = nsImage
        }
        try? stream.removeStreamOutput(self, type: .screen)
        stream.stopCapture()
        streams.removeAll { ObjectIdentifier($0) == key }
    }

    /// Permanently tears down streams when the picker closes so a pending delayed setup cannot restart them.
    func invalidate() {
        isInvalidated = true
        stopAllStreams()
    }
    
    /// Stops and forgets all thumbnail streams (main queue only).
    func stopAllStreams() {
        setupGeneration += 1
        for stream in streams {
            try? stream.removeStreamOutput(self, type: .screen)
            stream.stopCapture()
        }
        streams.removeAll()
        streamScreens.removeAll()
    }

    func setupStreams() {
        guard !isInvalidated else { return }
        stopAllStreams()
        let generation = setupGeneration
        screenThumbnails.removeAll()
        guard CGPreflightScreenCaptureAccess() else {
            phase = .needsPermission
            return
        }
        phase = .loading
        SCContext.refreshAvailableContent { ok in
            Task { @MainActor in
                guard generation == self.setupGeneration else { return }
                if !ok {
                    if !CGPreflightScreenCaptureAccess() {
                        self.phase = .needsPermission
                    } else {
                        self.phase = .failed(SCContext.lastContentError?.localizedDescription ?? "Unknown Error".local)
                    }
                    return
                }
                guard let screens = SCContext.availableContent?.displays else {
                    self.phase = .ready
                    return
                }
                self.allScreens = screens
                // List all displays immediately using their wallpaper/placeholder so the
                // picker is usable right away while live thumbnails load.
                self.screenThumbnails = screens.map {
                    ScreenThumbnail(image: SCContext.getWallpaper($0) ?? NSImage.unknowScreen, screen: $0)
                }
                self.phase = .ready

                let qrSelf = SCContext.getSelf()
                for screen in screens {
                    let contentFilter = SCContentFilter(display: screen, excludingApplications: qrSelf != nil ? [qrSelf!] : [], exceptingWindows: [])
                    let streamConfiguration = SCStreamConfiguration()
                    streamConfiguration.width = Int(screen.frame.width)
                    streamConfiguration.height = Int(screen.frame.height)
                    streamConfiguration.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(1))
                    streamConfiguration.pixelFormat = kCVPixelFormatType_32BGRA
                    if #available(macOS 13, *) { streamConfiguration.capturesAudio = false }
                    streamConfiguration.showsCursor = false
                    streamConfiguration.queueDepth = 3
                    let stream = SCStream(filter: contentFilter, configuration: streamConfiguration, delegate: self)
                    do {
                        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main)
                    } catch {
                        print("Get screenshot error：\(error)")
                        continue
                    }
                    // Register before starting so the first frame can't be missed.
                    self.streams.append(stream)
                    self.streamScreens[ObjectIdentifier(stream)] = screen.displayID
                    do {
                        try await stream.startCapture()
                    } catch {
                        // One failing display must not abort the others; keep its wallpaper.
                        print("Get screenshot error：\(error)")
                        self.streamScreens[ObjectIdentifier(stream)] = nil
                    }
                    // A newer refresh started meanwhile: abandon this one.
                    if generation != self.setupGeneration {
                        try? await stream.stopCapture()
                        return
                    }
                }
            }
        }
    }
}

struct ScreenThumbnail {
    var image: NSImage
    let screen: SCDisplay
}
