//
//  ContentView.swift
//  TinyRecorder
//
//  Created by apple on 2024/4/16.
//

import SwiftUI
import AVFoundation
import ScreenCaptureKit

struct ContentViewNew: View {
    @State private var window: NSWindow?
    @State private var xmarkGlowing = false
    @State private var infoGlowing = false
    @State private var micGlowing = false
    @State private var isPopoverShowing = false
    @AppStorage("showOnDock") private var showOnDock: Bool = true
    @AppStorage("showMenubar") private var showMenubar: Bool = true
    @ObservedObject private var sparkleDelegate = SparkleUpdaterDelegate.shared

    var appDelegate = AppDelegate.shared
    
    var body: some View {
        ZStack {
            ZStack {
                if isTodayChristmas() && isAllowChristmas() {
                    let images = ["snowflake1", "snowflake2", "snowflake3", "christmasTree1", "christmasTree2"]
                    SurpriseView(snowflakes: images, width: 520, height: 200, velocity: 16, lifetime: 30, alphaSpeed: -0.05)
                } else if isChineseNewYear() && isAllowChineseNewYear() {
                    let images = ["fuzi1", "fuzi2", "fuzi3", "hongbao1", "hongbao3"]
                    SurpriseView(snowflakes: images, width: 520, height: 200, velocity: 16, lifetime: 30, alphaSpeed: -0.05)
                }
            }.opacity(0.5)
            VStack {
                if let version = sparkleDelegate.pendingUpdateVersion {
                    UpdateAvailableBanner(version: version) {
                        PopoverState.shared.isShowing = false
                        closeMainWindow()
                        sparkleDelegate.showPendingUpdate()
                    }
                    .padding(.bottom, 4)
                }
                HStack {
                    Button(action: {
                        PopoverState.shared.isShowing = false
                        closeMainWindow()
                        appDelegate.createNewWindow(view: ScreenSelector(), title: "Screen Selector".local)
                    }, label: {
                        SelectorView(title: "Screen".local, symbol: "tv.inset.filled").cornerRadius(8)
                    }).buttonStyle(.plain)
                    Divider().frame(height: 70)
                    Button(action: {
                        PopoverState.shared.isShowing = false
                        closeMainWindow()
                        appDelegate.withFreshScreenContent {
                            appDelegate.startAreaSelection()
                        }
                    }, label: {
                        SelectorView(title: "Screen Area".local, symbol: "viewfinder").cornerRadius(8)
                    }).buttonStyle(.plain)
                    Divider().frame(height: 70)
                    Button(action: {
                        PopoverState.shared.isShowing = false
                        closeMainWindow()
                        appDelegate.createNewWindow(view: AppSelector(), title: "App Selector".local)
                    }, label: {
                        SelectorView(title: "Application".local, symbol: "app", overlayer: "App")
                            .cornerRadius(8)
                    }).buttonStyle(.plain)
                    Divider().frame(height: 70)
                    Button(action: {
                        PopoverState.shared.isShowing = false
                        closeMainWindow()
                        appDelegate.createNewWindow(view: WinSelector(), title: "Window Selector".local)
                    }, label: {
                        SelectorView(title: "Window".local, symbol: "macwindow").cornerRadius(8)
                    }).buttonStyle(.plain)
                }
                HStack(spacing: 27) {
                    VStack { Divider().frame(width: 100) }
                    VStack { Divider().frame(width: 100) }
                    VStack { Divider().frame(width: 100) }
                    VStack { Divider().frame(width: 100) }
                }
                HStack {
                    ZStack(alignment: Alignment(horizontal: .center, vertical: .bottom)) {
                        Button(action: {
                            PopoverState.shared.isShowing = false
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
                    }.frame(height: 80)
                    Divider().frame(height: 70)
                    Button(action: {
                        isPopoverShowing = true
                    }, label: {
                        SelectorView(title: "Mobile Device".local, symbol: "apps.ipad").cornerRadius(8)
                    }).buttonStyle(.plain)
                        .popover(isPresented: $isPopoverShowing, arrowEdge: .bottom) {
                            iDevicePopoverView(closePopover: {
                                isPopoverShowing = false
                                PopoverState.shared.isShowing = false
                            })
                        }
                    Divider().frame(height: 70)
                    Button(action: {
                        PopoverState.shared.isShowing = false
                        closeMainWindow()
                        appDelegate.openSettingPanel()
                    }, label: {
                        SelectorView(title: "Preferences".local, symbol: "gearshape").cornerRadius(8)
                    }).buttonStyle(.plain)
                    Divider().frame(height: 70)
                    Button(action: {
                        NSApp.terminate(self)
                    }, label: {
                        SelectorView(title: "Quit".local, symbol: "xmark.circle")
                            .cornerRadius(8)
                            .foregroundStyle(.darkMyRed)
                    }).buttonStyle(.plain)
                }
            }.padding(10)
        }
    }
}
