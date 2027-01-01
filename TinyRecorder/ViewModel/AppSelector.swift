//
//  AppSelector.swift
//  TinyRecorder
//
//  Created by apple on 2024/4/16.
//

import SwiftUI
import Combine
import ScreenCaptureKit

struct AppSelector: View {
    @StateObject var viewModel = AppSelectorViewModel()
    @State private var selected = [SCRunningApplication]()
    @State private var selectedTab = 0
    @State private var isPopoverShowing = false
    @State private var autoStop = 0
    var appDelegate = AppDelegate.shared

    private var sortedApps: [(key: SCDisplay, value: [SCRunningApplication])] {
        viewModel.allApps.sorted(by: { $0.key.displayID < $1.key.displayID })
    }

    private var selectedDisplay: SCDisplay? {
        let all = sortedApps
        guard !all.isEmpty else { return nil }
        let idx = min(max(0, selectedTab), all.count - 1)
        return all[idx].key
    }
    
    var body: some View {
        ZStack {
            VStack(spacing: 15) {
                if #available(macOS 15, *) {
                    Text("Please select the App(s) to record").offset(y: 12)
                } else {
                    Text("Please select the App(s) to record")
                }
                Group {
                    switch viewModel.phase {
                    case .loading:
                        VStack(spacing: 10) {
                            ProgressView()
                            Text("Loading applications…")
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
                        if sortedApps.allSatisfy({ $0.value.isEmpty }) {
                            VStack(spacing: 10) {
                                Image(systemName: "app")
                                    .font(.system(size: 32))
                                    .foregroundStyle(.secondary)
                                Text("No recordable applications found.")
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            TabView(selection: $selectedTab) {
                                let allApps = sortedApps
                                ForEach(allApps, id: \.key) { element in
                                    let (screen, apps) = element
                                    let index = allApps.firstIndex(where: { $0.key == screen }) ?? 0
                                    ScrollView(.vertical) {
                                        VStack(spacing: 8) {
                                            ForEach(0..<((apps.count + 4) / 5), id: \.self) { rowIndex in
                                                HStack(spacing: 20) {
                                                    ForEach(0..<5, id: \.self) { columnIndex in
                                                        let index = 5 * rowIndex + columnIndex
                                                        if index <= apps.count - 1 {
                                                            let item = apps[index]
                                                            Button(action: {
                                                                if !selected.contains(item) {
                                                                    selected.append(item)
                                                                    Analytics.pickerTargetSelected("application")
                                                                } else {
                                                                    selected.removeAll{ $0 == item }
                                                                }
                                                            }, label: {
                                                                ZStack {
                                                                    VStack {
                                                                        Image(nsImage: SCContext.getAppIcon(item) ?? NSImage.unknowScreen)
                                                                        let appName = item.applicationName
                                                                        let appID = item.bundleIdentifier
                                                                        Text(appName != "" ? appName : appID)
                                                                            .foregroundStyle(.secondary)
                                                                            .lineLimit(1)
                                                                            .truncationMode(.tail)
                                                                    }
                                                                    .frame(width: 110, height: 94)
                                                                    .padding(10)
                                                                    .background(
                                                                        Rectangle()
                                                                            .foregroundStyle(.blue)
                                                                            .cornerRadius(5)
                                                                            .opacity(selected.contains(item) ? 0.2 : 0.0)
                                                                    )
                                                                    Image(systemName: "circle.fill")
                                                                        .font(.system(size: 31))
                                                                        .foregroundStyle(.white)
                                                                        .opacity(selected.contains(item) ? 1.0 : 0.0)
                                                                        .offset(x: 20, y: 10)
                                                                    Image(systemName: "checkmark.circle.fill")
                                                                        .font(.system(size: 27))
                                                                        .foregroundStyle(.green)
                                                                        .opacity(selected.contains(item) ? 1.0 : 0.0)
                                                                        .offset(x: 20, y: 10)
                                                                }
                                                            }).buttonStyle(.plain)
                                                        }
                                                    }
                                                }
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .padding(.leading, 12).padding(.top, 4)
                                            }
                                        }
                                    }
                                    .tag(index)
                                    .tabItem { Text(screen.nsScreen?.localizedName ?? ("Display ".local + "\(index)")) }
                                }
                            }
                            .onChange(of: selectedTab) { _ in selected.removeAll() }
                        }
                    }
                }
                .frame(height: 445)
                .padding(.horizontal, 10)
                .onReceive(viewModel.$isReady) { isReady in
                    if isReady {
                        let allApps = sortedApps
                        if let s = NSApp.windows.first(where: { $0.title == "App Selector".local && $0.isVisible })?.screen,
                           let index = allApps.firstIndex(where: { $0.key.displayID == s.displayID }) {
                            selectedTab = index
                        } else if selectedTab >= allApps.count {
                            selectedTab = 0
                        }
                    }
                }
                HStack(spacing: 4) {
                    Button(action: {
                        selected.removeAll()
                        viewModel.updateAppList()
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
                    OptionsView().padding(.leading, 18)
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
                    .disabled(selected.count < 1)
                }.padding(.horizontal, 24)
                Spacer()
            }.padding(.top, -5)
        }.frame(width: 780, height:555)
    }
    
    func startRecording() {
        guard let targetDisplay = selectedDisplay else {
            Analytics.startFailed(step: "content", type: .application, reason: "targetUnavailable")
            return
        }
        // Before closing the picker, so its session ends as started rather than closed
        Analytics.recordingRequested(.application, picker: "application")
        closeAllWindow()
        appDelegate.createCountdownPanel(screen: targetDisplay) {
            SCContext.autoStop = autoStop
            appDelegate.prepRecord(type: "application", screens: targetDisplay, windows: nil, applications: selected)
        }
    }
}

class AppSelectorViewModel: ObservableObject {
    @Published var phase: PickerLoadPhase = .loading
    @Published var allApps = [SCDisplay: [SCRunningApplication]]()
    @Published var isReady = false
    private var loadGeneration = 0
    
    init() {
        updateAppList()
    }
    
    func updateAppList() {
        loadGeneration += 1
        let generation = loadGeneration
        isReady = false
        guard CGPreflightScreenCaptureAccess() else {
            allApps = [:]
            phase = .needsPermission
            return
        }
        phase = .loading
        SCContext.refreshAvailableContent { ok in
            DispatchQueue.main.async {
                guard generation == self.loadGeneration else { return }
                if !ok {
                    if !CGPreflightScreenCaptureAccess() {
                        self.phase = .needsPermission
                    } else {
                        self.phase = .failed(SCContext.lastContentError?.localizedDescription ?? "Unknown Error".local)
                    }
                    return
                }
                guard let screens = SCContext.availableContent?.displays else {
                    self.allApps = [:]
                    self.phase = .ready
                    self.isReady = true
                    return
                }
                var updated = [SCDisplay: [SCRunningApplication]]()
                for screen in screens {
                    var apps = [SCRunningApplication]()
                    let windows = SCContext.getWindows().filter({ NSIntersectsRect(screen.frame, $0.frame) })
                    for app in windows.compactMap({ $0.owningApplication }) { if !apps.contains(app) { apps.append(app) } }
                    if ud.bool(forKey: "hideSelf") { apps = apps.filter({ $0.bundleIdentifier != Bundle.main.bundleIdentifier }) }
                    updated[screen] = apps
                }
                self.allApps = updated
                self.phase = .ready
                self.isReady = true
            }
        }
    }
}

struct OptionsView: View {
    var isSystemWideAudio: Bool = false
    @State private var micList = SCContext.getMicrophone()
    @State private var previewToken = UUID()
    @State private var isMounted = false
    @State private var isWindowVisible = false
    @State private var micCheckTask: Task<Void, Never>?
    
    @AppStorage("frameRate")      private var frameRate: Int = 60
    @AppStorage("videoQuality")   private var videoQuality: Double = 1.0
    @AppStorage("showMouse")      private var showMouse: Bool = true
    @AppStorage("recordMic")      private var recordMic: Bool = false
    @AppStorage("recordWinSound") private var recordWinSound: Bool = true
    @AppStorage("background")     private var background: BackgroundType = .wallpaper
    @AppStorage("highRes")        private var highRes: Int = 2
    @AppStorage("recordHDR")      private var recordHDR: Bool = false
    @AppStorage("micDevice")      private var micDevice: String = "default"
    @AppStorage("enableAEC")      private var enableAEC: Bool = false
    @AppStorage("withAlpha")      private var withAlpha: Bool = false
    
    var body: some View {
        VStack(spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Resolution").lineLimit(1).minimumScaleFactor(0.85)
                    Text("Frame Rate").lineLimit(1).minimumScaleFactor(0.85)
                }.padding(.trailing, 4)
                VStack(alignment: .leading, spacing: 10) {
                    Picker("", selection: $highRes) {
                        Text("High (auto)").tag(2)
                        Text("Normal (1x)").tag(1)
                        //Text("Low (0.5x)").tag(0)
                    }
                    .buttonStyle(.borderless)
                    .frame(minWidth: isMacOS12 ? 100 : 10)
                    Picker("", selection: $frameRate) {
                        if ![240, 144, 120, 90, 60, 30, 24, 15 ,10].contains(frameRate) {
                            Text("\(frameRate) FPS").tag(frameRate)
                        }
                        Text("240 FPS").tag(240)
                        Text("144 FPS").tag(144)
                        Text("120 FPS").tag(120)
                        Text("90 FPS").tag(90)
                        Text("60 FPS").tag(60)
                        Text("30 FPS").tag(30)
                        Text("24 FPS").tag(24)
                        Text("15 FPS").tag(15)
                        Text("10 FPS").tag(10)
                    }
                    .buttonStyle(.borderless)
                    .frame(minWidth: isMacOS12 ? 100 : 10)
                }.scaledToFit()
                Divider().frame(height: 50)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Quality").lineLimit(1).minimumScaleFactor(0.85)
                    Text("Background").lineLimit(1).minimumScaleFactor(0.85)
                }.padding(.leading, isMacOS12 ? 0 : 8).padding(.trailing, 4)
                VStack(alignment: .leading, spacing: 10) {
                    Picker("", selection: $videoQuality) {
                        Text("High").tag(1.0)
                        Text("Medium").tag(0.7)
                        Text("Low").tag(0.3)
                    }
                    .buttonStyle(.borderless)
                    .frame(minWidth: isMacOS12 ? 100 : 10)
                    Picker("", selection: $background) {
                        Text("Wallpaper").tag(BackgroundType.wallpaper)
                        if withAlpha { Text("Transparent").tag(BackgroundType.clear) }
                        Text("Black").tag(BackgroundType.black)
                        Text("White").tag(BackgroundType.white)
                        Text("Gray").tag(BackgroundType.gray)
                        Text("Yellow").tag(BackgroundType.yellow)
                        Text("Orange").tag(BackgroundType.orange)
                        Text("Green").tag(BackgroundType.green)
                        Text("Blue").tag(BackgroundType.blue)
                        Text("Red").tag(BackgroundType.red)
                        Text("Custom").tag(BackgroundType.custom)
                    }
                    .buttonStyle(.borderless)
                    .frame(minWidth: isMacOS12 ? 100 : 10)
                }.scaledToFit()
                Divider().frame(height: 50)
                VStack(alignment: .leading, spacing: isMacOS12 ? 10 : 2) {
                    if #available(macOS 15, *) {
                        Toggle(isOn: $recordHDR) {
                            HStack(spacing:0){
                                Image(systemName: "sparkles.square.filled.on.square")
                                    .font(.subheadline)
                                    .frame(width: isMacOS12 ? 20 : 16)
                                Text("Record HDR")
                                    .font(.subheadline)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                        }
                        .toggleStyle(.checkbox)
                        // HDR needs a hardware HEVC encoder (#144) and cannot combine with Alpha Channel
                        .disabled(!hevcHardwareEncoderAvailable || withAlpha)
                        .help(withAlpha
                              ? "Unavailable while Recording with Alpha Channel is enabled.".local
                              : (hevcHardwareEncoderAvailable ? "" : "This Mac has no hardware H.265 encoder, which HDR recording needs.".local))
                    }
                    Toggle(isOn: $showMouse) {
                        HStack(spacing: 0){
                            Image(systemName: "cursorarrow")
                                .font(isMacOS12 ? .body : .subheadline)
                                .frame(width: isMacOS12 ? 20 : 16)
                            Text("Record Cursor")
                                .font(isMacOS12 ? .body : .subheadline)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                    }
                    .toggleStyle(.checkbox)
                    if #available(macOS 13, *) {
                        Toggle(isOn: $recordWinSound) {
                            HStack(spacing: 0){
                                Image(systemName: "speaker.wave.1.fill")
                                    .font(isMacOS12 ? .body : .subheadline)
                                    .frame(width: isMacOS12 ? 20 : 16)
                                Text((isSystemWideAudio ? "System Audio" : "App's Audio").local)
                                    .font(.subheadline)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                    HStack(spacing: 0) {
                        Toggle(isOn: $recordMic) {
                            Image(systemName: "mic.fill")
                                .font(isMacOS12 ? .body : .subheadline)
                                .frame(width: isMacOS12 ? 20 : 16)
                        }
                        .fixedSize()
                        .toggleStyle(.checkbox)
                        .onChange(of: recordMic) { newValue in
                            micCheckTask?.cancel()
                            guard isWindowVisible else {
                                MicPreviewMonitor.shared.setClient(previewToken, active: false)
                                return
                            }
                            micCheckTask = Task {
                                await SCContext.performMicCheck()
                                guard !Task.isCancelled else { return }
                                await MainActor.run {
                                    guard isMounted && isWindowVisible else { return }
                                    MicPreviewMonitor.shared.setClient(previewToken, active: newValue && ud.bool(forKey: "recordMic"))
                                }
                            }
                        }
                        .onAppear{ if micList.isEmpty { recordMic = false } }
                        .disabled(micList.isEmpty)
                        Picker("", selection: $micDevice) {
                            Text("Default".local).tag("default")
                            ForEach(micList, id: \.self) { device in
                                Text(device.localizedName).tag(device.localizedName)
                            }
                        }
                        .disabled(!recordMic)
                        .scaleEffect(isMacOS12 ? 1 : 0.8)
                        .padding(.leading, isMacOS12 ? -7 : -14)
                        .padding(.trailing, isMacOS12 ? 0 : -12)
                        .frame(width: isMacOS12 ? 84 : 88, height: isMacOS12 ? 20 : 18)
                        .onAppear{
                            let list = micList.map({ $0.localizedName })
                            if !list.contains(micDevice) { micDevice = "default" }
                        }
                        .onChange(of: micDevice) { _ in
                            if isMounted && isWindowVisible && recordMic { MicPreviewMonitor.shared.refreshDevice() }
                        }
                        PreRecordMicMeterView(enabled: recordMic && isWindowVisible)
                            .opacity(recordMic ? 1 : 0)
                            .padding(.leading, 3)
                        Spacer().frame(width: 4)
                        if micDevice != "default" && enableAEC && recordMic {
                            Button("⚠️", action: {
                                let alert = createAlert(
                                    title: "Compatibility Warning".local,
                                    message: "Acoustic Echo Cancellation is enabled, but it only works with the System Default microphone.\n\nSet the microphone to \"Default\" and pick your preferred input in System Settings, or continue without AEC.".local,
                                    button1: "OK".local, button2: "System Settings".local)
                                if alert.runModal() == .alertSecondButtonReturn {
                                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.sound?input")!)
                                }
                            }).buttonStyle(.plain).fixedSize()
                        }
                    }
                }
            }
        }
        .background(
            WindowAccessor(onVisibilityChange: { visible in
                isWindowVisible = visible
                if !visible {
                    micCheckTask?.cancel()
                    micCheckTask = nil
                }
                MicPreviewMonitor.shared.setClient(previewToken, active: isMounted && visible && recordMic)
            })
        )
        .onAppear {
            isMounted = true
            if isWindowVisible && recordMic {
                MicPreviewMonitor.shared.setClient(previewToken, active: true)
            }
        }
        .onDisappear {
            isMounted = false
            isWindowVisible = false
            micCheckTask?.cancel()
            micCheckTask = nil
            MicPreviewMonitor.shared.setClient(previewToken, active: false)
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("AVCaptureDeviceWasConnectedNotification"))) { _ in
            micList = SCContext.getMicrophone()
            if isMounted && isWindowVisible && recordMic { MicPreviewMonitor.shared.refreshDevice() }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("AVCaptureDeviceWasDisconnectedNotification"))) { _ in
            micList = SCContext.getMicrophone()
            if micList.isEmpty { recordMic = false }
            if micDevice != "default" && !micList.contains(where: { $0.localizedName == micDevice }) { micDevice = "default" }
            if isMounted {
                let active = isWindowVisible && recordMic
                MicPreviewMonitor.shared.setClient(previewToken, active: active)
                if active { MicPreviewMonitor.shared.refreshDevice() }
            }
        }
    }
}

/// Isolated 16 Hz pre-record microphone waveform meter backed by TimelineView (zero timer
/// wakeups when microphone recording is unchecked).
struct PreRecordMicMeterView: View {
    let enabled: Bool
    var barWidth: CGFloat = 2.5
    var spacing: CGFloat = 2.0
    var maxHeight: CGFloat = 12.0
    var minHeight: CGFloat = 2.5

    private static let activeGreen = Color(red: 0.22, green: 0.80, blue: 0.36)

    var body: some View {
        if enabled {
            TimelineView(.periodic(from: .now, by: 1.0 / 16.0)) { _ in
                AudioWaveformBarsView(
                    bars: AudioLevelMonitor.shared.readPreviewBars(),
                    barWidth: barWidth,
                    spacing: spacing,
                    maxHeight: maxHeight,
                    minHeight: minHeight,
                    activeColor: Self.activeGreen,
                    hotColor: .orange,
                    idleColor: Color.secondary.opacity(0.32)
                )
            }
            .help("Live microphone input level".local)
        } else {
            AudioWaveformBarsView(
                bars: .zero,
                barWidth: barWidth,
                spacing: spacing,
                maxHeight: maxHeight,
                minHeight: minHeight,
                activeColor: Self.activeGreen,
                hotColor: .orange,
                idleColor: Color.secondary.opacity(0.32)
            )
        }
    }
}
