//
//  iDeviceSelector.swift
//  TinyRecorder
//
//  Created by apple on 2024/5/1.
//

import SwiftUI
import AVFoundation
import Combine

extension AppDelegate {
    func startDeviceOverlayer(size: NSSize = NSSize(width: 200, height: 200)){
        let targetScreen = (SCContext.streamType != nil && SCContext.streamType != .idevice)
            ? (SCContext.screen?.nsScreen ?? SCContext.getScreenWithMouse())
            : SCContext.getScreenWithMouse()
        guard let screen = targetScreen else { return }
        let frame = NSRect(x: (screen.visibleFrame.width-size.width)/2+screen.visibleFrame.minX, y: (screen.visibleFrame.height-size.height)/2+screen.visibleFrame.minY, width: size.width, height: size.height)
        deviceWindow.contentView = NSHostingView(rootView: SwiftCameraView(type: .idevice))
        deviceWindow.setFrame(frame, display: true)
        deviceWindow.contentView?.wantsLayer = true
        deviceWindow.contentView?.layer?.cornerRadius = 5
        deviceWindow.contentView?.layer?.masksToBounds = true
        deviceWindow.orderFront(self)
    }
}

struct iDevicePopoverView: View {
    var closePopover: () -> Void
    @State private var devices = SCContext.getiDevice()
    @State private var hoveredDeviceID: String?
    @AppStorage("iDeviceMute") private var mute: Bool = false
    @AppStorage("iDevicePreset") private var presetKey: String = "high"
    @State private var isOpen = false

    private var preset: AVCaptureSession.Preset {
        switch presetKey {
        case "low": return .low
        case "medium": return .medium
        default: return .high
        }
    }
    //@NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    var appDelegate = AppDelegate.shared
    
    var body: some View {
        VStack( alignment: .center, spacing: 0) {
            if devices.count < 1 {
                HStack {
                    ZStack {
                        Circle().frame(width: 26)
                            .foregroundStyle(.primary)
                            .opacity(0.2)
                        Image(systemName:"iphone.slash")
                            .foregroundStyle(.primary)
                            .font(.system(size: 12))
                    }.padding(.leading, 9)
                    Text("No Devices Found!")
                        .padding(.vertical, 8).padding(.trailing, 10)
                }
                .frame(maxWidth: .infinity)
                Divider().padding(.vertical, 5)
                Text("Connect your device via USB")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 1)
            } else {
                ForEach(devices, id: \.uniqueID) { device in
                    Button(action: {
                        let mute = mute, preset = preset
                        // Picking a device is the request; before the camera permission check
                        let id = Analytics.recordingRequested(.idevice, picker: "device")
                        closePopover()
                        SCContext.withCameraAccess(denied: {
                            Analytics.recordingBlocked(reason: "cameraPermission", step: "permission", type: .idevice, id: id)
                        }) {
                            closeAllWindow()
                            if let screen = SCContext.getScreenWithMouse() ?? NSScreen.main ?? NSScreen.screens.first {
                                appDelegate.createCountdownPanel(nsScreen: screen) {
                                    guard SCContext.streamType == nil else { return }
                                    AVOutputClass.shared.startRecording(with: device, mute: mute, preset: preset, requestID: id)
                                }
                            } else {
                                AVOutputClass.shared.startRecording(with: device, mute: mute, preset: preset, requestID: id)
                            }
                        }
                    }, label: {
                        HStack {
                            ZStack {
                                Circle().frame(width: 26)
                                    .foregroundStyle(.primary)
                                    .opacity(0.2)
                                Image(systemName: { if #available(macOS 13.0, *) { return "apple.logo" } else { return "iphone" } }())
                                    .foregroundStyle(.primary)
                                    .font(.system(size: 12))
                                    .offset(x: -0.5, y:  -0.5)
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
                Divider().padding(.top, 5)
                HStack(spacing: 0) {
                    Text("Mute").font(.system(size: 10)).foregroundStyle(.secondary).padding(.trailing, 6)
                    Toggle(isOn: $mute) {}
                        .toggleStyle(.checkbox)
                        .accessibilityLabel(Text("Mute".local))
                        .scaleEffect(0.83)
                    Spacer()
                    Text("Preset").font(.system(size: 10)).foregroundStyle(.secondary).padding(.trailing, 2)
                    Picker("", selection: $presetKey) {
                        Text("Low".local).tag("low")
                        Text("Medium".local).tag("medium")
                        Text("High".local).tag("high")
                    }
                    .labelsHidden()
                    .buttonStyle(.borderless)
                    .scaleEffect(0.7)
                    .offset(y: -0.5)
                }.padding(.vertical, 4).padding(.leading, 10)
                Text("If you are on a call, enable \"Mute\"")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 1)
            }
        }.padding(5)
        .onAppear {
            isOpen = true
            Analytics.pickerOpened("device")
            devices = SCContext.getiDevice()
            // Enabling screen-capture devices for the first time causes connected iPhones/iPads
            // to appear a fraction of a second later; re-poll once if the list is still empty.
            if devices.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    guard isOpen else { return }
                    devices = SCContext.getiDevice()
                }
            }
        }
        // Closed without picking a device (after picking one the session has already ended)
        .onDisappear {
            isOpen = false
            Analytics.pickerClosed("device")
        }
        // Keep the list current when a device is plugged in or removed while the popover is open.
        // Notification names as strings: their Swift spellings differ between SDK versions.
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("AVCaptureDeviceWasConnectedNotification"))) { _ in
            devices = SCContext.getiDevice()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("AVCaptureDeviceWasDisconnectedNotification"))) { _ in
            devices = SCContext.getiDevice()
        }
    }
}

struct ActivityIndicator: View {
    
    @State var currentDegrees = 0.0
    @State private var timer: Timer?
    
    let colorGradient = LinearGradient(gradient: Gradient(colors: [
        .secondary, .secondary.opacity(0.75), .secondary.opacity(0.5), .secondary.opacity(0.2), .clear
    ]), startPoint: .leading, endPoint: .trailing)
    
    var body: some View {
        Circle()
            .trim(from: 0.0, to: 0.85)
            .stroke(colorGradient, style: StrokeStyle(lineWidth: 3))
            .frame(width: 18, height: 18)
            .rotationEffect(Angle(degrees: currentDegrees))
            .onAppear {
                timer?.invalidate()
                timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
                    withAnimation {
                        self.currentDegrees += 10
                    }
                }
            }
            .onDisappear {
                timer?.invalidate()
                timer = nil
            }
    }
}


