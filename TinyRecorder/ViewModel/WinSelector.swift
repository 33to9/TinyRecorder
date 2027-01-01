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
import ApplicationServices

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
    @State private var resizePopoverShowing = false
    @State private var showAccessibilityAlert = false
    @State private var showResizeFailedAlert = false
    @State private var pendingResizeRestore: (displayID: CGDirectDisplayID, windowID: CGWindowID, token: UUID)?
    @State private var suppressTabClear = false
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
                ZStack {
                    if #available(macOS 15, *) {
                        Text("Please select the window(s) to record").offset(y: 12)
                    } else {
                        Text("Please select the window(s) to record")
                    }
                    HStack(spacing: 8) {
                        Spacer()
                        Button(action: {
                            resizePopoverShowing = true
                        }, label: {
                            HStack(spacing: 4) {
                                Image(systemName: "aspectratio")
                                    .font(.system(size: 12))
                                Text("Window Size")
                                    .font(.system(size: 12))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.14)))
                        })
                        .buttonStyle(.plain)
                        .disabled(selectedWindows.count != 1)
                        .opacity(selectedWindows.count == 1 ? 1.0 : 0.45)
                        .help("Resize Selected Window".local)
                        .popover(isPresented: $resizePopoverShowing, arrowEdge: .bottom, content: {
                            VStack(alignment: .leading, spacing: 4) {
                                if let win = selectedWindows.first {
                                    Text(verbatim: "\(Int(win.frame.width)) × \(Int(win.frame.height))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 6)
                                    Divider()
                                    let maxSize = selectedDisplay?.nsScreen?.frame.size
                                    ForEach(WindowResizer.presets) { preset in
                                        let fits = maxSize.map {
                                            CGFloat(preset.width) <= $0.width + 1 && CGFloat(preset.height) <= $0.height + 1
                                        } ?? true
                                        WindowPresetRow(label: preset.displayText, enabled: fits) {
                                            resizePopoverShowing = false
                                            applyWindowPreset(preset, to: win)
                                        }
                                    }
                                }
                            }
                            .frame(width: 175)
                            .padding(8)
                        })
                        if #unavailable(macOS 15) {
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
                        }
                    }
                    .padding(.horizontal, 14)
                    .offset(y: { if #available(macOS 15, *) { return 12 } else { return 0 } }())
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
                            .onChange(of: selectedTab) { _ in
                                if !suppressTabClear { selectedIDs.removeAll() }
                            }
                        }
                    }
                }
                .frame(height: 445)
                .padding(.horizontal, 10)
                .onChange(of: viewModel.phase) { phase in
                    if phase != .loading && phase != .ready {
                        pendingResizeRestore = nil
                    }
                }
                .onReceive(viewModel.$isReady) { isReady in
                    if isReady {
                        let allApps = sortedThumbnails
                        if let restore = pendingResizeRestore {
                            pendingResizeRestore = nil
                            let targetIndex = allApps.firstIndex(where: { $0.value.contains(where: { $0.window.windowID == restore.windowID }) })
                                ?? allApps.firstIndex(where: { $0.key.displayID == restore.displayID })
                            if let targetIndex {
                                suppressTabClear = true
                                selectedTab = targetIndex
                                display = allApps[targetIndex].key
                                if allApps[targetIndex].value.contains(where: { $0.window.windowID == restore.windowID }) {
                                    selectedIDs = [restore.windowID]
                                }
                                DispatchQueue.main.async { suppressTabClear = false }
                                return
                            }
                        }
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
                        pendingResizeRestore = nil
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
                    .help("Window Filter Options".local)
                    .accessibilityLabel(Text("Window Filter Options".local))
                    .padding(.top, 42.5)
                    .popover(isPresented: $isPopoverShowing2, arrowEdge: .bottom, content: {
                        VStack(alignment: .leading) {
                            Toggle(isOn: $disableFilter) { Text("Show Windows with No Title") }
                                .toggleStyle(.checkbox)
                                .onChange(of: disableFilter) { _ in
                                    pendingResizeRestore = nil
                                    self.viewModel.setupStreams(filter: !disableFilter, capture: !donotCapture)
                                    self.selectedIDs.removeAll()
                                }
                            Toggle(isOn: $donotCapture) { Text("Don't Create Thumbnails") }
                                .toggleStyle(.checkbox)
                                .onChange(of: donotCapture) { _ in
                                    pendingResizeRestore = nil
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
                    .disabled(selectedWindows.isEmpty)
                }.padding(.horizontal, 24)
                Spacer()
            }.padding(.top, -5)
        }
        .frame(width: 780, height:555)
        .onDisappear { viewModel.invalidate() }
        .alert("Accessibility Permission Required", isPresented: $showAccessibilityAlert) {
            Button("Open System Settings") {
                WindowResizer.requestAccessibilityPermission()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Resizing another app's window requires macOS Accessibility permission. TinyRecorder only uses this when you pick a window size preset.")
        }
        .alert("Unable to Resize Window", isPresented: $showResizeFailedAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("This window cannot be resized (for example, it is fixed-size or full-screen).")
        }
        .modifier(MacOS15DirectSelectToolbar {
            viewModel.invalidate()
            WindowHighlighter.shared.registerMouseMonitor()
        })
    }
    
    private func applyWindowPreset(_ preset: WindowResizer.Preset, to window: SCWindow) {
        switch WindowResizer.resize(window: window, on: selectedDisplay, to: preset.size) {
        case .resized:
            Analytics.windowResized(preset: preset.id, result: "ok")
            let keepID = window.windowID
            let keepDisplayID = selectedDisplay?.displayID ?? 0
            let token = UUID()
            pendingResizeRestore = (displayID: keepDisplayID, windowID: keepID, token: token)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                guard self.pendingResizeRestore?.token == token else { return }
                self.viewModel.setupStreams(filter: !self.disableFilter, capture: !self.donotCapture)
            }
        case .needsPermission:
            Analytics.windowResized(preset: preset.id, result: "needsPermission")
            showAccessibilityAlert = true
        case .failed:
            Analytics.windowResized(preset: preset.id, result: "failed")
            showResizeFailedAlert = true
        }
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
                let hideSelf = ud.bool(forKey: "hideSelf")
                let internalSelfTitles: Set<String> = [
                    "Window Selector".local, "App Selector".local, "Screen Selector".local,
                    "TinyRecorder".local, "Mouse Pointer".local, "Screen Magnifier".local,
                    "Recording Controller".local, "Countdown Panel".local,
                    "Area Overlayer".local, "Area Selector".local
                ]
                self.allWindows = SCContext.getWindows().filter({
                    let isSelfApp = ($0.owningApplication?.bundleIdentifier == Bundle.main.bundleIdentifier)
                    if isSelfApp && (hideSelf || internalSelfTitles.contains($0.title ?? "")) {
                        return false
                    }
                    return !($0.title == "" && $0.owningApplication?.bundleIdentifier == "com.apple.finder")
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

/// Resizes a selected third-party window to standard recording dimensions via the public
/// macOS Accessibility API. Accessibility permission is only checked/requested when the
/// user explicitly picks a resize preset.
enum WindowResizer {
    struct Preset: Identifiable {
        let id: String
        let width: Int
        let height: Int
        let aspect: String
        var size: CGSize { CGSize(width: width, height: height) }
        var displayText: String { "\(width) × \(height) (\(aspect))" }
    }

    enum Result {
        case resized
        case needsPermission
        case failed
    }

    static let presets: [Preset] = [
        Preset(id: "720p",  width: 1280, height: 720,  aspect: "16:9"),
        Preset(id: "900p",  width: 1440, height: 900,  aspect: "16:10"),
        Preset(id: "1600",  width: 1600, height: 900,  aspect: "16:9"),
        Preset(id: "1080p", width: 1920, height: 1080, aspect: "16:9"),
        Preset(id: "800",   width: 800,  height: 600,  aspect: "4:3"),
    ]

    private static var hasPromptedAccessibility = false

    static func requestAccessibilityPermission() {
        if !hasPromptedAccessibility {
            hasPromptedAccessibility = true
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
        } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    static func resize(window: SCWindow, on display: SCDisplay?, to desiredSize: CGSize) -> Result {
        guard AXIsProcessTrusted() else { return .needsPermission }
        guard let pid = window.owningApplication?.processID else { return .failed }

        let axApp = AXUIElementCreateApplication(pid)
        var windowsValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsValue) == .success,
              let axWindows = windowsValue as? [AXUIElement],
              !axWindows.isEmpty else { return .failed }

        guard let (axWindow, currentPos, currentSize) = matchAXWindow(in: axWindows, target: window) else {
            return .failed
        }

        // Reject full-screen windows: AX may report .success while silently ignoring size changes.
        if boolAttribute("AXFullScreen", on: axWindow) == true {
            return .failed
        }

        var sizeSettable = DarwinBoolean(false)
        guard AXUIElementIsAttributeSettable(axWindow, kAXSizeAttribute as CFString, &sizeSettable) == .success,
              sizeSettable.boolValue else { return .failed }

        var targetSize = desiredSize
        var targetOrigin = currentPos
        if let screen = display?.nsScreen ?? NSScreen.main,
           let primaryHeight = NSScreen.screens.first?.frame.height {
            let vis = screen.visibleFrame
            let visCG = CGRect(
                x: vis.minX,
                y: primaryHeight - vis.maxY,
                width: vis.width,
                height: vis.height
            )
            targetSize.width = min(targetSize.width, visCG.width)
            targetSize.height = min(targetSize.height, visCG.height)
            if targetOrigin.x + targetSize.width > visCG.maxX {
                targetOrigin.x = visCG.maxX - targetSize.width
            }
            if targetOrigin.y + targetSize.height > visCG.maxY {
                targetOrigin.y = visCG.maxY - targetSize.height
            }
            targetOrigin.x = max(visCG.minX, targetOrigin.x)
            targetOrigin.y = max(visCG.minY, targetOrigin.y)
        }

        var posSettable = DarwinBoolean(false)
        let canMove = AXUIElementIsAttributeSettable(axWindow, kAXPositionAttribute as CFString, &posSettable) == .success
            && posSettable.boolValue
        let needsMove = canMove && (abs(targetOrigin.x - currentPos.x) > 1 || abs(targetOrigin.y - currentPos.y) > 1)

        if needsMove {
            var pos = targetOrigin
            if let axPos = AXValueCreate(.cgPoint, &pos) {
                _ = AXUIElementSetAttributeValue(axWindow, kAXPositionAttribute as CFString, axPos)
            }
        }

        var size = targetSize
        guard let axSize = AXValueCreate(.cgSize, &size),
              AXUIElementSetAttributeValue(axWindow, kAXSizeAttribute as CFString, axSize) == .success else {
            if needsMove {
                var revert = currentPos
                if let axPos = AXValueCreate(.cgPoint, &revert) {
                    _ = AXUIElementSetAttributeValue(axWindow, kAXPositionAttribute as CFString, axPos)
                }
            }
            return .failed
        }

        if needsMove {
            var pos = targetOrigin
            if let axPos = AXValueCreate(.cgPoint, &pos) {
                _ = AXUIElementSetAttributeValue(axWindow, kAXPositionAttribute as CFString, axPos)
            }
        }

        // Read back the actual resulting size so silently-ignored resizes (full-screen or
        // strict min/max constraints) report failure instead of pretending they succeeded.
        if let actualSize = sizeAttribute(on: axWindow) {
            let alreadyAtTarget = abs(currentSize.width - targetSize.width) <= 24 && abs(currentSize.height - targetSize.height) <= 24
            let reachedTarget = abs(actualSize.width - targetSize.width) <= 24 && abs(actualSize.height - targetSize.height) <= 24
            let movedAtAll = abs(actualSize.width - currentSize.width) > 4 || abs(actualSize.height - currentSize.height) > 4
            if !alreadyAtTarget && !reachedTarget && !movedAtAll {
                if needsMove {
                    var revert = currentPos
                    if let axPos = AXValueCreate(.cgPoint, &revert) {
                        _ = AXUIElementSetAttributeValue(axWindow, kAXPositionAttribute as CFString, axPos)
                    }
                }
                return .failed
            }
        }
        return .resized
    }

    private static func boolAttribute(_ name: String, on elem: AXUIElement) -> Bool? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(elem, name as CFString, &ref) == .success,
              let num = ref as? NSNumber else { return nil }
        return num.boolValue
    }

    private static func sizeAttribute(on elem: AXUIElement) -> CGSize? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(elem, kAXSizeAttribute as CFString, &ref) == .success,
              let val = ref, CFGetTypeID(val) == AXValueGetTypeID() else { return nil }
        var sz = CGSize.zero
        return AXValueGetValue(val as! AXValue, .cgSize, &sz) ? sz : nil
    }

    private static func matchAXWindow(in candidates: [AXUIElement], target: SCWindow) -> (AXUIElement, CGPoint, CGSize)? {
        let targetFrame = target.frame
        let targetTitle = target.title ?? ""
        struct Candidate {
            let element: AXUIElement
            let pos: CGPoint
            let size: CGSize
            let title: String
            let frameDiff: CGFloat
        }
        var parsed = [Candidate]()

        for elem in candidates {
            if boolAttribute(kAXMinimizedAttribute as String, on: elem) == true { continue }
            var subroleRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(elem, kAXSubroleAttribute as CFString, &subroleRef) == .success,
               let subrole = subroleRef as? String,
               !subrole.isEmpty && subrole != (kAXStandardWindowSubrole as String) {
                continue
            }
            var posRef: CFTypeRef?
            var sizeRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(elem, kAXPositionAttribute as CFString, &posRef) == .success,
                  AXUIElementCopyAttributeValue(elem, kAXSizeAttribute as CFString, &sizeRef) == .success,
                  let posVal = posRef, CFGetTypeID(posVal) == AXValueGetTypeID(),
                  let sizeVal = sizeRef, CFGetTypeID(sizeVal) == AXValueGetTypeID() else { continue }
            var pos = CGPoint.zero
            var size = CGSize.zero
            guard AXValueGetValue(posVal as! AXValue, .cgPoint, &pos),
                  AXValueGetValue(sizeVal as! AXValue, .cgSize, &size) else { continue }

            var titleRef: CFTypeRef?
            var title = ""
            if AXUIElementCopyAttributeValue(elem, kAXTitleAttribute as CFString, &titleRef) == .success,
               let str = titleRef as? String {
                title = str
            }
            let frameDiff = abs(pos.x - targetFrame.minX)
                + abs(pos.y - targetFrame.minY)
                + abs(size.width - targetFrame.width)
                + abs(size.height - targetFrame.height)
            parsed.append(Candidate(element: elem, pos: pos, size: size, title: title, frameDiff: frameDiff))
        }

        if !targetTitle.isEmpty {
            let titleMatches = parsed.filter { $0.title == targetTitle }
            if titleMatches.count == 1 {
                let c = titleMatches[0]
                let sizeDiff = abs(c.size.width - targetFrame.width) + abs(c.size.height - targetFrame.height)
                if c.frameDiff < 80 || sizeDiff < 20 {
                    return (c.element, c.pos, c.size)
                }
            }
            if let bestTitle = titleMatches.min(by: { $0.frameDiff < $1.frameDiff }), bestTitle.frameDiff < 40 {
                return (bestTitle.element, bestTitle.pos, bestTitle.size)
            }
            // Allow matching a dynamic title change ONLY when the window frame sits in the exact same spot.
            if let exactSpot = parsed.min(by: { $0.frameDiff < $1.frameDiff }), exactSpot.frameDiff < 8 {
                return (exactSpot.element, exactSpot.pos, exactSpot.size)
            }
            return nil
        }

        guard let best = parsed.min(by: { $0.frameDiff < $1.frameDiff }), best.frameDiff < 24 else { return nil }
        return (best.element, best.pos, best.size)
    }
}

private struct WindowPresetRow: View {
    let label: String
    let enabled: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Text(verbatim: label)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(hovered && enabled ? Color.accentColor.opacity(0.18) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1.0 : 0.45)
        .onHover { hovered = $0 }
    }
}
