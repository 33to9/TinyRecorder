//
//  WindowHighlighter.swift
//  Topit
//
//  Created by apple on 2024/11/26.
//

import SwiftUI
import ScreenCaptureKit

struct CoverView: View {
    var body: some View {
        Color.clear.overlay { Rectangle().stroke(.blue, lineWidth: 5) }
    }
}

struct HighlightMask: View {
    let app: String
    let title: String
    let windowID: Int
    @State var color: Color = .blue
    @State private var isResolving = false

    var body: some View {
        color
            .opacity(0.2)
            .cornerRadius(10)
            .help(title.isEmpty ? app : "\(app) - \(title)")
            .onPressGesture {
                guard !isResolving else { return }
                isResolving = true
                let gen = WindowHighlighter.shared.selectionGeneration
                WindowHighlighter.shared.resolveSCWindow(withID: UInt32(windowID)) { w in
                    isResolving = false
                    guard gen == WindowHighlighter.shared.selectionGeneration,
                          WindowHighlighter.shared.targetWindowID == windowID else { return }
                    if let w, let d = SCContext.getSCDisplayWithMouse() {
                        WindowHighlighter.shared.stopMouseMonitor()
                        Analytics.pickerTargetSelected(WindowHighlighter.shared.pickerKind)
                        // A panel of its own rather than a sheet on this mask: a sheet can't be
                        // moved away from the window it covers (#8)
                        WindowHighlighter.shared.showStartBar(window: w, display: d)
                        return
                    }
                    color = .red
                    withAnimation(.easeInOut(duration: 0.6)) { color = .blue }
                }
            }
    }
}

/// The toolbar (Cancel, options, Start) shown after clicking a window to record it or its area.
struct WindowStartBar: View {
    let window: SCWindow
    let display: SCDisplay
    var appDelegate = AppDelegate.shared
    @State private var isPopoverShowing = false
    @State private var autoStop = 0

    static let size = NSSize(width: 760, height: 90)

    var body: some View {
        ZStack {
            Color(nsColor: NSColor.windowBackgroundColor)
                .cornerRadius(10)
            // Dragging the toolbar's empty space moves it (#8)
            WindowDragArea().cornerRadius(10)
            HStack(spacing: 4) {
                Button(action: {
                    WindowHighlighter.shared.startBar?.close()
                }, label: {
                    VStack{
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(.gray)
                        Text("Cancel")
                            .foregroundStyle(.secondary)
                            .font(.system(size: 12))
                    }
                }).buttonStyle(.plain)
                Spacer()
                OptionsView(isSystemWideAudio: WindowHighlighter.shared.Mode == 2)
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
                }).buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
        }
        .focusable(false)
        .frame(width: WindowStartBar.size.width, height: WindowStartBar.size.height)
    }

    func startRecording() {
        let mode = WindowHighlighter.shared.Mode
        // Before closing the toolbar, so the picker session ends as started rather than closed
        Analytics.recordingRequested(mode == 2 ? .screenarea : .window, picker: WindowHighlighter.shared.pickerKind)
        closeAllWindow()
        switch mode {
        case 2:
            guard let nsScreen = display.nsScreen else {
                Analytics.startFailed(step: "content", type: .screenarea, reason: "targetUnavailable")
                return
            }
            var area = CGRectTransform(cgRect: window.frame)
            // 窗口跨屏或部分在屏幕外时，只录它在这块屏幕上的部分（超出显示器的区域无法录制）
            let local = NSRect(x: area.origin.x - nsScreen.frame.minX, y: area.origin.y - nsScreen.frame.minY, width: area.width, height: area.height)
                .intersection(NSRect(origin: .zero, size: nsScreen.frame.size))
            guard !local.isNull, local.width >= 2, local.height >= 2 else {
                Analytics.startFailed(step: "content", type: .screenarea, reason: "targetUnavailable")
                return
            }
            SCContext.screenArea = local
            area = NSRect(x: local.origin.x + nsScreen.frame.minX, y: local.origin.y + nsScreen.frame.minY, width: local.width, height: local.height)
            let frame = NSRect(x: Int(area.origin.x - 3),
                               y: Int(area.origin.y - 3),
                               width: Int(area.width + 6), height: Int(area.height + 6))
            let dashWindow = NSWindow(contentRect: frame, styleMask: [.fullSizeContentView], backing: .buffered, defer: false)
            dashWindow.hasShadow = false
            dashWindow.level = .screenSaver
            dashWindow.ignoresMouseEvents = true
            dashWindow.isReleasedWhenClosed = false
            dashWindow.title = "Area Overlayer".local
            dashWindow.backgroundColor = NSColor.clear
            dashWindow.contentView = NSHostingView(rootView: DashWindow())
            dashWindow.orderFront(self)
            appDelegate.createCountdownPanel(screen: display) {
                SCContext.autoStop = autoStop
                appDelegate.prepRecord(type: "area", screens: display, windows: nil, applications: nil)
            }
        default:
            appDelegate.createCountdownPanel(screen: display) {
                SCContext.autoStop = autoStop
                appDelegate.prepRecord(type: "window" , screens: display, windows: [window], applications: nil)
            }
        }
    }
}

class WindowHighlighter {
    static let shared = WindowHighlighter()
    var mouseMonitor: Any?
    var mouseMonitorL: Any?
    var keyMonitorL: Any?
    var targetWindowID: Int?
    var selectionGeneration: Int = 0
    var mask: EscPanel?
    /// The Start toolbar for the clicked window (see showStartBar)
    var startBar: EscPanel?
    private var startBarObservers: [NSObjectProtocol] = []
    var Mode: Int = 1
    /// Picker name in the statistics: click a window to record it (mode 1) or its area (mode 2).
    var pickerKind: String { Mode == 2 ? "windowArea" : "windowClick" }
    
    func registerMouseMonitor(mode: Int = 1) {
        stopMouseMonitor(closeMask: true)
        selectionGeneration += 1
        closeAllWindow()
        targetWindowID = nil
        mask?.close()
        mask = nil
        Mode = mode
        Analytics.pickerOpened(pickerKind)
        // Show one-time guidance BEFORE installing Screen Covers and event monitors so the
        // modal alert doesn't fight the highlight overlays.
        let message: String
        let id: String
        switch mode {
        case 2:
            id = "qr.how-to-select.note2"
            message = "Click on a window to select its area\nor press Esc to cancel.".local
        default:
            message = "Click the window you want to record\nor press Esc to cancel.".local
            id = "qr.how-to-select.note"
        }
        tips(message, id: id)
        
        for screen in NSScreen.screens {
            let cover = EscPanel(contentRect: screen.frame, styleMask: [.nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
            cover.contentView = NSHostingView(rootView: CoverView())
            cover.level = .statusBar
            cover.sharingType = .none
            cover.backgroundColor = .clear
            cover.ignoresMouseEvents = true
            cover.isReleasedWhenClosed = false
            cover.hidesOnDeactivate = false
            cover.collectionBehavior = [.canJoinAllSpaces, .stationary]
            cover.title = "Screen Cover"
            cover.orderFront(self)
        }
        
        if mouseMonitor == nil {
            mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { _ in self.updateMask() }
        }
        if mouseMonitorL == nil {
            mouseMonitorL = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { event in
                self.updateMask()
                return event
            }
        }
        // Esc must cancel the selection even when no window is highlighted (no mask panel
        // to receive cancelOperation): keep a cover panel key and watch for Esc.
        if keyMonitorL == nil {
            keyMonitorL = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
                if event.keyCode == 53 && !event.isARepeat {
                    Analytics.pickerClosed(self.pickerKind)
                    self.stopMouseMonitor(closeMask: true)
                    return nil
                }
                return event
            }
        }
        makeCoverKeyIfNeeded()
    }

    /// Makes a "Screen Cover" panel key when none of our windows is, so Esc reaches us.
    private func makeCoverKeyIfNeeded() {
        if NSApp.keyWindow != nil { return }
        let covers = NSApp.windows.filter({ $0.title == "Screen Cover" && $0.isVisible })
        let mouse = NSEvent.mouseLocation
        let cover = covers.first(where: { $0.frame.contains(mouse) }) ?? covers.first
        cover?.makeKey()
    }
        
    func stopMouseMonitor(closeMask: Bool = false) {
        selectionGeneration += 1
        targetWindowID = nil
        let closeCovers = {
            if closeMask, let currentMask = self.mask {
                self.mask = nil
                currentMask.close()
                currentMask.contentView = nil
            }
            for w in NSApp.windows.filter({ $0.title == "Screen Cover" || (closeMask && $0.title == "Mask Window") }) {
                w.close()
                w.contentView = nil
            }
        }
        if Thread.isMainThread { closeCovers() } else { DispatchQueue.main.async(execute: closeCovers) }
        if let monitor = mouseMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMonitor = nil
        }
        if let monitor = mouseMonitorL {
            NSEvent.removeMonitor(monitor)
            mouseMonitorL = nil
        }
        if let monitor = keyMonitorL {
            NSEvent.removeMonitor(monitor)
            keyMonitorL = nil
        }
    }
    
    func updateMask() {
        let hideSelf = ud.bool(forKey: "hideSelf")
        guard let targetWindow = getWindowUnderMouse(),
              let app = targetWindow["kCGWindowOwnerName"] as? String,
              let windowID = targetWindow["kCGWindowNumber"] as? Int else {
            mask?.close()
            mask?.contentView = nil
            mask = nil
            targetWindowID = nil
            makeCoverKeyIfNeeded()
            return
        }
        let targetTitle = targetWindow["kCGWindowName"] as? String ?? ""
        let isOwnOverlay = (app == Bundle.main.appName) && (
            windowID == mask?.windowNumber
            || windowID == startBar?.windowNumber
            || targetTitle == "Screen Cover"
            || targetTitle == "Area Overlayer".local
            || targetTitle == "Countdown Panel".local
        )
        guard !(hideSelf && app == Bundle.main.appName), !isOwnOverlay else {
            mask?.close()
            mask?.contentView = nil
            mask = nil
            targetWindowID = nil
            makeCoverKeyIfNeeded()
            return
        }
        
        if targetWindowID != windowID {
            mask?.close()
            mask?.contentView = nil
            targetWindowID = windowID
            createMaskWindow(window: targetWindow)
        }
    }
    
    func createMaskWindow(window: [String: Any]) {
        guard let windowID = targetWindowID, let frame = getCGWindowFrame(window: window) else { return }
        let app = window["kCGWindowOwnerName"] as? String ?? ""
        let title = window["kCGWindowName"] as? String ?? ""
        
        mask = EscPanel(contentRect: CGRectTransform(cgRect: frame),
                        styleMask: [.nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
        let contentView = NSHostingView(rootView: HighlightMask(app: app, title: title, windowID: windowID))
        mask?.contentView = contentView
        mask?.title = "Mask Window"
        mask?.hasShadow = false
        mask?.sharingType = .none
        mask?.backgroundColor = .clear
        mask?.titleVisibility = .hidden
        mask?.isMovableByWindowBackground = false
        mask?.isReleasedWhenClosed = false
        mask?.hidesOnDeactivate = false
        mask?.collectionBehavior = [.canJoinAllSpaces, .transient]
        mask?.setFrame(CGRectTransform(cgRect: frame), display: true)
        mask?.order(.above, relativeTo: windowID)
        mask?.makeKey()
    }
    
    /// Shows the movable Start toolbar for the clicked window. It opens where it was last
    /// dragged on this display, or else at the top of the window like the sheet it replaces.
    /// Closing it (Cancel, Esc) also closes the window highlight, and the other way round.
    func showStartBar(window: SCWindow, display: SCDisplay) {
        // A leftover toolbar goes, but not the highlight of the window just clicked
        startBarObservers.forEach { NotificationCenter.default.removeObserver($0) }
        startBarObservers.removeAll()
        if let old = startBar {
            startBar = nil
            old.close()
            DispatchQueue.main.async { old.contentView = nil }
        }
        let size = WindowStartBar.size
        let panel = EscPanel(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = NSHostingView(rootView: WindowStartBar(window: window, display: display))
        panel.title = windowStartBarTitle
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        if let screen = display.nsScreen ?? mask?.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            var origin = NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
            if let saved = AppDelegate.shared.savedPanelOrigin(forKey: windowStartBarOriginKey, on: screen, size: size) {
                origin = saved
            } else if let target = mask?.frame {
                origin = NSPoint(x: min(max(target.midX - size.width / 2, visible.minX), visible.maxX - size.width),
                                 y: min(max(target.maxY - size.height, visible.minY), visible.maxY - size.height))
            }
            panel.setFrameOrigin(origin)
        }
        startBar = panel
        // Prevent clicking the highlighted window behind the Start toolbar from re-triggering selection.
        mask?.ignoresMouseEvents = true
        let center = NotificationCenter.default
        startBarObservers.append(center.addObserver(forName: NSWindow.willCloseNotification, object: panel, queue: .main) { [weak self] _ in
            self?.dismissStartBar(closing: panel)
        })
        if let mask {
            startBarObservers.append(center.addObserver(forName: NSWindow.willCloseNotification, object: mask, queue: .main) { [weak self] _ in
                self?.dismissStartBar(closing: mask)
            })
        }
        panel.orderFrontRegardless()
        // Key, so Esc cancels it
        panel.makeKey()
    }

    /// Closes the Start toolbar and the window highlight together, except `closing`
    /// (the one already closing). Leaving without starting ends the picker session.
    private func dismissStartBar(closing: NSWindow?) {
        startBarObservers.forEach { NotificationCenter.default.removeObserver($0) }
        startBarObservers.removeAll()
        targetWindowID = nil
        guard let bar = startBar else { return }
        startBar = nil
        // Does nothing after Start: that already ended the session
        Analytics.pickerClosed(pickerKind)
        if bar !== closing, bar.isVisible { bar.close() }
        DispatchQueue.main.async { bar.contentView = nil }
        if let m = mask {
            mask = nil
            if m !== closing, m.isVisible { m.close() }
            DispatchQueue.main.async { m.contentView = nil }
        }
    }

    func getWindowUnderMouse() -> [String: Any]? {
        let mousePosition = NSEvent.mouseLocation
        guard let windowList = getAllCGWindows() else { return nil }

        for window in windowList {
            guard let bounds = getCGWindowFrame(window: window) else { continue }
            if CGRectTransform(cgRect: bounds).contains(mousePosition) {
                return window
            }
        }
        return nil
    }
    
    func getAllCGWindows() -> [[String: Any]]? {
        guard var windowList = CGWindowListCopyWindowInfo([.excludeDesktopElements,.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        
        windowList = windowList.filter({
            let name = $0["kCGWindowName"] as? String
            return !["SystemUIServer", "Window Server"].contains($0["kCGWindowOwnerName"] as? String)
            && name != "Mask Window"
            && name != "Screen Cover"
            && $0["kCGWindowAlpha"] as? NSNumber != 0
            && $0["kCGWindowLayer"] as? NSNumber == 0
        })
        
        return windowList
    }
    
    func resolveSCWindow(withID windowID: UInt32?, completion: @escaping (SCWindow?) -> Void) {
        guard let windowID else { completion(nil); return }
        SCContext.refreshAvailableContent { _ in
            DispatchQueue.main.async {
                let windows = SCContext.getWindows()
                completion(windows.first(where: { $0.windowID == windowID }))
            }
        }
    }
    
    func getCGWindowFrame(window: [String: Any]) -> CGRect? {
        guard let boundsDict = window["kCGWindowBounds"] as? [String: CGFloat] else { return nil }
        let bounds = CGRect(
            x: boundsDict["X"] ?? 0,
            y: boundsDict["Y"] ?? 0,
            width: boundsDict["Width"] ?? 0,
            height: boundsDict["Height"] ?? 0
        )
        return bounds
    }
    
    func CGRectTransform(cgRect: CGRect) -> NSRect {
        let x = cgRect.origin.x
        let y = cgRect.origin.y
        let w = cgRect.width
        let h = cgRect.height
        if let main = NSScreen.screens.first(where: { $0.isMainScreen }) {
            return NSRect(x: x, y: main.frame.height - y - h, width: w, height: h)
        }
        return cgRect
    }
}

class EscPanel: NSPanel {
    override func cancelOperation(_ sender: Any?) {
        Analytics.pickerClosed(WindowHighlighter.shared.pickerKind)
        self.close()
        WindowHighlighter.shared.stopMouseMonitor(closeMask: true)
    }
    override var canBecomeKey: Bool {
        return true
    }
}

func CGRectTransform(cgRect: CGRect) -> NSRect {
    let x = cgRect.origin.x
    let y = cgRect.origin.y
    let w = cgRect.width
    let h = cgRect.height
    if let main = NSScreen.screens.first(where: { $0.isMainScreen }) {
        return NSRect(x: x, y: main.frame.height - y - h, width: w, height: h)
    }
    return cgRect
}

/// Calls `perform` once when a press starts (DragGesture.onChanged alone would fire on
/// every mouse movement while the button is held).
struct PressGestureModifier: ViewModifier {
    let perform: () -> Void
    @State private var isPressed = false

    func body(content: Content) -> some View {
        content.gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressed {
                        isPressed = true
                        perform()
                    }
                }
                .onEnded { _ in isPressed = false }
        )
    }
}

extension View {
    func onPressGesture(perform: @escaping () -> Void) -> some View {
        self.modifier(PressGestureModifier(perform: perform))
    }
}
