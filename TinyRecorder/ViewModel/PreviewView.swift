//
//  PreviewView.swift
//  TinyRecorder
//
//  Created by apple on 2024/12/10.
//

import SwiftUI
import Combine

struct PreviewView: View {
    /// 共享的 previewWindow 每显示一次新预览就递增；旧预览的定时关闭据此失效，避免误关新预览
    static var activeGeneration = 0
    
    let frame: NSImage
    let filePath: String
    var generation: Int = 0
    private let sharingDelegate = SharingServicePickerDelegate()
    @State private var isHovered: Bool = false
    @State private var isHovered2: Bool = false
    @State private var isSharing: Bool = false
    @State private var dismissWorkItem: DispatchWorkItem?
    @State private var nsWindow: NSWindow?
    @State private var opacity: Double = 0.0
    @AppStorage("trimAfterRecord")  private var trimAfterRecord: Bool = false

    private var isVideoFile: Bool {
        ["mp4", "mov"].contains(filePath.pathExtension.lowercased())
    }
    
    var body: some View {
        ZStack(alignment: Alignment(horizontal: .leading, vertical: .top)) {
            ZStack {
                Color.clear
                    .background(.ultraThickMaterial)
                    .environment(\.controlActiveState, .active)
                    .cornerRadius(6)
                ZStack {
                    Image(nsImage: frame)
                        .resizable().scaledToFit()
                        .shadow(color: .black.opacity(0.2), radius: 3, y: 1.5)
                    if isHovered2 {
                        Button(action: {
                            if fd.fileExists(atPath: filePath) {
                                NSWorkspace.shared.open(filePath.url)
                                closeWindow()
                            }
                        }, label: {
                            ZStack {
                                Image(systemName: "circle.fill")
                                    .font(.system(size: 49))
                                    .foregroundStyle(.black)
                                    .opacity(0.5)
                                Image(systemName: "play.circle")
                                    .font(.system(size: 50))
                                    .foregroundStyle(.white)
                                    .shadow(radius: 4)
                            }
                        }).buttonStyle(.plain)
                    }
                }
                .onHover(perform: { isHovered2 = $0 })
                .padding(8)
            }
            if isHovered {
                HoverButton(color: .buttonRed, secondaryColor: .buttonRedDark,
                            action: { closeWindow() }, label: {
                    ZStack {
                        Image(systemName: "circle.fill")
                            .font(.title)
                            .foregroundStyle(.white)
                        Image(systemName: "circle.fill")
                            .font(.title2)
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .black))
                            .foregroundStyle(.white)
                    }
                }).padding(4)
            }
        }
        .opacity(opacity)
        .onHover(perform: { isHovered = $0 })
        .background(WindowAccessor(onWindowOpen: { w in nsWindow = w }))
        .onAppear {
            withAnimation(.easeIn(duration: 0.3)) { opacity = 1.0 }
            scheduleDismiss()
        }
        .onDisappear {
            cancelDismiss()
        }
        .onChange(of: isHovered) { newValue in
            if newValue {
                cancelDismiss()
            } else {
                scheduleDismiss()
            }
        }
        .contextMenu {
            Button("Show in Finder") {
                if fd.fileExists(atPath: filePath) {
                    NSWorkspace.shared.activateFileViewerSelecting([filePath.url])
                }
                closeWindow()
            }
            Button("Move to Trash") {
                guard fd.fileExists(atPath: filePath) else { closeWindow(); return }
                cancelDismiss()
                isSharing = true
                // 先确认，再移到废纸篓（可在访达中恢复）；默认按钮为“取消”以防误按回车删除
                let alert = createAlert(level: .warning, title: "Move this recording to the Trash?",
                                        message: filePath.lastPathComponent,
                                        button1: "Cancel", button2: "Move to Trash")
                let response = alert.runModal()
                isSharing = false
                guard response == .alertSecondButtonReturn else {
                    scheduleDismiss()
                    return
                }
                do {
                    try fd.trashItem(at: filePath.url, resultingItemURL: nil)
                } catch {
                    print("Failed to move file to Trash: \(error.localizedDescription)")
                }
                closeWindow()
            }
            Divider()
            Button("Copy") {
                if fd.fileExists(atPath: filePath) {
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    pasteboard.writeObjects([filePath.url as NSURL])
                }
                closeWindow()
            }
            Button("Share…") {
                guard fd.fileExists(atPath: filePath) else { closeWindow(); return }
                showSharingServicePicker(for: filePath.url)
            }
            Divider()
            if !trimAfterRecord && isVideoFile {
                Button("Trim") {
                    if fd.fileExists(atPath: filePath) {
                        AppDelegate.shared.createNewWindow(view: VideoTrimmerView(videoURL: filePath.url), title: filePath.lastPathComponent, only: false)
                    }
                    closeWindow()
                }
            }
            if #available(macOS 13, *) {
                if isVideoFile {
                    Button("Make GIF") {
                        guard fd.fileExists(atPath: filePath) else { closeWindow(); return }
                        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.sindresorhus.Gifski") {
                            makeGif(appURL: appURL)
                            closeWindow()
                        } else {
                            cancelDismiss()
                            isSharing = true
                            let alert = createAlert(title: "Gifski not found",
                                                    message: "Please install \"Gifski\" first to make GIF!",
                                                    button1: "Open App Store", button2: "Cancel").runModal()
                            isSharing = false
                            if alert == .alertFirstButtonReturn {
                                openURL("https://apps.apple.com/app/id1351639930")
                                closeWindow()
                            } else {
                                scheduleDismiss()
                            }
                        }
                    }
                    Divider()
                }
            }
            Button("Close") { closeWindow() }
        }
    }
    
    func openURL(_ urlString: String) {
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }
    
    /// 本预览是否仍是共享窗口当前显示的那一个
    private var isCurrent: Bool { generation == PreviewView.activeGeneration }

    private func cancelDismiss() {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
    }

    private func scheduleDismiss() {
        cancelDismiss()
        let item = DispatchWorkItem {
            if isCurrent && !isHovered && !isSharing { closeWindow() }
        }
        dismissWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: item)
    }
    
    private func closeWindow() {
        cancelDismiss()
        // 已被更新的预览替换：不要关闭共享窗口
        guard isCurrent else { return }
        withAnimation(.easeIn(duration: 0.2)) { opacity = 0.0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            if isCurrent {
                nsWindow?.close()
                nsWindow?.contentView = nil
            }
        }
    }
    
    private func makeGif(appURL: URL) {
        NSWorkspace.shared.open([filePath.url], withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration())
    }
    
    private func showSharingServicePicker(for url: URL) {
        if let window = nsWindow, let contentView = window.contentView {
            cancelDismiss()
            isSharing = true
            sharingDelegate.onDidChooseService = { service in
                isSharing = false
                if service != nil {
                    DispatchQueue.main.async { closeWindow() }
                } else {
                    DispatchQueue.main.async { scheduleDismiss() }
                }
            }
            let sharingPicker = NSSharingServicePicker(items: [url])
            sharingPicker.delegate = sharingDelegate
            sharingPicker.show(relativeTo: .zero, of: contentView, preferredEdge: .minY)
        }
    }
}

// 自定义 NSSharingServicePickerDelegate
class SharingServicePickerDelegate: NSObject, NSSharingServicePickerDelegate {
    var onDidChooseService: ((NSSharingService?) -> Void)?
    
    func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        onDidChooseService?(service)
    }
}
