//
//  StatusBarItem.swift
//  TinyRecorder
//
//  Created by apple on 2024/4/16.
//

import SwiftUI
import AppKit

/// macOS 27 regression workaround.
///
/// The whole menu bar item is a SwiftUI view hosted inside `statusBarItem.button`. Since
/// macOS 27 every mouse event delivered inside the status item's window reports
/// `locationInWindow` as the *centre* of that window, wherever the pointer really is.
/// SwiftUI hit-tests that single fixed point, so only the control sitting in the middle of
/// the item can ever be activated: the stop / pause / camera buttons of the recording bar
/// receive the press only if they happen to be centred, and in practice clicks do nothing.
/// Hover is unaffected, which is why the item still highlights and looks functional.
///
/// The click itself is not lost: the events do arrive at the status item's window, hover
/// and tracking areas still work, and `NSEvent.mouseLocation` is exact. Only the position
/// reported by the event is wrong, so the cheapest repair is to rebuild those events with
/// the real pointer position before AppKit dispatches them. On earlier systems the two
/// already agree and the event is returned untouched.
func installStatusBarEventLocationFix() {
    // Only macOS 27+ is affected; leave older systems completely untouched.
    guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27 else { return }
    NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { event in
        guard event.type == .leftMouseDown || event.type == .leftMouseDragged || event.type == .leftMouseUp,
              let window = event.window,
              window === statusBarItem?.button?.window else { return event }

        // Real pointer position in Cocoa global coordinates (bottom-left origin).
        // Must be NSEvent.mouseLocation: on macOS 27 the event's own position, including
        // `event.cgEvent?.location`, carries the same bogus window-centre point as
        // `locationInWindow`. Using it (v1.7.15/v1.7.16) made this fix a no-op and the
        // stop / pause buttons unclickable again.
        let screenPoint = NSEvent.mouseLocation
        let inWindow = window.frame.insetBy(dx: -1, dy: -1).contains(screenPoint)
        // On mouse-down, only rewrite clicks that actually begin inside the status item window.
        // On drag / mouse-up, always convert the real pointer position (unclamped when outside)
        // so dragging off a button and releasing cancels the click instead of delivering macOS 27's
        // bogus window-centre point.
        if event.type == .leftMouseDown {
            guard inWindow else { return event }
        }

        var real = window.convertPoint(fromScreen: screenPoint)
        if inWindow {
            real.x = min(max(real.x, 0), window.frame.width - 1)
            real.y = min(max(real.y, 0), window.frame.height - 1)
        }
        let reported = event.locationInWindow
        guard abs(real.x - reported.x) > 0.5 || abs(real.y - reported.y) > 0.5 else { return event }

        return NSEvent.mouseEvent(with: event.type,
                                  location: real,
                                  modifierFlags: event.modifierFlags,
                                  timestamp: event.timestamp,
                                  windowNumber: event.windowNumber,
                                  context: nil,
                                  eventNumber: event.eventNumber,
                                  clickCount: event.clickCount,
                                  pressure: event.pressure) ?? event
    }
}

/// Time at which the status item was first seen occluded (nil while visible).
/// Used to debounce the fallback "Recording Controller" panel so it does not
/// flicker when the occlusion state toggles briefly.
private var statusBarOccludedSince: Date?

class PopoverState: ObservableObject {
    static let shared = PopoverState()
    @Published var isShowing: Bool = false
    @Published var isPaused: Bool = false
    @Published var isMicMuted: Bool = false
    @Published var streamType: StreamType? = nil
    @Published var hasMic: Bool = false
    @Published var isCountingDown: Bool = false
    /// Keeps the floating Recording Controller open when summoned by the user (Dock / menu)
    /// even if the menu bar status item is visible. Cleared when the recording stops.
    var isControlPanelPinned: Bool = false
}

struct StatusBarItem: View {
    /// When hosted inside the floating Recording Controller, always keep the stop / pause
    /// buttons visible instead of requiring hover in mini mode.
    let alwaysShowControls: Bool

    init(alwaysShowControls: Bool = false) {
        self.alwaysShowControls = alwaysShowControls
    }
    @State private var deviceWindowIsShowing = true
    @State private var isMainMenuShowing = false
    @State private var isCameraPopoverShowing = false
    @State private var isHovering = false
    @State private var recordingLength = "00:00"
    //@State private var isPassed = SCContext.isPaused
    @StateObject private var popoverState = PopoverState.shared
    @ObservedObject private var sparkleDelegate = SparkleUpdaterDelegate.shared
    //@NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @AppStorage("miniStatusBar") private var miniStatusBar: Bool = false
    //@AppStorage("highlightMouse") private var highlightMouse: Bool = false
    private var appDelegate = AppDelegate.shared
    private var useMiniBar: Bool { miniStatusBar && !alwaysShowControls }
    
    var body: some View {
        HStack(spacing: 0) {
            if SCContext.streamType != nil {
                ZStack {
                    Rectangle()
                        .fill(Color.mypurple)
                        .shadow(color: .black.opacity(0.3), radius: 4)
                        .cornerRadius(4)
                    if alwaysShowControls {
                        WindowDragArea()
                    }
                    HStack(spacing: 4) {
                        if useMiniBar {
                            if isHovering {
                                Button(action: {
                                    stopActiveRecording()
                                }, label: {
                                    ZStack {
                                        Image(systemName: "circle.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.red)
                                            .frame(width: 10, alignment: .center)
                                        Image(systemName: "stop.circle.fill")
                                            .font(.system(size: 16))
                                            .foregroundStyle(.white)
                                            .frame(width: 16, alignment: .center)
                                    }
                                }).buttonStyle(.plain)
                                    .help("Stop Recording".local)
                                    .accessibilityLabel(Text("Stop Recording".local))
                                if SCContext.streamType != .idevice {
                                    Button(action: {
                                        if SCContext.stream != nil { SCContext.pauseRecording() }
                                    }, label: {
                                        Image(systemName: popoverState.isPaused ? "play.circle.fill" : "pause.circle.fill")
                                            .font(.system(size: 16))
                                            .foregroundStyle(.white)
                                            .frame(width: 16, alignment: .center)
                                    }).buttonStyle(.plain)
                                        .help((popoverState.isPaused ? "Resume Recording" : "Pause Recording").local)
                                        .accessibilityLabel(Text((popoverState.isPaused ? "Resume Recording" : "Pause Recording").local))
                                    if SCContext.recMic {
                                        LiveMicControlView(isMuted: popoverState.isMicMuted, isPaused: popoverState.isPaused, showBars: false)
                                    }
                                } else {
                                    Button(action:{
                                        DispatchQueue.main.async {
                                            if deviceWindow.isVisible { deviceWindow.close() } else { deviceWindow.orderFront(nil) }
                                            deviceWindowIsShowing = deviceWindow.isVisible
                                        }
                                    }, label: {
                                        Image(systemName: "eye.circle.fill")
                                            .font(.system(size: 16))
                                            .foregroundStyle(.white)
                                            .frame(width: 16, alignment: .center)
                                            .opacity(deviceWindowIsShowing ? 1 : 0.7)
                                    }).buttonStyle(.plain)
                                        .help("Toggle Mobile Device Window".local)
                                        .accessibilityLabel(Text("Toggle Mobile Device Window".local))
                                }
                                if SCContext.streamType != .systemaudio && SCContext.streamType != .idevice && SCContext.streamType != .window {
                                    Button(action:{
                                        isCameraPopoverShowing = true
                                    }, label: {
                                        Image(systemName: "camera.circle.fill")
                                            .font(.system(size: 16))
                                            .foregroundStyle(.white)
                                            .frame(width: 16, alignment: .center)
                                    }).buttonStyle(.plain)
                                        .help("Camera Overlay".local)
                                        .accessibilityLabel(Text("Camera Overlay".local))
                                }
                            } else {
                                Text(recordingLength)
                                    .foregroundStyle(.white)
                                    .font(.system(size: 15).monospaced())
                                    .offset(x: 0.5)
                            }
                        } else {
                            Group {
                                Button(action: {
                                    stopActiveRecording()
                                }, label: {
                                    ZStack {
                                        Image(systemName: "circle.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.red)
                                            .frame(width: 10, alignment: .center)
                                        Image(systemName: "stop.circle.fill")
                                            .font(.system(size: 16))
                                            .foregroundStyle(.white)
                                            .frame(width: 16, alignment: .center)
                                    }
                                }).buttonStyle(.plain)
                                    .help("Stop Recording".local)
                                    .accessibilityLabel(Text("Stop Recording".local))
                                if SCContext.streamType != .idevice {//&& SCContext.streamType != .systemaudio {
                                    Button(action: {
                                        if SCContext.stream != nil { SCContext.pauseRecording() }
                                    }, label: {
                                        Image(systemName: popoverState.isPaused ? "play.circle.fill" : "pause.circle.fill")
                                            .font(.system(size: 16))
                                            .foregroundStyle(.white)
                                            .frame(width: 16, alignment: .center)
                                    }).buttonStyle(.plain)
                                        .help((popoverState.isPaused ? "Resume Recording" : "Pause Recording").local)
                                        .accessibilityLabel(Text((popoverState.isPaused ? "Resume Recording" : "Pause Recording").local))
                                    if SCContext.recMic {
                                        LiveMicControlView(isMuted: popoverState.isMicMuted, isPaused: popoverState.isPaused, showBars: true)
                                    }
                                }
                                Text(recordingLength)
                                    .foregroundStyle(.white)
                                    .font(.system(size: 15).monospaced())
                                    .offset(x: 0.5)
                            }
                        }
                    }
                }
                .padding([.leading,.trailing], 4)
                .popover(isPresented: $isCameraPopoverShowing, arrowEdge: .bottom) {
                    CameraPopoverView(closePopover: { isCameraPopoverShowing = false })
                }
                .onReceive(updateTimer) { _ in
                    recordingLength = SCContext.getRecordingLength()
                    if SCContext.streamType == .idevice {
                        deviceWindowIsShowing = deviceWindow.isVisible
                    }
                    // 按实际录制时长（不含暂停）判断自动停止；暂停期间不会触发
                    if SCContext.autoStop > 0 && !SCContext.isPaused && SCContext.timePassed / 60 >= CGFloat(SCContext.autoStop) {
                        stopActiveRecording(reason: "autoStop")
                    }
                    guard !alwaysShowControls else { return }
                    if let statusWindow = statusBarItem.button?.window {
                        let visible = statusWindow.occlusionState.contains(.visible)
                            && statusWindow.screen?.frame.contains(statusWindow.frame) == true
                        if visible {
                            statusBarOccludedSince = nil
                            if !popoverState.isControlPanelPinned {
                                closeRecordingController()
                            }
                            return
                        }
                        // The user can turn the on-screen controller off completely (#250)
                        if !ud.bool(forKey: "showFloatingController") {
                            if !popoverState.isControlPanelPinned && controlPanel.isVisible {
                                closeRecordingController()
                            }
                            return
                        }
                        // Debounce: only show the fallback panel after the status item has
                        // stayed occluded for about a second.
                        let now = Date()
                        if statusBarOccludedSince == nil { statusBarOccludedSince = now }
                        if now.timeIntervalSince(statusBarOccludedSince ?? now) < 0.9 { return }
                        if SCContext.streamType != nil && !visible && !(NSApp.windows.first(where: { $0.title == "Recording Controller".local })?.isVisible ?? false) {
                            showRecordingController(pinned: false)
                        }
                    }
                }
                if !useMiniBar {
                    if SCContext.streamType != .systemaudio {
                        if SCContext.streamType != .idevice {
                            if SCContext.streamType != .window {
                                Button(action:{
                                    isCameraPopoverShowing = true
                                }, label: {
                                    ZStack {
                                        Rectangle()
                                            .fill(SCContext.isCameraRunning() ? Color.mygreen : .gray)
                                            .shadow(color: .black.opacity(0.3), radius: 4)
                                            .cornerRadius(4)
                                        Image("camera")
                                            .foregroundStyle(.white)
                                    }.frame(width: 36).padding([.leading,.trailing], 4)
                                }).buttonStyle(.plain)
                                    .help("Camera Overlay".local)
                                    .accessibilityLabel(Text("Camera Overlay".local))
                            }
                        } else {
                            Button(action:{
                                DispatchQueue.main.async {
                                    if deviceWindow.isVisible { deviceWindow.close() } else { deviceWindow.orderFront(nil) }
                                    deviceWindowIsShowing = deviceWindow.isVisible
                                }
                            }, label: {
                                ZStack {
                                    Rectangle()
                                        .fill(deviceWindowIsShowing ? Color.myblue : .gray.opacity(0.7))
                                        .shadow(color: .black.opacity(0.3), radius: 4)
                                        .cornerRadius(4)
                                    Image(systemName: "apps.ipad")
                                        .font(.system(size: 16))
                                        .foregroundStyle(.white)
                                }.frame(width: 36).padding([.leading,.trailing], 4)
                            })
                            .buttonStyle(.plain)
                            .help("Toggle Mobile Device Window".local)
                            .accessibilityLabel(Text("Toggle Mobile Device Window".local))
                        }
                    }
                }
            } else if ud.bool(forKey: "showMenubar") {
                Button(action: {
                    popoverState.isShowing = true
                }, label: {
                    ZStack {
                        Color.white.opacity(0.0001)
                        Image("TinyRecorderMenuBar")
                            .renderingMode(.template)
                            .frame(width: 18, height: 18)
                            .overlay(alignment: .topTrailing) {
                                if sparkleDelegate.pendingUpdateVersion != nil {
                                    Circle()
                                        .fill(Color.accentColor)
                                        .frame(width: 5, height: 5)
                                        .offset(x: 2, y: 1)
                                }
                            }
                    }
                })
                .buttonStyle(.plain)
                .accessibilityLabel(Text("TinyRecorder"))
                .popover(isPresented: $popoverState.isShowing, arrowEdge: .bottom) {
                    if #available(macOS 13, *) {
                        ContentViewNew().onAppear {
                            closeAllWindow()
                            Analytics.recordingSource = "menuBar"
                        }
                    } else {
                        ContentView(fromStatusBar: true)
                            .onAppear{
                                closeAllWindow()
                                Analytics.recordingSource = "menuBar"
                                if isMacOS12 { NSApp.activate(ignoringOtherApps: true) }
                            }
                    }
                }
            }
        }
        .onChange(of: popoverState.streamType) { newValue in
            if newValue == nil {
                statusBarOccludedSince = nil
                isCameraPopoverShowing = false
            }
        }
        .onHover { hovering in
            isHovering = hovering
            hideMousePointer = hovering
            hideScreenMagnifier = hovering
        }
    }
}

/// Closes the floating Recording Controller and drops its SwiftUI hosting view so its
/// 0.5s updateTimer subscription does not keep firing while hidden.
func closeRecordingController() {
    if controlPanel.isVisible { controlPanel.close() }
    controlPanel.contentView = nil
}

/// Shows (or brings to front) the floating Recording Controller window.
/// When `pinned` is true (summoned from Dock or menu), it stays visible until recording ends
/// even if the menu bar status item is not occluded.
func showRecordingController(pinned: Bool) {
    guard SCContext.streamType != nil else { return }
    if pinned {
        PopoverState.shared.isControlPanelPinned = true
    }
    guard let screen = SCContext.getScreenWithMouse() ?? NSScreen.main ?? NSScreen.screens.first else { return }
    let width = getStatusBarWidth(forceExpanded: true)
    let wX = (screen.frame.width - width) / 2 + screen.frame.minX
    let topEdge = min(screen.visibleFrame.maxY, screen.frame.maxY - screen.safeAreaInsets.top)
    let wY = topEdge - 28
    let frame = NSRect(x: wX, y: wY, width: width, height: 24)
    if !controlPanel.isVisible {
        let contentView = NSHostingView(rootView: StatusBarItem(alwaysShowControls: true))
        contentView.frame = NSRect(origin: .zero, size: frame.size)
        controlPanel.setFrame(frame, display: true)
        controlPanel.contentView = contentView
    } else if abs(controlPanel.frame.width - width) > 0.5 {
        let resized = NSRect(x: controlPanel.frame.minX, y: controlPanel.frame.minY, width: width, height: 24)
        controlPanel.setFrame(resized, display: true)
        controlPanel.contentView?.frame = NSRect(origin: .zero, size: resized.size)
    }
    controlPanel.orderFrontRegardless()
}

func updateStatusBar() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
        if SCContext.streamType == nil {
            statusBarOccludedSince = nil
            if !ud.bool(forKey: "showMenubar") {
                statusBarItem.isVisible = false
                return
            }
        }
        guard let button = statusBarItem.button else { return }
        //let width = SCContext.streamType == nil ? 36 : ((SCContext.streamType == .idevice || SCContext.streamType == .systemaudio) ? 138 : 158)
        let iconView = NSHostingView(rootView: StatusBarItem().padding(.top, isMacOS14 ? -2 : -1))
        iconView.frame = NSRect(x: 0, y: 1, width: getStatusBarWidth(), height: isMacOS14 ? 22 : 21)
        button.subviews = [iconView]
        button.frame = iconView.frame
        button.setAccessibilityLabel("TinyRecorder")
        statusBarItem.isVisible = true
    }
}

/// Isolated 12 Hz microphone mute toggle and mini level meter backed by TimelineView so
/// parent timer redraws never thrash RunLoop timers and muted/paused states use zero wakeups.
private struct LiveMicControlView: View {
    let isMuted: Bool
    let isPaused: Bool
    let showBars: Bool

    private var isActive: Bool { !isMuted && !isPaused }

    var body: some View {
        if isActive {
            TimelineView(.periodic(from: .now, by: 1.0 / 12.0)) { _ in
                LiveMicControlBody(
                    isMuted: false,
                    showBars: showBars,
                    litBars: quantizedBars(AudioLevelMonitor.shared.readLiveLevel()),
                    isHot: AudioLevelMonitor.shared.readLiveLevel() > 0.85
                )
            }
        } else {
            LiveMicControlBody(isMuted: isMuted, showBars: showBars, litBars: 0, isHot: false)
        }
    }

    private func quantizedBars(_ level: Float) -> Int {
        if level >= 0.66 { return 3 }
        if level >= 0.36 { return 2 }
        if level >= 0.06 { return 1 }
        return 0
    }
}

private struct LiveMicControlBody: View, Equatable {
    let isMuted: Bool
    let showBars: Bool
    let litBars: Int
    let isHot: Bool

    var body: some View {
        HStack(spacing: 3) {
            Button(action: {
                SCContext.toggleMicrophoneMute()
            }, label: {
                Image(systemName: isMuted ? "mic.slash.circle.fill" : "mic.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(isMuted ? .red : (!showBars && litBars > 0 ? .green : .white))
                    .frame(width: 16, alignment: .center)
            })
            .buttonStyle(.plain)
            .help((isMuted ? "Unmute Microphone" : "Mute Microphone").local)
            .accessibilityLabel(Text((isMuted ? "Unmute Microphone" : "Mute Microphone").local))
            if showBars {
                HStack(alignment: .bottom, spacing: 1.5) {
                    ForEach(0..<3, id: \.self) { idx in
                        let lit = idx < litBars
                        let barHeight: CGFloat = CGFloat(4 + idx * 3)
                        let activeColor: Color = (idx == 2 && isHot) ? .yellow : .green
                        RoundedRectangle(cornerRadius: 1)
                            .fill(lit ? activeColor : Color.white.opacity(0.28))
                            .frame(width: 2.5, height: barHeight)
                    }
                }
                .frame(width: 10, height: 12, alignment: .bottom)
                .accessibilityHidden(true)
            }
        }
    }
}
