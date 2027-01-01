//
//  ContentView.swift
//  TinyRecorder
//
//  Created by apple on 2024/4/16.
//

import SwiftUI
import AVFoundation
import ScreenCaptureKit

struct ContentView: View {
    var fromStatusBar = false
    @State private var xmarkGlowing = false
    @State private var isPopoverShowing = false
    @AppStorage("showOnDock") private var showOnDock: Bool = true
    @AppStorage("showMenubar") private var showMenubar: Bool = true
    @ObservedObject private var sparkleDelegate = SparkleUpdaterDelegate.shared

    var appDelegate = AppDelegate.shared
    
    var body: some View {
        VStack(spacing: 0) {
            if fromStatusBar, let version = sparkleDelegate.pendingUpdateVersion {
                UpdateAvailableBanner(version: version) {
                    PopoverState.shared.isShowing = false
                    closeMainWindow()
                    sparkleDelegate.showPendingUpdate()
                }
                .padding([.horizontal, .top], 10)
            }
            ZStack(alignment: Alignment(horizontal: .leading, vertical: .top)) {
            ZStack {
                ZStack {
                    if !fromStatusBar {
                        Color.clear
                            .background(.ultraThinMaterial)
                            .environment(\.controlActiveState, .active)
                    }
                    ZStack {
                        if isTodayChristmas() && isAllowChristmas() {
                            let images = ["snowflake1", "snowflake2", "snowflake3", "christmasTree1", "christmasTree2"]
                            SurpriseView(snowflakes: images, width: (!showOnDock && !showMenubar) ? 1055 : 930, height: 100)
                        } else if isChineseNewYear() && isAllowChineseNewYear() {
                            let images = ["fuzi1", "fuzi2", "fuzi3", "hongbao1", "hongbao3"]
                            SurpriseView(snowflakes: images, width: (!showOnDock && !showMenubar) ? 1055 : 930, height: 100)
                        }
                    }.opacity(0.5)
                    // Dragging the toolbar's empty space moves it (#8)
                    if !fromStatusBar { WindowDragArea() }
                }.cornerRadius(14)
                HStack {
                    if !fromStatusBar { Spacer() }
                    if #available(macOS 13, *) {
                        ZStack(alignment: Alignment(horizontal: .center, vertical: .bottom)) {
                            Button(action: {
                                if fromStatusBar { PopoverState.shared.isShowing = false }
                                // No picker: the click is the request
                                let requestID = Analytics.recordingRequested(.systemaudio)
                                appDelegate.withFreshScreenContent(onFailure: { step in
                                    Analytics.startFailed(step: step, type: .systemaudio, error: SCContext.lastContentError, id: requestID)
                                }) {
                                    guard requestID == Analytics.pendingRequestID else { return }
                                    if let display = SCContext.getSCDisplayWithMouse() {
                                        closeMainWindow()
                                        appDelegate.createCountdownPanel(screen: display) {
                                            SCContext.autoStop = 0
                                            AppDelegate.shared.prepRecord(type: "audio", screens: display, windows: nil, applications: nil)
                                        }
                                    } else {
                                        Analytics.startFailed(step: "content", type: .systemaudio, reason: "targetUnavailable", id: requestID)
                                    }
                                }
                            }, label: {
                                SelectorView(title: "System Audio".local, symbol: "waveform").cornerRadius(8)
                            }).buttonStyle(.plain)
                            ToolbarMicControlView()
                        }
                        Divider().frame(height: 70)
                    }
                    Button(action: {
                        if fromStatusBar { PopoverState.shared.isShowing = false }
                        closeMainWindow()
                        appDelegate.openPickerWindow(view: ScreenSelector(), title: "Screen Selector".local)
                    }, label: {
                        SelectorView(title: "Screen".local, symbol: "tv.inset.filled").cornerRadius(8)
                    }).buttonStyle(.plain)
                    Divider().frame(height: 70)
                    Button(action: {
                        if fromStatusBar { PopoverState.shared.isShowing = false }
                        closeMainWindow()
                        appDelegate.withFreshScreenContent {
                            appDelegate.startAreaSelection()
                        }
                    }, label: {
                        SelectorView(title: "Screen Area".local, symbol: "viewfinder").cornerRadius(8)
                    }).buttonStyle(.plain)
                    Divider().frame(height: 70)
                    Button(action: {
                        if fromStatusBar { PopoverState.shared.isShowing = false }
                        closeMainWindow()
                        appDelegate.openPickerWindow(view: AppSelector(), title: "App Selector".local)
                    }, label: {
                        SelectorView(title: "Application".local, symbol: "app", symbolSize: 38, overlayer: "App")
                            .cornerRadius(8)
                    }).buttonStyle(.plain)
                    Divider().frame(height: 70)
                    Button(action: {
                        if fromStatusBar { PopoverState.shared.isShowing = false }
                        closeMainWindow()
                        appDelegate.openPickerWindow(view: WinSelector(), title: "Window Selector".local)
                    }, label: {
                        SelectorView(title: "Window".local, symbol: "macwindow").cornerRadius(8)
                    }).buttonStyle(.plain)
                    /*Divider().frame(height: 70)
                    Button(action: {
                        isPopoverShowing2 = true
                    }, label: {
                        SelectorView(title: "Camera".local, symbol: "camera").cornerRadius(8)
                    })
                    .buttonStyle(.plain)
                    .popover(isPresented: $isPopoverShowing2, arrowEdge: .bottom) {
                        CameraPopoverView(closePopover: { isPopoverShowing2 = false })
                    }*/
                    Divider().frame(height: 70)
                    Button(action: {
                        isPopoverShowing = true
                    }, label: {
                        SelectorView(title: "Mobile Device".local, symbol: "apps.ipad").cornerRadius(8)
                    })
                    .buttonStyle(.plain)
                    .popover(isPresented: $isPopoverShowing, arrowEdge: .bottom) {
                        iDevicePopoverView(closePopover: {
                            isPopoverShowing = false
                            if fromStatusBar { PopoverState.shared.isShowing = false }
                        })
                    }
                    Divider().frame(height: 70)
                    Button(action: {
                        if fromStatusBar { PopoverState.shared.isShowing = false }
                        closeMainWindow()
                        appDelegate.openSettingPanel()
                    }, label: {
                        SelectorView(title: "Preferences".local, symbol: "gearshape").cornerRadius(8)
                    }).buttonStyle(.plain)
                    if fromStatusBar || (!showOnDock && !showMenubar) {
                        Divider().frame(height: 70)
                        Button(action: {
                            NSApp.terminate(self)
                        }, label: {
                            SelectorView(title: "Quit".local, symbol: "xmark.circle")
                                .cornerRadius(8)
                                .foregroundStyle(.darkMyRed)
                        }).buttonStyle(.plain)
                    }
                    if !fromStatusBar { Spacer() }
                }.padding(.vertical, 10).padding(.horizontal, fromStatusBar ? 10 : 20)
            }
            if !fromStatusBar {
                Button(action: {
                    closeMainWindow()
                }, label: {
                    Image(systemName: "x.circle")
                        .font(.system(size: 13, weight: .bold))
                        .opacity(xmarkGlowing ? 1.0 : 0.4)
                        .foregroundStyle(.secondary)
                        .onHover{ hovering in xmarkGlowing = hovering }
                })
                .buttonStyle(.plain)
                .help("Close".local)
                .accessibilityLabel(Text("Close".local))
                .padding([.horizontal, .top], 7)
            }
        }
        }
        .focusable(false)
    }
}

struct SelectorView: View {
    var title = "No Title".local
    var symbol = "app"
    var symbolSize: CGFloat = 36
    var overlayer = ""
    @State private var backgroundOpacity = 0.0001
    
    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .opacity(0.95)
                .font(.system(size: 12))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.horizontal, 4)
                .offset(y: title == "System Audio".local ? -3.5 : 0)
            ZStack {
                if title == "System Audio".local {
                    Image(systemName: symbol)
                        .opacity(0.95)
                        .offset(y: -9.5)
                        .font(.system(size: 26, weight: .bold))
                } else {
                    Image(systemName: symbol)
                        .opacity(0.95)
                        .font(.system(size: symbolSize))
                        .frame(height: 40)
                }
                Text(overlayer)
                    .fontWeight(.bold)
                    .opacity(0.95)
                    .font(.system(size: 11))
            }
        }
        .frame(width: 110, height: 80)
        .onHover{ hovering in
            backgroundOpacity = hovering ? 0.2 : 0.0001
        }
        .background( .primary.opacity(backgroundOpacity) )
    }
}

/// Compact microphone toggle, device picker, and live pre-record waveform overlaid at the
/// bottom of the System Audio tile in both the floating toolbar and the menu bar popover.
struct ToolbarMicControlView: View {
    @State private var micList = SCContext.getMicrophone()
    @State private var previewToken = UUID()
    @State private var isMounted = false
    @State private var isWindowVisible = false
    @State private var micCheckTask: Task<Void, Never>? = nil
    @AppStorage("enableAEC") private var enableAEC: Bool = false
    @AppStorage("recordMic") private var recordMic: Bool = false
    @AppStorage("micDevice") private var micDevice: String = "default"

    var body: some View {
        HStack(spacing: -2) {
            Button {
                recordMic.toggle()
            } label: {
                ZStack {
                    Image(systemName: "square.fill")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.primary)
                        .colorInvert()
                        .opacity(0.2)
                    Image(systemName: recordMic ? "checkmark.square" : "square")
                        .font(.system(size: 16, weight: .medium))
                }
            }
            .buttonStyle(.plain)
            .help("Record Microphone".local)
            .accessibilityLabel(Text("Record Microphone".local))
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
            .disabled(micList.isEmpty)
            if micDevice != "default" && enableAEC && recordMic {
                Button {
                    let alert = createAlert(
                        title: "Compatibility Warning".local,
                        message: "The \"Acoustic Echo Cancellation\" is enabled, but it won't work on now.\n\nIf you need to use a specific input with AEC, set it to \"Default\" and select the device you want in System Preferences.\n\nOr you can start recording without AEC.".local,
                        button1: "OK".local, button2: "System Preferences".local)
                    if alert.runModal() == .alertSecondButtonReturn {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.sound?input")!)
                    }
                } label: {
                    ZStack {
                        Image(systemName: "circle.fill").font(.system(size: 15))
                        Image(systemName: "exclamationmark")
                            .font(.system(size: 11.5, weight: .black))
                            .foregroundColor(.black)
                            .blendMode(.destinationOut)
                    }.compositingGroup()
                }
                .buttonStyle(.plain)
                .help("Compatibility Warning".local)
                .accessibilityLabel(Text("Compatibility Warning".local))
                .frame(width: 18).fixedSize()
                .padding(.leading, 3)
            } else {
                Image(systemName: "mic.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(recordMic ? .primary : .secondary)
                    .frame(width: recordMic ? 16 : 24)
                    .padding(.leading, recordMic ? 3 : 1)
            }
            if recordMic {
                PreRecordMicMeterView(
                    enabled: isWindowVisible,
                    barWidth: 2.8,
                    spacing: 2.2,
                    maxHeight: 15.0,
                    minHeight: 3.0
                )
                .padding(.leading, 4)
                .padding(.trailing, 3)
            }
            if #available(macOS 14, *) {
                Picker("", selection: $micDevice) {
                    Text("Default".local).tag("default")
                    ForEach(micList, id: \.self) { device in
                        Text(device.localizedName).tag(device.localizedName)
                    }
                }
                .labelsHidden()
                .padding(.trailing, 14)
                .frame(width: recordMic ? 88 : 102, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.primary.opacity(0.1))
                        .padding(.vertical, -1)
                )
                .overlay(alignment: .trailing) {
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 11))
                        .foregroundColor(.primary)
                        .opacity(recordMic ? 0.85 : 0.35)
                        .padding(.trailing, 4)
                        .allowsHitTesting(false)
                }
                .disabled(!recordMic)
                .padding(.leading, 2)
            } else {
                Spacer().frame(width: recordMic ? 4 : 6)
                Picker("", selection: $micDevice) {
                    Text("Default".local).tag("default")
                    ForEach(micList, id: \.self) { device in
                        Text(device.localizedName).tag(device.localizedName)
                    }
                }
                .disabled(!recordMic)
                .padding(.leading, -7.5)
                .frame(width: recordMic ? 84 : 100)
            }
        }
        .padding(.leading, -4)
        .scaleEffect(0.69)
        .padding(.bottom, 4)
        .frame(width: 110)
        .contentShape(Rectangle())
        .onTapGesture {}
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
        .onChange(of: micDevice) { _ in
            if isMounted && isWindowVisible && recordMic { MicPreviewMonitor.shared.refreshDevice() }
        }
        .onAppear {
            isMounted = true
            micList = SCContext.getMicrophone()
            if micList.isEmpty { recordMic = false }
            let list = micList.map { $0.localizedName }
            if !list.contains(micDevice) { micDevice = "default" }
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

/// Incremented for every countdown shown; a countdown only fires while it is still the latest.
var countdownGeneration = 0
/// Incremented for every area-selection session so a closing old toolbar never tears down a newly opened one.
var areaSelectionGeneration = 0
/// Local monitor paired with `areaSelectorScreenMonitor` so hovering our own windows also updates displays.
var areaSelectorLocalScreenMonitor: Any?
/// The open picker window's willClose observer, which reports leaving the picker (main thread).
private var pickerWindowCloseObserver: NSObjectProtocol?
private final class WindowCloseObserverBox: @unchecked Sendable { var token: NSObjectProtocol? }

struct CountdownView: View {
    @State var countdownValue: Int = 00
    @State private var timer: Timer?
    var generation: Int = 0
    /// The recording attempt this countdown starts (statistics).
    var attemptID: String?
    var atEnd: () -> Void

    var body: some View {
        ZStack {
            Color.mypurple.environment(\.colorScheme, .dark)
            Text("\(countdownValue)")
                .font(.system(size: 72))
                .foregroundColor(.white)
                .offset(y: -10)
            Button(action: {
                timer?.invalidate()
                SCContext.nextOutputBase = nil
                SCContext.nextQuiet = false
                SCContext.nextCopyToClipboard = false
                Analytics.recordingCancelled(step: "countdown", reason: "user", id: attemptID)
                for w in NSApp.windows.filter({ $0.title == "Countdown Panel".local }) {
                    w.close()
                    w.contentView = nil
                }
                closeAreaOverlayers()
                PopoverState.shared.isCountingDown = false
                refreshRecordingMainMenu()
            }, label: {
                ZStack {
                    Color.white.opacity(0.2)
                    Text("Cancel").foregroundColor(.white)
                }.frame(width: 120, height: 24)
            })
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .padding(.top, 96)
        }
        .frame(width: 120, height: 120)
        .cornerRadius(10)
        .onAppear{
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
                // 倒计时窗口被别的操作关掉（点菜单栏图标、快捷键开始了别的录制）、被新的倒计时取代，
                // 或者已经有录制在进行：取消，不再自动开始录制
                if generation != countdownGeneration || !countdownPanel.isVisible || SCContext.streamType != nil {
                    timer.invalidate()
                    // Does nothing if the Cancel button or a script already reported it
                    let replaced = generation != countdownGeneration || SCContext.streamType != nil
                    if !replaced {
                        SCContext.nextOutputBase = nil
                        SCContext.nextQuiet = false
                        SCContext.nextCopyToClipboard = false
                    }
                    Analytics.recordingCancelled(step: "countdown", reason: replaced ? "superseded" : "closed", id: attemptID)
                    PopoverState.shared.isCountingDown = countdownPanel.isVisible
                    refreshRecordingMainMenu()
                    return
                }
                if countdownValue > 1 {
                    countdownValue -= 1
                } else {
                    timer.invalidate()
                    for w in NSApp.windows where w.title == "Countdown Panel".local {
                        w.close()
                        w.contentView = nil
                    }
                    PopoverState.shared.isCountingDown = false
                    refreshRecordingMainMenu()
                    atEnd()
                }
            }
        }
        .onDisappear {
            timer?.invalidate()
            timer = nil
            PopoverState.shared.isCountingDown = countdownPanel.isVisible
            refreshRecordingMainMenu()
        }
    }
}


extension AppDelegate {
    /// Shows the area selector on the display under the pointer and keeps it following the
    /// pointer when it moves to another display until the user adjusts the area. Must be called
    /// on the main thread with up-to-date `SCContext.availableContent`.
    func startAreaSelection(size: NSSize = NSSize(width: 600, height: 450), copyToClipboard: Bool = false, quiet: Bool = false) {
        stopAreaSelectorScreenMonitor()
        areaSelectionGeneration += 1
        areaSelectionCopyToClipboard = copyToClipboard
        areaSelectionQuiet = quiet
        guard showAreaSelector(size: size) else { return }
        areaSelectorDisplay = SCContext.getSCDisplayWithMouse()
        if areaSelectorDisplay != nil { Analytics.pickerOpened("area") }
        let handlePointerMove: () -> Void = {
            guard let display = SCContext.getSCDisplayWithMouse(),
                  display != areaSelectorDisplay else { return }
            areaSelectorDisplay = display
            // The old "Start Recording" panel's close handler checks this flag so it
            // won't close the new selector / remove the monitors.
            isSwitchingAreaSelectorScreen = true
            closeAllWindow()
            AppDelegate.shared.showAreaSelector(size: size, display: display)
            isSwitchingAreaSelectorScreen = false
        }
        areaSelectorScreenMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .rightMouseDown, .leftMouseDown, .otherMouseDown]) { _ in
            handlePointerMove()
        }
        areaSelectorLocalScreenMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { event in
            handlePointerMove()
            return event
        }
    }

    /// Moves the area selector to the display under the pointer, with an area of `size`
    /// whose bottom-left corner is at `origin` in that display's coordinates (clamped to
    /// the display). Used when the area is dragged onto another display (#9).
    func moveAreaSelectorToMouseScreen(size: NSSize, origin: NSPoint) {
        guard let display = SCContext.getSCDisplayWithMouse() else { return }
        // User explicitly placed the area on this display: stop auto-following so moving
        // the pointer back to another screen won't wipe the selection.
        stopAreaSelectorScreenMonitor()
        areaSelectorDisplay = display
        isSwitchingAreaSelectorScreen = true
        closeAllWindow()
        showAreaSelector(size: size, origin: origin, display: display)
        isSwitchingAreaSelectorScreen = false
    }
    func stopAreaSelectorScreenMonitor() {
        if let monitor = areaSelectorScreenMonitor {
            NSEvent.removeMonitor(monitor)
            areaSelectorScreenMonitor = nil
        }
        if let monitor = areaSelectorLocalScreenMonitor {
            NSEvent.removeMonitor(monitor)
            areaSelectorLocalScreenMonitor = nil
        }
    }

    /// Closes every area selector window and removes the monitors that belong to it.
    func closeAreaSelection() {
        // Left without starting (after Start the session has already ended)
        Analytics.pickerClosed("area")
        areaSelectionCopyToClipboard = false
        areaSelectionQuiet = false
        for w in NSApp.windows.filter({ $0.title == "Area Selector".local || $0.title == "Start Recording".local }) {
            if w.isVisible { w.close() }
            w.contentView = nil
        }
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        stopAreaSelectorScreenMonitor()
    }

    @discardableResult
    func showAreaSelector(size: NSSize, noPanel: Bool = false, origin: NSPoint? = nil, display: SCDisplay? = nil) -> Bool {
        guard let scDisplay = display ?? SCContext.getSCDisplayWithMouse() else { return false }
        guard let screen = scDisplay.nsScreen else { return false }
        let screenshotWindow = ScreenshotWindow(contentRect: screen.frame, backing: .buffered, defer: false, size: size, force: noPanel, origin: origin)
        screenshotWindow.title = "Area Selector".local
        screenshotWindow.orderFrontRegardless()
        if !noPanel {
            screenshotWindow.makeKey()
        }
        if !noPanel {
            var wX = (screen.frame.width - 830) / 2 + screen.frame.minX
            var wY = screen.visibleFrame.minY + 80
            // Reopen where the user last dragged it on this display (#8), kept on screen
            if let saved = savedPanelOrigin(forKey: areaPanelOriginKey, on: screen, size: NSSize(width: 830, height: 90)) {
                wX = saved.x
                wY = saved.y
            }
            let contentView = NSHostingView(rootView: AreaSelector(
                screen: scDisplay,
                generation: areaSelectionGeneration,
                copyToClipboard: areaSelectionCopyToClipboard,
                quiet: areaSelectionQuiet
            ))
            contentView.frame = NSRect(x: wX, y: wY, width: 830, height: 90)
            contentView.focusRingType = .none
            let areaPanel = NSPanel(contentRect: contentView.frame, styleMask: [.fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
            areaPanel.collectionBehavior = [.canJoinAllSpaces]
            areaPanel.setFrame(contentView.frame, display: true)
            areaPanel.level = .screenSaver
            areaPanel.title = "Start Recording".local
            areaPanel.contentView = contentView
            areaPanel.backgroundColor = .clear
            areaPanel.titleVisibility = .hidden
            areaPanel.isReleasedWhenClosed = false
            areaPanel.hidesOnDeactivate = false
            areaPanel.titlebarAppearsTransparent = true
            areaPanel.isMovableByWindowBackground = true
            //areaPanel.setFrameOrigin(NSPoint(x: wX, y: wY))
            areaPanel.orderFront(self)
        }
        return true
    }
    
    /// A recording toolbar's saved position on `screen` (global coordinates), moved so a
    /// panel of `size` stays inside the visible area. Stored under `key` per display,
    /// relative to the display's origin (#8).
    func savedPanelOrigin(forKey key: String, on screen: NSScreen, size: NSSize) -> NSPoint? {
        guard let id = screen.displayID,
              let saved = ud.dictionary(forKey: key)?[String(id)] as? String else { return nil }
        let offset = NSPointFromString(saved)
        let visible = screen.visibleFrame
        return NSPoint(x: min(max(screen.frame.minX + offset.x, visible.minX), visible.maxX - size.width),
                       y: min(max(screen.frame.minY + offset.y, visible.minY), visible.maxY - size.height))
    }

    /// Remembers where the toolbar `panel` now is under `key`, for the display it is on (#8).
    func savePanelOrigin(_ panel: NSWindow, forKey key: String) {
        guard let screen = panel.screen, let id = screen.displayID else { return }
        let offset = NSPoint(x: panel.frame.minX - screen.frame.minX, y: panel.frame.minY - screen.frame.minY)
        var all = ud.dictionary(forKey: key) ?? [:]
        all[String(id)] = NSStringFromPoint(offset)
        ud.set(all, forKey: key)
    }

    /// `seconds` overrides the Delay Before Recording setting (a script's --no-countdown).
    func createCountdownPanel(screen: SCDisplay, seconds: Int? = nil, action: @escaping () -> Void) {
        guard let nsScreen = screen.nsScreen else {
            closeAreaOverlayers()
            Analytics.startFailed(step: "content", type: nil, reason: "targetUnavailable")
            return
        }
        createCountdownPanel(nsScreen: nsScreen, seconds: seconds, action: action)
    }

    /// Shows the countdown panel on `nsScreen` (or runs `action` immediately when delay is 0).
    func createCountdownPanel(nsScreen screen: NSScreen, seconds: Int? = nil, action: @escaping () -> Void) {
        let countdown = seconds ?? ud.integer(forKey: "countdown")
        if countdown <= 0 {
            action()
        } else {
            let wX = (screen.frame.width - 120) / 2 + screen.frame.minX
            let wY = (screen.frame.height - 120) / 2 + screen.frame.minY
            let frame =  NSRect(x: wX, y: wY, width: 120, height: 120)
            countdownGeneration += 1
            Analytics.countdownShown()
            let contentView = NSHostingView(rootView: CountdownView(countdownValue: countdown, generation: countdownGeneration,
                                                                    attemptID: Analytics.pendingRequestID, atEnd: action))
            contentView.frame = frame
            countdownPanel.contentView = contentView
            countdownPanel.setFrame(frame, display: true)
            countdownPanel.makeKeyAndOrderFront(self)
            PopoverState.shared.isCountingDown = true
            refreshRecordingMainMenu()
        }
    }
    
    /// Opens a Screen / App / Window picker if Screen Recording permission is granted,
    /// otherwise opens the full interactive permission guide instead of a dead-end empty picker.
    func openPickerWindow(view: some View, title: String) {
        guard CGPreflightScreenCaptureAccess() else {
            showScreenPermissionGuide()
            return
        }
        createNewWindow(view: view, title: title)
    }

    func createNewWindow(view: some View, title: String, random: Bool = false, only: Bool = true) {
        guard let screen = SCContext.getScreenWithMouse() else { return }
        if only { closeAllWindow() }
        // The recording pickers (statistics)
        let picker: String? = title == "Screen Selector".local ? "screen"
            : title == "App Selector".local ? "application"
            : title == "Window Selector".local ? "window" : nil
        var seed = 0.0
        if random { seed = CGFloat(Int(arc4random_uniform(401)) - 200) }
        let wX = (screen.frame.width - 780) / 2 + seed + screen.frame.minX
        let wY = (screen.frame.height - 555) / 2 + 100 + seed + screen.frame.minY
        let contentView = NSHostingView(rootView: view)
        contentView.frame = NSRect(x: wX, y: wY, width: 780, height: 555)
        let window = NSWindow(contentRect: contentView.frame, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = title
        window.contentView = contentView
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(self)
        window.orderFrontRegardless()
        // Always clear `contentView` on close (including VideoTrimmerView) so SwiftUI views,
        // AVPlayerView, AVAsset, and NotificationCenter observers are never leaked.
        let cleanupBox = WindowCloseObserverBox()
        cleanupBox.token = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak window] _ in
            if let obs = cleanupBox.token {
                NotificationCenter.default.removeObserver(obs)
                cleanupBox.token = nil
            }
            DispatchQueue.main.async { window?.contentView = nil }
        }
        if let picker {
            let selectionID = Analytics.pickerOpened(picker)
            // One picker window at a time: the previous one's observer isn't needed any more
            // (opening this picker already ended its session)
            if let old = pickerWindowCloseObserver { NotificationCenter.default.removeObserver(old) }
            pickerWindowCloseObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in
                Analytics.pickerClosed(picker, selectionID: selectionID)
                if let obs = pickerWindowCloseObserver {
                    NotificationCenter.default.removeObserver(obs)
                    pickerWindowCloseObserver = nil
                }
            }
        }
    }
}

extension View {
    func needScale() -> some View {
        if #available(macOS 14, *) {
            return self.scaleEffect(0.8).padding(.leading, -4)
        } else {
            return self
        }
    }
}


/*#Preview {
    ContentView()
}
*/
