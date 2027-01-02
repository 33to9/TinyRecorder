//
//  CameraOverlayer.swift
//  TinyRecorder
//
//  Created by apple on 2024/4/29.
//

import SwiftUI
import AppKit
import Foundation
import AVFoundation

extension AppDelegate {
    func startCameraOverlayer(size: NSSize = NSSize(width: 200, height: 200)){
        guard let screen = SCContext.screen?.nsScreen ?? SCContext.getScreenWithMouse() else { return }
        camWindow.contentView = NSHostingView(rootView: SwiftCameraView(type: .camera))
        let frame: NSRect
        if SCContext.streamType == .screenarea, let area = SCContext.screenArea, area.width >= 40, area.height >= 40 {
            let w = min(size.width, max(80, area.width - 16))
            let h = min(size.height, max(80, area.height - 16))
            let side = (ud.string(forKey: "cameraShape") == "circle") ? min(w, h) : w
            let finalW = (ud.string(forKey: "cameraShape") == "circle") ? side : w
            let finalH = (ud.string(forKey: "cameraShape") == "circle") ? side : h
            let rawX = screen.frame.minX + area.origin.x + (area.width - finalW) / 2
            let rawY = screen.frame.minY + area.origin.y + (area.height - finalH) / 2
            let x = min(max(rawX, screen.visibleFrame.minX), max(screen.visibleFrame.minX, screen.visibleFrame.maxX - finalW))
            let y = min(max(rawY, screen.visibleFrame.minY), max(screen.visibleFrame.minY, screen.visibleFrame.maxY - finalH))
            frame = NSRect(x: x, y: y, width: finalW, height: finalH)
        } else {
            frame = NSRect(x: (screen.visibleFrame.width - size.width) / 2 + screen.visibleFrame.minX,
                           y: (screen.visibleFrame.height - size.height) / 2 + screen.visibleFrame.minY,
                           width: size.width, height: size.height)
        }
        camWindow.setFrame(frame, display: true)
        //camWindow.setFrameOrigin(NSPoint(x: screen.visibleFrame.width/2-100, y: screen.visibleFrame.height/2-100))
        camWindow.contentView?.wantsLayer = true
        camWindow.contentView?.layer?.cornerRadius = 5
        camWindow.contentView?.layer?.masksToBounds = true
        // Circle overlay (#279): keep the window square so the circle stays round when resized
        if ud.string(forKey: "cameraShape") == "circle" {
            camWindow.contentAspectRatio = NSSize(width: 1, height: 1)
        } else {
            camWindow.contentResizeIncrements = NSSize(width: 1, height: 1)
        }
        camWindow.orderFront(self)
        camWindow.invalidateShadow()
    }
}

struct CameraView: NSViewRepresentable {
    var type: StreamType!
    func makeNSView(context: Context) -> CameraNSView {
        let cameraView = CameraNSView(frame: .zero, type: type)
        return cameraView
    }

    func updateNSView(_ nsView: CameraNSView, context: Context) {
        // Update the view
    }
}

class CameraNSView: NSView {
    let type: StreamType
    var session = SCContext.captureSession
    var previewLayer: AVCaptureVideoPreviewLayer? = nil
    
    init(frame frameRect: NSRect, type: StreamType) {
        self.type = type
        super.init(frame: frameRect)
        wantsLayer = true
        setupCaptureSession()
    }
        
    required init?(coder decoder: NSCoder) {
        // 如果您的类型不是一个可选类型，您可以将其设置为一个默认值
        self.type = .camera
        super.init(coder: decoder)
        wantsLayer = true
        setupCaptureSession()
    }
    
    private func setupCaptureSession() {
        if type == .idevice { session = SCContext.previewSession }
        guard let session = session else { return }
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer!.frame = bounds
        if type == .idevice {
            previewLayer!.videoGravity = AVLayerVideoGravity.resizeAspect
        }
        if type == .camera {
            previewLayer!.videoGravity = AVLayerVideoGravity.resizeAspectFill
            previewLayer!.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1))
        }
        layer?.addSublayer(previewLayer!)
    }
    
    override func layout() {
        super.layout()
        previewLayer?.frame = bounds
    }
}

struct SwiftCameraView: View {
    var type: StreamType!
    @State private var hover = false
    @State private var isFlipped = false
    @AppStorage("cameraShape") private var cameraShape: String = "rounded"
    private var isCircle: Bool { type == .camera && cameraShape == "circle" }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if type == .idevice {
                    Color.black
                    Text("Please unlock!")
                        .foregroundStyle(.white)
                }
                ZStack(alignment: Alignment(horizontal: isCircle ? .center : .trailing, vertical: .bottom)) {
                    CameraView(type: type)
                        .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
                    Button(action: {
                        if type == .idevice {
                            hideMousePointer = false
                            hideScreenMagnifier = false
                            if SCContext.streamType == .idevice {
                                for w in NSApp.windows.filter({ $0.title == "iDevice Overlayer".local }) { w.close() }
                            } else {
                                SCContext.recordDevice = ""
                                AVOutputClass.shared.closePreview()
                            }
                        } else {
                            isFlipped.toggle()
                        }
                    }, label: {
                        ZStack {
                            Circle().frame(width: 30)
                                .foregroundStyle(hover ? .blue : .gray)
                            if type == .idevice {
                                Image(systemName: "xmark")
                                    .foregroundStyle(.white)
                            } else {
                                Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right.fill")
                                    .foregroundStyle(.white)
                                    .offset(y: -1)
                            }
                        }
                        .opacity(hover ? 0.8 : 0.2)
                        .onHover{ hovering in hover = hovering }
                    })
                    .buttonStyle(.plain)
                    .help((type == .idevice ? "Close" : "Flip Camera").local)
                    .accessibilityLabel(Text((type == .idevice ? "Close" : "Flip Camera").local))
                    .padding(10)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .mask(Group { if isCircle { Circle() } else { Rectangle() } })
                if SCContext.streamType == .window {
                    let presenterHint: String = {
                        if #available(macOS 14, *) { return " Please use \"Presenter Overlay\"".local }
                        return ""
                    }()
                    Text("Unable to use camera overlayer when recording a single window!".local + presenterHint)
                    .padding()
                    .colorInvert()
                    .background(.secondary)
                }
            }
        }
        .frame(minWidth: 100, minHeight: 100)
        .onChange(of: cameraShape) { newShape in
            guard type == .camera, camWindow.isVisible else { return }
            if newShape == "circle" {
                let side = min(camWindow.frame.width, camWindow.frame.height)
                var frame = camWindow.frame
                frame.size = NSSize(width: side, height: side)
                camWindow.setFrame(frame, display: true)
                camWindow.contentAspectRatio = NSSize(width: 1, height: 1)
            } else {
                camWindow.contentResizeIncrements = NSSize(width: 1, height: 1)
            }
            camWindow.invalidateShadow()
        }
        .onHover { hovering in
            hideMousePointer = hovering
            hideScreenMagnifier = hovering
        }
        .onDisappear {
            hideMousePointer = false
            hideScreenMagnifier = false
        }
        .background(WindowAccessor(onWindowClose: {
            hideMousePointer = false
            hideScreenMagnifier = false
        }))
    }
}


struct CameraPopoverView: View {
    var closePopover: () -> Void
    @State private var cameras = SCContext.getCameras()
    @State private var devices = SCContext.getiDevice()
    @State private var hoveredCameraID: String?
    @State private var hoveredDeviceID: String?
    //@NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    var appDelegate = AppDelegate.shared
    
    var body: some View {
        VStack( alignment: .leading, spacing: 0) {
            if cameras.count < 1 {
                HStack {
                    ZStack {
                        Circle().frame(width: 26)
                            .foregroundStyle(.primary)
                            .opacity(0.2)
                        Image(systemName:"video.slash.fill")
                            .foregroundStyle(.primary)
                            .font(.system(size: 12))
                    }.padding(.leading, 9)
                    Text("No Cameras Found!".local)
                        .padding(.vertical, 8).padding(.trailing, 10)
                }.frame(maxWidth: .infinity)
            }
            ForEach(cameras, id: \.uniqueID) { camera in
                Button(action: {
                    closePopover()
                    if SCContext.recordCam == camera.localizedName {
                        SCContext.recordCam = ""
                        appDelegate.closeCamera()
                        return
                    }
                    SCContext.withCameraAccess {
                        guard SCContext.streamType != nil else { return }
                        if !SCContext.recordDevice.isEmpty {
                            SCContext.recordDevice = ""
                            AVOutputClass.shared.closePreview()
                        }
                        appDelegate.closeCamera()
                        SCContext.recordCam = camera.localizedName
                        appDelegate.recordingCamera(with: camera)
                    }
                }, label: {
                    HStack {
                        ZStack {
                            Circle().frame(width: 26)
                                .foregroundStyle(SCContext.recordCam == camera.localizedName ? .blue : .primary)
                                .opacity(SCContext.recordCam == camera.localizedName ? 1.0 : 0.2)
                            Image(systemName: "video.fill")
                                .foregroundStyle(SCContext.recordCam == camera.localizedName ? .white : .primary)
                                .font(.system(size: 12))
                        }.padding(.leading, 9)
                        Text(camera.localizedName)
                            .padding(.vertical, 8).padding(.trailing, 10)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 5)
                            .foregroundStyle(.primary)
                            .opacity(hoveredCameraID == camera.uniqueID ? 0.2 : 0.0)
                    )
                    .onHover { hovering in
                        if hovering {
                            hoveredCameraID = camera.uniqueID
                        } else if hoveredCameraID == camera.uniqueID {
                            hoveredCameraID = nil
                        }
                    }
                }).buttonStyle(.plain)
            }
            if SCContext.streamType != .window && SCContext.streamType != .windows {
                if !devices.isEmpty { Divider().padding(.vertical, 4) }
                ForEach(devices, id: \.uniqueID) { device in
                    Button(action: {
                        closePopover()
                        if SCContext.recordDevice == device.localizedName {
                            SCContext.recordDevice = ""
                            AVOutputClass.shared.closePreview()
                            return
                        }
                        SCContext.withCameraAccess {
                            guard SCContext.streamType != nil else { return }
                            if !SCContext.recordCam.isEmpty || SCContext.captureSession != nil {
                                appDelegate.closeCamera()
                            }
                            SCContext.recordDevice = device.localizedName
                            AVOutputClass.shared.closePreview()
                            AVOutputClass.shared.startRecording(with: device, mute: true, didOutput: false)
                        }
                    }, label: {
                        HStack {
                            ZStack {
                                Circle().frame(width: 26)
                                    .foregroundStyle(SCContext.recordDevice == device.localizedName ? .blue : .primary)
                                    .opacity(SCContext.recordDevice == device.localizedName ? 1.0 : 0.2)
                                Image(systemName: { if #available(macOS 13.0, *) { return "apple.logo" } else { return "iphone" } }())
                                    .foregroundStyle(SCContext.recordDevice == device.localizedName ? .white : .primary)
                                    .font(.system(size: 12))
                            }.padding(.leading, 9)
                            Text(device.localizedName)
                                .padding(.vertical, 8).padding(.trailing, 10)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .foregroundStyle(.primary)
                                .opacity(hoveredDeviceID == device.uniqueID ? 0.2 : 0.0)
                        )
                        .onHover { hovering in
                            if hovering {
                                hoveredDeviceID = device.uniqueID
                            } else if hoveredDeviceID == device.uniqueID {
                                hoveredDeviceID = nil
                            }
                        }
                    }).buttonStyle(.plain)
                }
            }
        }.padding(5)
        .onAppear {
            // Mirror iDevicePopoverView's delayed re-poll after enabling screen-capture devices
            // for the first time so an already-plugged iPhone appears on first open.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                devices = SCContext.getiDevice()
            }
        }
        // iPhones/iPads appear a moment after the first device list is opened (see
        // SCContext.allowScreenCaptureDevices), and can be plugged in or removed meanwhile
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("AVCaptureDeviceWasConnectedNotification"))) { _ in
            cameras = SCContext.getCameras()
            devices = SCContext.getiDevice()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("AVCaptureDeviceWasDisconnectedNotification"))) { _ in
            cameras = SCContext.getCameras()
            devices = SCContext.getiDevice()
        }
    }
}
