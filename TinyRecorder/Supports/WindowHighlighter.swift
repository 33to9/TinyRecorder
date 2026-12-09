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
    var appDelegate = AppDelegate.shared
    @State var window: SCWindow?
    @State var display: SCDisplay?
    @State var color: Color = .blue
    @State var showSheet: Bool = false
    @State private var isPopoverShowing = false
    @State private var disableFilter = false
    @State private var donotCapture = false
    @State private var autoStop = 0
    
    var body: some View {
        color
            .opacity(0.2)
            .cornerRadius(10)
            .help("\(app) - \(title)")
            .sheet(isPresented: $showSheet) {
                HStack(spacing: 4) {
                    Button(action: {
                        showSheet = false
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
                            Stepper("", value: $autoStop)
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
                .focusable(false)
                .frame(width: 640, height: 90)
                .padding(.horizontal, 40)
                .onDisappear {
                    // The sheet's Cancel button (after Start the session has already ended)
                    Analytics.pickerClosed(WindowHighlighter.shared.pickerKind)
                    if let mask = WindowHighlighter.shared.mask {
                        mask.close()
                    }
                }
            }
            .onPressGesture {
                if let w = WindowHighlighter.shared.getSCWindowWithID(UInt32(windowID)),
                   let d = SCContext.getSCDisplayWithMouse() {
                    display = d
                    window = w
                    WindowHighlighter.shared.stopMouseMonitor()
                    Analytics.pickerTargetSelected(WindowHighlighter.shared.pickerKind)
                    showSheet = true
                    return
                }
                color = .red
                withAnimation(.easeInOut(duration: 0.6)) { color = .blue }
            }
    }
    
    func startRecording() {
        let mode = WindowHighlighter.shared.Mode
        // Before closing the sheet, so the picker session ends as started rather than closed
        Analytics.recordingRequested(mode == 2 ? .screenarea : .window, picker: WindowHighlighter.shared.pickerKind)
        closeAllWindow()
        switch mode {
        case 2:
            var dashWindow = NSWindow()
            guard let screen = display, let nsScreen = display?.nsScreen, var area = window?.frame else {
                Analytics.startFailed(step: "content", type: .screenarea, reason: "targetUnavailable")
                return
            }
            area = CGRectTransform(cgRect: area)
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
            dashWindow = NSWindow(contentRect: frame, styleMask: [.fullSizeContentView], backing: .buffered, defer: false)
            dashWindow.hasShadow = false
            dashWindow.level = .screenSaver
            dashWindow.ignoresMouseEvents = true
            dashWindow.isReleasedWhenClosed = false
            dashWindow.title = "Area Overlayer".local
            dashWindow.backgroundColor = NSColor.clear
            dashWindow.contentView = NSHostingView(rootView: DashWindow())
            dashWindow.orderFront(self)
            appDelegate.createCountdownPanel(screen: screen) {
                SCContext.autoStop = autoStop
                appDelegate.prepRecord(type: "area", screens: display, windows: nil, applications: nil)
            }
        default:
            if let d = display, let w = window {
                appDelegate.createCountdownPanel(screen: d) {
                    SCContext.autoStop = autoStop
                    appDelegate.prepRecord(type: "window" , screens: d, windows: [w], applications: nil)
                }
            } else {
                Analytics.startFailed(step: "content", type: .window, reason: "targetUnavailable")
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
    var mask: EscPanel?
    var Mode: Int = 1
    /// Picker name in the statistics: click a window to record it (mode 1) or its area (mode 2).
    var pickerKind: String { Mode == 2 ? "windowArea" : "windowClick" }
    
    func registerMouseMonitor(mode: Int = 1) {
        closeAllWindow()
        Mode = mode
        Analytics.pickerOpened(pickerKind)
        DispatchQueue.main.async {
            var message = ""
            var id = ""
            switch mode {
            case 2:
                id = "qr.how-to-select.note2"
                message = "Click on a window to select its area\nor press Esc to cancel.".local
            default:
                message = "Click the window you want to record\nor press Esc to cancel.".local
                id = "qr.how-to-select.note"
            }
            tips(message, id: id)
        }
        
        for screen in NSScreen.screens {
            let cover = EscPanel(contentRect: screen.frame, styleMask: [.nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
            cover.contentView = NSHostingView(rootView: CoverView())
            cover.level = .statusBar
            cover.sharingType = .none
            cover.backgroundColor = .clear
            cover.ignoresMouseEvents = true
            cover.isReleasedWhenClosed = false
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
                    self.mask?.close()
                    self.stopMouseMonitor()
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
        
    func stopMouseMonitor() {
        DispatchQueue.main.async {
            for w in NSApp.windows.filter({ $0.title == "Screen Cover" }) { w.close() }
        }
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
        guard let targetWindow = getWindowUnderMouse() else {
            mask?.close()
            targetWindowID = nil
            makeCoverKeyIfNeeded()
            return
        }
        
        if let app = targetWindow["kCGWindowOwnerName"] as? String, app != Bundle.main.appName,
           let windowID = targetWindow["kCGWindowNumber"] as? Int, targetWindowID != windowID {
            mask?.close()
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
        mask?.collectionBehavior = [.canJoinAllSpaces, .transient]
        mask?.setFrame(CGRectTransform(cgRect: frame), display: true)
        mask?.order(.above, relativeTo: windowID)
        mask?.makeKey()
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
            !["SystemUIServer", "Window Server"].contains($0["kCGWindowOwnerName"] as? String)
            && $0["kCGWindowAlpha"] as? NSNumber != 0
            && $0["kCGWindowLayer"] as? NSNumber == 0
        })
        
        return windowList
    }
    
    func getSCWindowWithID(_ windowID: UInt32?) -> SCWindow? {
        guard let windowID else { return nil }
        _ = SCContext.updateAvailableContentSync()
        let windows = SCContext.getWindows()
        return windows.first(where: { $0.windowID == windowID })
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
        WindowHighlighter.shared.stopMouseMonitor()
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
