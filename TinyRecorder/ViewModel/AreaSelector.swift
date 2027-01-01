//
//  AreaSelector.swift
//  TinyRecorder
//
//  Created by apple on 2024/4/20.
//

import SwiftUI
import ScreenCaptureKit
import Quartz

struct DashWindow: View {
    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(style: StrokeStyle(lineWidth: 2, dash: [5]))
                        .padding(2)
                        .foregroundColor(.blue.opacity(0.5))
                )
        }
    }
}

struct resizeView: View {
    private enum Field: Int, Hashable { case width, height, x, y }
    @FocusState private var focusedField: Field?
    
    @AppStorage("areaWidth")  private var areaWidth: Int = 600
    @AppStorage("areaHeight") private var areaHeight: Int = 450
    @AppStorage("highRes")    private var highRes: Int = 2
    
    var appDelegate = AppDelegate.shared
    var screen: SCDisplay!
    /// Position of the area's top-left corner, in points from the screen's top-left (#135)
    @State private var posX: Int = 0
    @State private var posY: Int = 0
    @State private var loaded = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                Text("Position:")
                Text(verbatim: "X").foregroundStyle(.secondary)
                TextField("", value: $posX, formatter: NumberFormatter())
                    .frame(width: 60)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: .x)
                    .onChange(of: posX) { newValue in
                        guard loaded, !appDelegate.isResizing else { return }
                        posX = min(max(newValue, 0), max(0, screen.width - areaWidth))
                        resize()
                    }
                Text(verbatim: "Y").foregroundStyle(.secondary)
                TextField("", value: $posY, formatter: NumberFormatter())
                    .frame(width: 60)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: .y)
                    .onChange(of: posY) { newValue in
                        guard loaded, !appDelegate.isResizing else { return }
                        posY = min(max(newValue, 0), max(0, screen.height - areaHeight))
                        resize()
                    }
            }
            HStack(spacing: 4) {
                Text("Area Size:")
                TextField("", value: $areaWidth, formatter: NumberFormatter())
                    .frame(width: 60)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: .width)
                    .onChange(of: areaWidth) { newValue in
                        if !appDelegate.isResizing {
                            areaWidth = min(max(newValue, 20), screen.width)
                            resize()
                        }
                    }
                Image(systemName: "xmark").font(.system(size: 10, weight: .medium))
                TextField("", value: $areaHeight, formatter: NumberFormatter())
                    .frame(width: 60)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: .height)
                    .onChange(of: areaHeight) { newValue in
                        if !appDelegate.isResizing {
                            areaHeight = min(max(newValue, 20), screen.height)
                            resize()
                        }
                    }
            }
            HStack(spacing: 4) {
                Text("Output Size:")
                let scale = Int(screen.nsScreen?.backingScaleFactor ?? 2)
                Text(" \(highRes == 2 ? areaWidth * scale : areaWidth) x \(highRes == 2 ? areaHeight * scale : areaHeight)")
            }
        }.onAppear{
            // SCContext.screenArea uses a bottom-left origin; show a top-left one
            if let area = SCContext.screenArea {
                posX = Int(area.origin.x)
                posY = Int(CGFloat(screen.height) - area.maxY)
            }
            DispatchQueue.main.async { loaded = true }
            focusedField = .width
        }
    }
    
    func resize() {
        for w in NSApp.windows where w.title == "Area Selector".local {
            w.close()
            w.contentView = nil
        }
        AppDelegate.shared.stopAreaSelectorScreenMonitor()
        // Keep the top-left corner where it is (or where X/Y says) instead of re-centering,
        // and guarantee a recordable minimum size of 20×20.
        let effectiveW = min(max(areaWidth, 20), screen.width)
        let effectiveH = min(max(areaHeight, 20), screen.height)
        let x = min(max(posX, 0), max(0, screen.width - effectiveW))
        let y = min(max(posY, 0), max(0, screen.height - effectiveH))
        posX = x
        posY = y
        let origin = NSPoint(x: CGFloat(x), y: CGFloat(screen.height - y - effectiveH))
        AppDelegate.shared.showAreaSelector(size: NSSize(width: effectiveW, height: effectiveH), noPanel: true, origin: origin, display: screen)
    }
}

struct AreaSelector: View {
    @State private var isPopoverShowing = false
    @State private var resizePopoverShowing = false
    @State private var autoStop = 0
    
    var screen: SCDisplay!
    var generation: Int = 0
    var copyToClipboard: Bool = false
    var quiet: Bool = false
    var appDelegate = AppDelegate.shared
    
    var body: some View {
        ZStack {
            Color(nsColor: NSColor.windowBackgroundColor)
                .cornerRadius(10)
            // Dragging the toolbar's empty space moves it (#8)
            WindowDragArea().cornerRadius(10)
            VStack {
                HStack(spacing: 6) {
                    Spacer()
                    Button(action: {
                        appDelegate.closeAreaSelection()
                        WindowHighlighter.shared.registerMouseMonitor(mode: 2)
                    }, label: {
                        VStack(spacing:0){
                            ZStack {
                                Image(systemName: "circle.fill")
                                    .font(.system(size: 36))
                                    .foregroundStyle(.green)
                                Image("window.select")
                                    .resizable().scaledToFit()
                                    .foregroundStyle(.black)
                                    .frame(width: 27)
                                    .offset(y: 0.5)
                                    .blendMode(.destinationOut)
                            }
                            .compositingGroup()
                            .frame(width: 42, height: 41)
                            Text("Window Area")
                                .foregroundStyle(.secondary)
                                .font(.system(size: 12))
                        }
                    }).buttonStyle(.plain)
                    Button(action: {
                        appDelegate.stopAreaSelectorScreenMonitor()
                        resizePopoverShowing = true
                    }, label: {
                        VStack{
                            Image(systemName: "viewfinder.circle.fill")
                                .font(.system(size: 36))
                                .foregroundStyle(.blue)
                            Text("Resize")
                                .foregroundStyle(.secondary)
                                .font(.system(size: 12))
                        }
                    })
                    .buttonStyle(.plain)
                    .sheet(isPresented: $resizePopoverShowing, content: {
                        HStack(spacing: 10) {
                            Button(action: {
                                resizePopoverShowing = false
                            }, label: {
                                VStack{
                                    Image(systemName: "arrow.uturn.backward.circle.fill")
                                        .font(.system(size: 30))
                                        .foregroundStyle(.secondary)
                                    Text("Back")
                                        .foregroundStyle(.secondary)
                                        .font(.system(size: 12))
                                }
                                
                            }).buttonStyle(.plain)
                            resizeView(screen: screen)
                        }.padding()
                    })
                    Spacer()
                    OptionsView(isSystemWideAudio: true).padding(.horizontal, 10)
                    Spacer()
                    Button(action: {
                        appDelegate.stopAreaSelectorScreenMonitor()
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
                    Spacer()
                }
            }.padding(.horizontal, 10)
            Button(action: {
                appDelegate.closeAreaSelection()
            }, label: {
                Image(systemName: "x.circle")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.secondary)
            })
            .buttonStyle(.plain)
            .help("Close".local)
            .accessibilityLabel(Text("Close".local))
            .padding(.top, -39)
            .padding(.leading, -409)
            .keyboardShortcut(.cancelAction)
        }
        .focusable(false)
        .frame(width: 830, height: 90)
        .background(WindowAccessor(onWindowClose: {
            // The selector is being moved to another display or has already been replaced by a newer session.
            if isSwitchingAreaSelectorScreen || generation != areaSelectionGeneration { return }
            DispatchQueue.main.async {
                guard generation == areaSelectionGeneration else { return }
                appDelegate.closeAreaSelection()
            }
        }))
    }
    
    func startRecording() {
        // Before closing the picker, so its session ends as started rather than closed
        Analytics.recordingRequested(.screenarea, picker: "area")
        closeAllWindow()
        appDelegate.stopAreaSelectorScreenMonitor()
        guard let area = SCContext.screenArea, let nsScreen = screen.nsScreen else {
            Analytics.startFailed(step: "content", type: .screenarea, reason: "targetUnavailable")
            return
        }
        let frame = NSRect(x: Int(area.origin.x + nsScreen.frame.minX - 4),
                           y: Int(area.origin.y + nsScreen.frame.minY - 4),
                           width: Int(area.width + 8), height: Int(area.height + 8))
        let window = NSWindow(contentRect: frame, styleMask: [.fullSizeContentView], backing: .buffered, defer: false)
        window.hasShadow = false
        window.level = .screenSaver
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.title = "Area Overlayer".local
        window.backgroundColor = NSColor.clear
        window.contentView = NSHostingView(rootView: DashWindow())
        window.orderFront(self)
        appDelegate.createCountdownPanel(screen: screen, seconds: quiet ? 0 : nil) {
            SCContext.autoStop = autoStop
            SCContext.nextQuiet = quiet
            SCContext.nextCopyToClipboard = copyToClipboard
            appDelegate.prepRecord(type: "area", screens: screen, windows: nil, applications: nil)
        }
    }
}

class ScreenshotOverlayView: NSView {
    @AppStorage("areaWidth") private var areaWidth: Int = 600
    @AppStorage("areaHeight") private var areaHeight: Int = 450
    
    var selectionRect: NSRect? {
        didSet {
            updateMaskLayer()
            updateSelectionLayer()
        }
    }
    var initialLocation: NSPoint?
    /// The area when the mouse went down, to tell whether the user moved or resized it.
    private var rectAtMouseDown: NSRect?
    /// Where the mouse went down (`initialLocation` follows the drag).
    private var mouseDownLocation: NSPoint?
    var dragIng: Bool = false
    var activeHandle: ResizeHandle = .none
    var lastMouseLocation: NSPoint?
    var size: NSSize
    var force: Bool
    var origin: NSPoint?

    let controlPointSize: CGFloat = 10.0
    let controlPointColor: NSColor = NSColor.systemYellow

    private var maskLayer: CAShapeLayer?
    private var selectionLayer: CAShapeLayer?
    private var controlPointLayers: [CAShapeLayer] = []

    init(frame: CGRect, size: NSSize, force: Bool, origin: NSPoint? = nil) {
        self.size = size
        self.force = force
        self.origin = origin
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        selectionRect = NSRect(x: (self.frame.width - size.width) / 2, y: (self.frame.height - size.height) / 2, width: size.width, height: size.height)
        if let origin = origin {
            let w = min(size.width, self.frame.width), h = min(size.height, self.frame.height)
            selectionRect = NSRect(x: min(max(0, origin.x), self.frame.width - w),
                                   y: min(max(0, origin.y), self.frame.height - h), width: w, height: h)
        } else if !force, let screen = self.window?.screen,
           let savedArea = ud.object(forKey: "savedArea") as? [String: [String: CGFloat]] {
            // Prefer the display ID as key (stable when two displays share a name);
            // fall back to the localized name used by older versions.
            var area: [String: CGFloat]? = nil
            if let id = screen.displayID { area = savedArea[String(id)] }
            if area == nil { area = savedArea[screen.localizedName] }
            if let area = area,
               let x = area["x"], let y = area["y"],
               let width = area["width"], let height = area["height"],
               width > 0, height > 0 {
                // Clamp the restored area to the current screen bounds.
                let w = min(width, self.frame.width)
                let h = min(height, self.frame.height)
                let cx = min(max(0, x), self.frame.width - w)
                let cy = min(max(0, y), self.frame.height - h)
                selectionRect = NSRect(x: cx, y: cy, width: w, height: h)
            }
        }
        if self.window != nil, let rect = selectionRect {
            areaWidth = Int(rect.width)
            areaHeight = Int(rect.height)
            SCContext.screenArea = rect
        }
        updateMaskLayer()
        updateSelectionLayer()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
    }

     private func updateMaskLayer() {
        maskLayer?.removeFromSuperlayer()

        guard let rect = selectionRect else { return }
         
         let path = CGMutablePath()
         path.addRect(bounds)
         path.addRect(rect)

         let mask = CAShapeLayer()
         mask.path = path
         mask.fillRule = .evenOdd
         mask.fillColor = NSColor.black.withAlphaComponent(0.5).cgColor
         self.layer?.addSublayer(mask)
         maskLayer = mask
     }


    private func updateSelectionLayer() {
        selectionLayer?.removeFromSuperlayer()
        controlPointLayers.forEach{
           $0.removeFromSuperlayer()
        }
        controlPointLayers.removeAll()
        
        guard let rect = selectionRect else { return }
    
        let path = CGPath(rect: rect, transform: nil)
    
        let shapeLayer = CAShapeLayer()
        shapeLayer.path = path
        shapeLayer.fillColor = NSColor.init(white: 1, alpha: 0.01).cgColor
        shapeLayer.strokeColor = NSColor.white.cgColor
        shapeLayer.lineWidth = 4.0
        shapeLayer.lineDashPattern = [4,4]
    
        self.layer?.addSublayer(shapeLayer)
        self.selectionLayer = shapeLayer
    
        setupControlPoints()
    }
    
    private func setupControlPoints() {
      guard let rect = selectionRect else { return }
        
      for handle in ResizeHandle.allCases {
        if let point = controlPointForHandle(handle, inRect: rect) {
             let controlPointRect = NSRect(origin: point, size: CGSize(width: controlPointSize, height: controlPointSize))
              let controlPointPath = CGPath(ellipseIn: controlPointRect, transform: nil)
              
              let controlLayer = CAShapeLayer()
              controlLayer.path = controlPointPath
              controlLayer.fillColor = controlPointColor.cgColor
            
             layer?.addSublayer(controlLayer)
             controlPointLayers.append(controlLayer)
        }
      }
    }

    func handleForPoint(_ point: NSPoint) -> ResizeHandle {
        guard let rect = selectionRect else { return .none }

        for handle in ResizeHandle.allCases {
            if let controlPoint = controlPointForHandle(handle, inRect: rect), NSRect(origin: controlPoint, size: CGSize(width: controlPointSize, height: controlPointSize)).contains(point) {
                return handle
            }
        }
        return .none
    }

    func controlPointForHandle(_ handle: ResizeHandle, inRect rect: NSRect) -> NSPoint? {
        switch handle {
        case .topLeft:
            return NSPoint(x: rect.minX - controlPointSize / 2 - 1, y: rect.maxY - controlPointSize / 2 + 1)
        case .top:
            return NSPoint(x: rect.midX - controlPointSize / 2, y: rect.maxY - controlPointSize / 2 + 1)
        case .topRight:
            return NSPoint(x: rect.maxX - controlPointSize / 2 + 1, y: rect.maxY - controlPointSize / 2 + 1)
        case .right:
            return NSPoint(x: rect.maxX - controlPointSize / 2 + 1, y: rect.midY - controlPointSize / 2)
        case .bottomRight:
            return NSPoint(x: rect.maxX - controlPointSize / 2 + 1, y: rect.minY - controlPointSize / 2 - 1)
        case .bottom:
            return NSPoint(x: rect.midX - controlPointSize / 2, y: rect.minY - controlPointSize / 2 - 1)
        case .bottomLeft:
            return NSPoint(x: rect.minX - controlPointSize / 2 - 1, y: rect.minY - controlPointSize / 2 - 1)
        case .left:
            return NSPoint(x: rect.minX - controlPointSize / 2 - 1, y: rect.midY - controlPointSize / 2)
        case .none:
            return nil
        }
    }

    override func mouseDown(with event: NSEvent) {
        let location = convert(event.locationInWindow, from: nil)
        initialLocation = location
        mouseDownLocation = location
        rectAtMouseDown = selectionRect
        lastMouseLocation = location
        activeHandle = handleForPoint(location)
        if let rect = selectionRect, NSPointInRect(location, rect) { dragIng = true }
        AppDelegate.shared.isResizing = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard var initialLocation = initialLocation else { return }
        let currentLocation = convert(event.locationInWindow, from: nil)
        if activeHandle != .none {

            // Calculate new rectangle size and position
            var newRect = selectionRect ?? CGRect.zero

            // Get last mouse location
            let lastLocation = lastMouseLocation ?? currentLocation

            let deltaX = currentLocation.x - lastLocation.x
            let deltaY = currentLocation.y - lastLocation.y

            switch activeHandle {
            case .topLeft:
                newRect.origin.x = min(newRect.origin.x + newRect.size.width - 20, newRect.origin.x + deltaX)
                newRect.size.width = max(20, newRect.size.width - deltaX)
                newRect.size.height = max(20, newRect.size.height + deltaY)
            case .top:
                newRect.size.height = max(20, newRect.size.height + deltaY)
            case .topRight:
                newRect.size.width = max(20, newRect.size.width + deltaX)
                newRect.size.height = max(20, newRect.size.height + deltaY)
            case .right:
                newRect.size.width = max(20, newRect.size.width + deltaX)
            case .bottomRight:
                newRect.origin.y = min(newRect.origin.y + newRect.size.height - 20, newRect.origin.y + deltaY)
                newRect.size.width = max(20, newRect.size.width + deltaX)
                newRect.size.height = max(20, newRect.size.height - deltaY)
            case .bottom:
                newRect.origin.y = min(newRect.origin.y + newRect.size.height - 20, newRect.origin.y + deltaY)
                newRect.size.height = max(20, newRect.size.height - deltaY)
            case .bottomLeft:
                newRect.origin.y = min(newRect.origin.y + newRect.size.height - 20, newRect.origin.y + deltaY)
                newRect.origin.x = min(newRect.origin.x + newRect.size.width - 20, newRect.origin.x + deltaX)
                newRect.size.width = max(20, newRect.size.width - deltaX)
                newRect.size.height = max(20, newRect.size.height - deltaY)
            case .left:
                newRect.origin.x = min(newRect.origin.x + newRect.size.width - 20, newRect.origin.x + deltaX)
                newRect.size.width = max(20, newRect.size.width - deltaX)
            default:
                break
            }
            // 拖动边框不能超出本屏幕（拖到相邻屏幕上时，事件仍发给这块屏幕的选择层），
            // 否则录制区域会超出显示器：录到黑边或启动失败，还会被存成这块屏幕的记忆区域
            // （用 bounds 而不是 maxFrame：maxFrame 来自 draw 的 dirtyRect，可能只是局部区域）
            let clamped = newRect.intersection(self.bounds)
            guard !clamped.isNull, clamped.width >= 20, clamped.height >= 20 else { return }
            newRect = clamped
            self.selectionRect = newRect
            initialLocation = currentLocation // Update initial location for continuous dragging
            lastMouseLocation = currentLocation // Update last mouse location
            areaWidth = Int(selectionRect!.width)
            areaHeight = Int(selectionRect!.height)
        } else {
            if dragIng {
                dragIng = true
                // 计算移动偏移量
                let deltaX = currentLocation.x - initialLocation.x
                let deltaY = currentLocation.y - initialLocation.y

                // 更新矩形位置
                let x = self.selectionRect?.origin.x
                let y = self.selectionRect?.origin.y
                let w = self.selectionRect?.size.width
                let h = self.selectionRect?.size.height
                self.selectionRect?.origin.x = min(max(0.0, x! + deltaX), self.frame.width - w!)
                self.selectionRect?.origin.y = min(max(0.0, y! + deltaY), self.frame.height - h!)
                initialLocation = currentLocation
            } else {
                // 创建新矩形（直接以 self.bounds 为界，避免 draw(dirtyRect) 局部重绘导致选区消失）
                let bounds = self.bounds
                let clampedX = min(max(currentLocation.x, bounds.minX), bounds.maxX)
                let clampedY = min(max(currentLocation.y, bounds.minY), bounds.maxY)
                let clampedStartX = min(max(initialLocation.x, bounds.minX), bounds.maxX)
                let clampedStartY = min(max(initialLocation.y, bounds.minY), bounds.maxY)
                let rect = NSRect(
                    x: min(clampedStartX, clampedX),
                    y: min(clampedStartY, clampedY),
                    width: abs(clampedX - clampedStartX),
                    height: abs(clampedY - clampedStartY)
                ).intersection(bounds)
                if !rect.isNull {
                    self.selectionRect = rect
                    areaWidth = max(20, Int(rect.width))
                    areaHeight = max(20, Int(rect.height))
                }
            }
            self.initialLocation = initialLocation
        }
        lastMouseLocation = currentLocation
    }

    override func mouseUp(with event: NSEvent) {
        let wasMoving = dragIng && activeHandle == .none
        initialLocation = nil
        activeHandle = .none
        dragIng = false
        AppDelegate.shared.isResizing = false
        guard var rect = selectionRect else { return }
        if rect.width < 20 || rect.height < 20 {
            if let prior = rectAtMouseDown, prior.width >= 20, prior.height >= 20 {
                rect = prior
            } else {
                let w = min(max(rect.width, 20), self.bounds.width)
                let h = min(max(rect.height, 20), self.bounds.height)
                let x = min(max(rect.origin.x, 0), max(0, self.bounds.width - w))
                let y = min(max(rect.origin.y, 0), max(0, self.bounds.height - h))
                rect = NSRect(x: x, y: y, width: w, height: h)
            }
            self.selectionRect = rect
            areaWidth = Int(rect.width)
            areaHeight = Int(rect.height)
        }
        SCContext.screenArea = rect
        // Moved onto another display: an area can't span two displays, so while dragging
        // it stops at this display's edge; on release it moves to the display under the
        // pointer, with the point where it was grabbed under the pointer (#9)
        if wasMoving, let grab = mouseDownLocation, let start = rectAtMouseDown,
           let here = window?.screen?.displayID,
           let target = SCContext.getScreenWithMouse(), target.displayID != here {
            let mouse = NSEvent.mouseLocation
            let origin = NSPoint(x: mouse.x - target.frame.minX - (grab.x - start.minX),
                                 y: mouse.y - target.frame.minY - (grab.y - start.minY))
            Analytics.pickerTargetSelected("area")
            // After this event: the move closes the window handling it
            DispatchQueue.main.async {
                AppDelegate.shared.moveAreaSelectorToMouseScreen(size: rect.size, origin: origin)
            }
            return
        }
        if rect != rectAtMouseDown {
            // Once the user adjusts the selection on this display, stop auto-switching displays
            // when the pointer moves elsewhere.
            AppDelegate.shared.stopAreaSelectorScreenMonitor()
            Analytics.pickerTargetSelected("area")
        }
    }
}

class ScreenshotWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    
    init(contentRect: NSRect, backing bufferingType: NSWindow.BackingStoreType, defer flag: Bool, size: NSSize, force: Bool = false, origin: NSPoint? = nil) {
        let overlayView = ScreenshotOverlayView(frame: contentRect, size:size, force: force, origin: origin)
        super.init(contentRect: contentRect, styleMask: [.borderless, .nonactivatingPanel], backing: bufferingType, defer: flag)
        self.isOpaque = false
        self.hasShadow = false
        self.level = .statusBar
        self.backgroundColor = NSColor.clear
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        self.isReleasedWhenClosed = false
        self.hidesOnDeactivate = false
        self.contentView = overlayView
        
        // Always (re)install the Esc monitor for the newest selector window. The handler
        // doesn't capture this window, so it keeps working after the selector is recreated
        // (screen switch / resize).
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: NSEvent.EventTypeMask.keyDown) { event in
            if event.keyCode == 53 && !event.isARepeat {
                // Let Esc close an active Resize sheet or Auto-stop popover instead of tearing down the whole selector.
                let hasModalChild = NSApp.windows.contains {
                    $0.isVisible && ($0.attachedSheet != nil || $0.className.contains("Popover"))
                }
                if hasModalChild { return event }
                AppDelegate.shared.closeAreaSelection()
                return nil
            }
            return event
        }
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

}

enum ResizeHandle: CaseIterable {
    case none
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
    
    static var allCases: [ResizeHandle] {
        return [.none, .topLeft, .top, .topRight, .right, .bottomRight, .bottom, .bottomLeft, .left]
    }
}
