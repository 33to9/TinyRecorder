//
//  WinSelector.swift
//  TinyRecorder
//
//  Created by apple on 2024/4/17.
//

import SwiftUI
import Foundation
import AVFoundation
import ScreenCaptureKit

enum PickerLoadPhase: Equatable {
    case loading
    case ready
    case needsPermission
    case failed(String)
}

struct WinSelector: View {
    @Environment(\.colorScheme) var colorScheme
    @StateObject var viewModel = WindowSelectorViewModel()
    @State private var selectedIDs = [CGWindowID]()
    @State private var display: SCDisplay?
    @State private var selectedTab = 0
    @State private var isPopoverShowing = false
    @State private var isPopoverShowing2 = false
    @State private var disableFilter = false
    @State private var donotCapture = false
    @State private var autoStop = 0
    var appDelegate = AppDelegate.shared

    private var sortedThumbnails: [(key: SCDisplay, value: [WindowThumbnail])] {
        viewModel.windowThumbnails.sorted(by: { $0.key.displayID < $1.key.displayID })
    }

    private var selectedDisplay: SCDisplay? {
        let all = sortedThumbnails
        guard !all.isEmpty else { return display }
        let idx = min(max(0, selectedTab), all.count - 1)
        return all[idx].key
    }

    private var selectedWindows: [SCWindow] {
        var byID = [CGWindowID: SCWindow]()
        for list in viewModel.windowThumbnails.values {
            for item in list where byID[item.window.windowID] == nil {
                byID[item.window.windowID] = item.window
            }
        }
        return selectedIDs.compactMap { byID[$0] }
    }
    
    var body: some View {
        ZStack {
            VStack(spacing: 15) {
                if #available(macOS 15, *) {
                    Text("Please select the window(s) to record").offset(y: 12)
                } else {
                    HStack {
                        Spacer()
                        Text("Please select the window(s) to record")
                        Spacer()
                        HoverButton(action: {
                            // 与工具栏按钮一致：录制所选窗口本身（mode 2 是录一块固定屏幕区域）
                            viewModel.invalidate()
                            WindowHighlighter.shared.registerMouseMonitor()
                        }, label: {
                            ZStack {
                                Color.white.opacity(0.0001)
                                Image("window.select")
                                    .resizable().scaledToFit()
                            }.frame(width: 20, height: 20)
                        })
                        .help("Select Window Directly")
                        .padding(.leading, -20)
                    }.padding(.horizontal, 10)
                }
                Group {
                    switch viewModel.phase {
                    case .loading:
                        VStack(spacing: 10) {
                            ProgressView()
                            Text("Loading windows…")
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
                                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                                    NSWorkspace.shared.open(url)
                                }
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
                        if viewModel.windowThumbnails.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "macwindow")
                                    .font(.system(size: 32))
                                    .foregroundStyle(.secondary)
                                Text("No recordable windows found.")
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            TabView(selection: $selectedTab) {
                                let allApps = sortedThumbnails
                                ForEach(allApps, id: \.key) { element in
                                    let (screen, thumbnails) = element
                                    let index = allApps.firstIndex(where: { $0.key.displayID == screen.displayID }) ?? 0
                                    ScrollView(.vertical) {
                                        VStack(spacing: 0) {
                                            ForEach(0..<((thumbnails.count + 3) / 4), id: \.self) { rowIndex in
                                                HStack(spacing: 16.5) {
                                                    ForEach(0..<4, id: \.self) { columnIndex in
                                                        let index = 4 * rowIndex + columnIndex
                                                        if index <= thumbnails.count - 1 {
                                                            let item = thumbnails[index]
                                                            let isSelected = selectedIDs.contains(item.window.windowID)
                                                            let appIcon = item.window.owningApplication.flatMap { SCContext.getAppIcon($0) } ?? NSImage.unknowScreen
                                                            let displayTitle = (item.window.title?.isEmpty == false ? item.window.title : nil)
                                                                ?? item.window.owningApplication?.applicationName
                                                                ?? ""
                                                            Button(action: {
                                                                let id = item.window.windowID
                                                                if !selectedIDs.contains(id) {
                                                                    selectedIDs.append(id)
                                                                    Analytics.pickerTargetSelected("window")
                                                                } else {
                                                                    selectedIDs.removeAll { $0 == id }
                                                                }
                                                            }, label: {
                                                                VStack(spacing: 1){
                                                                    ZStack{
                                                                        if colorScheme == .light {
                                                                            Image(nsImage: item.image)
                                                                                .resizable()
                                                                                .aspectRatio(contentMode: .fit)
                                                                                .colorMultiply(.black)
                                                                                .blur(radius: 0.5)
                                                                                .opacity(1)
                                                                                .frame(width: 160, height: 90, alignment: .center)
                                                                        } else {
                                                                            Image(nsImage: item.image)
                                                                                .resizable()
                                                                                .aspectRatio(contentMode: .fit)
                                                                                .colorMultiply(.black)
                                                                                .colorInvert()
                                                                                .blur(radius: 0.5)
                                                                                .opacity(1)
                                                                                .frame(width: 160, height: 90, alignment: .center)
                                                                        }
                                                                        Image(nsImage: item.image)
                                                                            .resizable()
                                                                            .aspectRatio(contentMode: .fit)
                                                                            .frame(width: 160, height: 90, alignment: .center)
                                                                        Image(systemName: "circle.fill")
                                                                            .font(.system(size: 31))
                                                                            .foregroundStyle(.white)
                                                                            .opacity(isSelected ? 1.0 : 0.0)
                                                                            .offset(x: 55, y: 25)
                                                                        Image(systemName: "checkmark.circle.fill")
                                                                            .font(.system(size: 27))
                                                                            .foregroundStyle(.green)
                                                                            .opacity(isSelected ? 1.0 : 0.0)
                                                                            .offset(x: 55, y: 25)
                                                                        Image(nsImage: appIcon)
                                                                            .resizable()
                                                                            .aspectRatio(contentMode: .fit)
                                                                            .frame(width: 40, height: 40, alignment: .center)
                                                                            .offset(y: 35)
                                                                    }
                                                                    .padding(5)
                                                                    .padding(.vertical, 5)
                                                                    .background(
                                                                        Rectangle()
                                                                            .foregroundStyle(.blue)
                                                                            .cornerRadius(5)
                                                                            .opacity(isSelected ? 0.2 : 0.0001)
                                                                    )
                                                                    Text(verbatim: displayTitle)
                                                                        .font(.system(size: 12))
                                                                        .foregroundStyle(.secondary)
                                                                        .lineLimit(1)
                                                                        .truncationMode(.tail)
                                                                        .frame(width: 160)
                                                                }
                                                            }).buttonStyle(.plain)
                                                        }
                                                    }
                                                }
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .padding(.leading, 12).padding(.top, 5)
                                            }
                                        }
                                    }
                                    .tag(index)
                                    .tabItem { Text(screen.nsScreen?.localizedName ?? ("Display ".local + "\(index)")) }
                                    .onAppear{ display = screen }
                                }
                            }
                            .onChange(of: selectedTab) { _ in selectedIDs.removeAll() }
                        }
                    }
                }
                .frame(height: 445)
                .padding(.horizontal, 10)
                .onReceive(viewModel.$isReady) { isReady in
                    if isReady {
                        let allApps = sortedThumbnails
                        if let s = NSApp.windows.first(where: { $0.title == "Window Selector".local && $0.isVisible })?.screen,
                           let index = allApps.firstIndex(where: { $0.key.displayID == s.displayID }) {
                            selectedTab = index
                            display = allApps[index].key
                        } else if let first = allApps.first {
                            selectedTab = 0
                            display = first.key
                        }
                    }
                }
                HStack(spacing: 4) {
                    Button(action: {
                        self.viewModel.setupStreams(filter: !disableFilter, capture: !donotCapture)
                        self.selectedIDs.removeAll()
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
                    Button(action: {
                        isPopoverShowing2 = true
                    }, label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.blue)
                    })
                    .buttonStyle(.plain)
                    .padding(.top, 42.5)
                    .popover(isPresented: $isPopoverShowing2, arrowEdge: .bottom, content: {
                        VStack(alignment: .leading) {
                            Toggle(isOn: $disableFilter) { Text("Show Windows with No Title") }
                                .toggleStyle(.checkbox)
                                .onChange(of: disableFilter) { _ in
                                    self.viewModel.setupStreams(filter: !disableFilter, capture: !donotCapture)
                                    self.selectedIDs.removeAll()
                                }
                            Toggle(isOn: $donotCapture) { Text("Don't Create Thumbnails") }
                                .toggleStyle(.checkbox)
                                .onChange(of: donotCapture) { _ in
                                    self.viewModel.setupStreams(filter: !disableFilter, capture: !donotCapture)
                                    self.selectedIDs.removeAll()
                                }
                        }
                        .fixedSize()
                        .padding()
                    })
                    Spacer()
                    OptionsView()
                    Spacer()
                    Button(action: {
                        isPopoverShowing = true
                    }, label: {
                        Image(systemName: "timer")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.blue)
                    })
                    .buttonStyle(.plain)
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
                    .disabled(selectedWindows.isEmpty)
                }.padding(.horizontal, 40)
                Spacer()
            }.padding(.top, -5)
        }
        .frame(width: 780, height:555)
        .onDisappear { viewModel.invalidate() }
        .modifier(MacOS15DirectSelectToolbar {
            viewModel.invalidate()
            WindowHighlighter.shared.registerMouseMonitor()
        })
    }
    
    func startRecording() {
        let windows = selectedWindows
        guard !windows.isEmpty, let targetDisplay = selectedDisplay else { return }
        // Before closing the picker, so its session ends as started rather than closed
        Analytics.recordingRequested(windows.count < 2 ? .window : .windows, picker: "window")
        viewModel.invalidate()
        closeAllWindow()
        appDelegate.createCountdownPanel(screen: targetDisplay) {
            SCContext.autoStop = autoStop
            appDelegate.prepRecord(type: (windows.count < 2 ? "window" : "windows") , screens: targetDisplay, windows: windows, applications: nil)
        }
    }
}

private struct MacOS15DirectSelectToolbar: ViewModifier {
    let action: () -> Void
    func body(content: Content) -> some View {
        if #available(macOS 15, *) {
            content.toolbar {
                ToolbarItem(placement: .automatic) {
                    HoverButton(action: action, label: {
                        Image("window.select")
                            .resizable().scaledToFit()
                            .frame(width: 20)
                    }).help("Select Window Directly")
                }
            }
        } else {
            content
        }
    }
}

class WindowSelectorViewModel: NSObject, ObservableObject, SCStreamDelegate, SCStreamOutput {
    @Published var phase: PickerLoadPhase = .loading
    @Published var windowThumbnails = [SCDisplay: [WindowThumbnail]]()
    @Published var isReady = false
    // All of the state below is only touched on the main queue (stream output is
    // delivered on .main and setup runs on the main actor).
    private var allWindows = [SCWindow]()
    private var streams = [SCStream]()
    /// Streams still waiting for their first frame, mapped to the window ID they capture.
    private var streamWindows = [ObjectIdentifier: CGWindowID]()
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
    
    private func addThumbnail(_ thumbnail: WindowThumbnail) {
        let window = thumbnail.window
        guard let displays = SCContext.availableContent?.displays.filter({ NSIntersectsRect(window.frame, $0.frame) }) else { return }
        for d in displays {
            if self.windowThumbnails[d] != nil {
                if !self.windowThumbnails[d]!.contains(where: { $0.window.windowID == window.windowID }) {
                    self.windowThumbnails[d]!.append(thumbnail)
                }
            } else {
                self.windowThumbnails[d] = [thumbnail]
            }
        }
    }

    private func updateThumbnail(image: NSImage, for windowID: CGWindowID) {
        for display in windowThumbnails.keys {
            if let idx = windowThumbnails[display]?.firstIndex(where: { $0.window.windowID == windowID }) {
                windowThumbnails[display]?[idx].image = image
            }
        }
    }
    
    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        if CMSampleBufferGetImageBuffer(sampleBuffer) == nil { return }
        let key = ObjectIdentifier(stream)
        guard let windowID = streamWindows[key] else { return }
        // Only the first frame is needed.
        streamWindows[key] = nil
        let nsImage = sampleBuffer.nsImage ?? NSImage.unknowScreen
        updateThumbnail(image: nsImage, for: windowID)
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
        streamWindows.removeAll()
    }

    func setupStreams(filter: Bool = true, capture: Bool = true) {
        guard !isInvalidated else { return }
        stopAllStreams()
        let generation = setupGeneration
        isReady = false
        windowThumbnails.removeAll()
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
                self.allWindows = SCContext.getWindows().filter({
                    !($0.title == "" && $0.owningApplication?.bundleIdentifier == "com.apple.finder")
                    && $0.owningApplication?.bundleIdentifier != Bundle.main.bundleIdentifier
                    && $0.owningApplication?.applicationName != ""
                })
                if filter { self.allWindows = self.allWindows.filter({ $0.title != "" }) }
                let windows = self.allWindows
                // List all windows immediately with placeholder thumbnails so the picker is
                // usable right away without waiting for ScreenCaptureKit snapshots.
                for w in windows {
                    self.addThumbnail(WindowThumbnail(image: NSImage.unknowScreen, window: w))
                }
                self.phase = .ready
                try? await Task.sleep(nanoseconds: 50_000_000)
                if generation != self.setupGeneration { return }
                self.isReady = true

                guard capture && !windows.isEmpty else { return }
                var pending = [(SCStream, SCWindow)]()
                for window in windows {
                    let contentFilter = SCContentFilter(desktopIndependentWindow: window)
                    let streamConfiguration = SCStreamConfiguration()
                    let width = window.frame.width
                    let height = window.frame.height
                    var factor = 0.5
                    if width < 200 && height < 200 { factor = 1.0 }
                    streamConfiguration.width = max(1, Int(width * factor))
                    streamConfiguration.height = max(1, Int(height * factor))
                    streamConfiguration.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(1))
                    streamConfiguration.pixelFormat = kCVPixelFormatType_32BGRA
                    if #available(macOS 13, *) { streamConfiguration.capturesAudio = false }
                    streamConfiguration.showsCursor = false
                    streamConfiguration.scalesToFit = true
                    streamConfiguration.queueDepth = 3
                    let stream = SCStream(filter: contentFilter, configuration: streamConfiguration, delegate: self)
                    do {
                        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main)
                    } catch {
                        print("Get windowshot error：\(error)")
                        continue
                    }
                    self.streams.append(stream)
                    self.streamWindows[ObjectIdentifier(stream)] = window.windowID
                    pending.append((stream, window))
                }
                for (stream, _) in pending {
                    if generation != self.setupGeneration { return }
                    do {
                        try await stream.startCapture()
                    } catch {
                        // One failing window must not abort the others; keep its placeholder.
                        print("Get windowshot error：\(error)")
                        self.streamWindows[ObjectIdentifier(stream)] = nil
                    }
                    if generation != self.setupGeneration {
                        try? await stream.stopCapture()
                        return
                    }
                }
            }
        }
    }
}

struct WindowThumbnail {
    var image: NSImage
    let window: SCWindow
}
