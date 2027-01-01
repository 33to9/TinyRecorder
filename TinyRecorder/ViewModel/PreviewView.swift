//
//  PreviewView.swift
//  TinyRecorder
//
//  Created by apple on 2024/12/10.
//

import AppKit
import Combine
import SwiftUI

struct PreviewView: View {
    /// Incremented each time the shared previewWindow presents a new file so older timers
    /// and background callbacks never clobber a newer preview.
    static var activeGeneration = 0

    private enum ExportKind {
        case gif
        case compact

        var progressTitle: String {
            switch self {
            case .gif: return "Exporting GIF…".local
            case .compact: return "Compressing…".local
            }
        }

        var doneNotificationTitle: String {
            switch self {
            case .gif: return "GIF Saved".local
            case .compact: return "Compact Video Saved".local
            }
        }
    }

    let frame: NSImage
    let filePath: String
    var generation: Int = 0
    private let sharingDelegate = SharingServicePickerDelegate()

    @State private var activePath: String
    @State private var activeDerivativeKind: ExportKind? = nil
    @State private var exportedGIFPath: String? = nil
    @State private var exportedCompactPath: String? = nil
    @State private var activeSize: String = ""
    @State private var isHovered: Bool = false
    @State private var isThumbHovered: Bool = false
    @State private var isDragging: Bool = false
    @State private var isSharing: Bool = false
    @State private var isCheckingDuration: Bool = false
    @State private var copiedFeedback: Bool = false
    @State private var exportKind: ExportKind? = nil
    @State private var exportProgress: Double = 0
    @State private var exportCancellation: ExportCancellation? = nil
    @State private var dismissWorkItem: DispatchWorkItem?
    @State private var closeWorkItem: DispatchWorkItem?
    @State private var copiedWorkItem: DispatchWorkItem?
    @State private var isClosingExplicitly: Bool = false
    @State private var isClosed: Bool = false
    @State private var nsWindow: NSWindow?
    @State private var opacity: Double = 0.0
    @AppStorage("copyToClipboard") private var copyToClipboard: Bool = false

    init(frame: NSImage, filePath: String, generation: Int = 0) {
        self.frame = frame
        self.filePath = filePath
        self.generation = generation
        self._activePath = State(initialValue: filePath)
    }

    private var isOriginalVideo: Bool {
        ["mp4", "mov"].contains(filePath.pathExtension.lowercased())
    }

    private var isExporting: Bool {
        exportKind != nil
    }

    private var isShowingDerivative: Bool {
        activePath != filePath
    }

    private var activeFileKind: String {
        switch activeDerivativeKind {
        case .gif: return "gif"
        case .compact: return "compact"
        case nil: return isOriginalVideo ? "video" : "audio"
        }
    }

    private var badgeText: String {
        let ext = activePath.pathExtension.uppercased()
        if activeSize.isEmpty { return ext }
        return "\(ext) • \(activeSize)"
    }

    private var gifskiAppURL: URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.sindresorhus.Gifski")
    }

    var body: some View {
        ZStack(alignment: Alignment(horizontal: .leading, vertical: .top)) {
            VStack(spacing: 0) {
                thumbnailArea
                Divider().opacity(0.45)
                actionBar
            }
            .background(
                Color.clear
                    .background(.ultraThickMaterial)
                    .environment(\.controlActiveState, .active)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
            )

            if isHovered && !isExporting && !isCheckingDuration {
                HoverButton(color: .buttonRed, secondaryColor: .buttonRedDark,
                            action: { closeWindow() }, label: {
                    ZStack {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(.white)
                        Image(systemName: "circle.fill")
                            .font(.system(size: 16))
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .black))
                            .foregroundStyle(.white)
                    }
                })
                .padding(6)
                .help("Close")
                .accessibilityLabel(Text("Close"))
            }
        }
        .frame(width: 292, height: 210)
        .opacity(opacity)
        .allowsHitTesting(!isClosingExplicitly && !isClosed)
        .onHover { hovering in
            isHovered = hovering
            updateAutoDismiss()
        }
        .background(WindowAccessor(onWindowOpen: { w in nsWindow = w }))
        .onAppear {
            refreshFileSize()
            withAnimation(.easeIn(duration: 0.25)) { opacity = 1.0 }
            updateAutoDismiss()
        }
        .onDisappear {
            dismissWorkItem?.cancel()
            dismissWorkItem = nil
            closeWorkItem?.cancel()
            closeWorkItem = nil
            copiedWorkItem?.cancel()
            copiedWorkItem = nil
        }
        .contextMenu {
            Button("Show in Finder") {
                revealActiveFile()
            }
            .disabled(isExporting || isCheckingDuration)
            Button("Copy") {
                copyActiveFile()
            }
            .disabled(isExporting)
            Button("Share…") {
                guard fd.fileExists(atPath: activePath) else { closeWindow(); return }
                showSharingServicePicker(for: activePath.url)
            }
            .disabled(isExporting || isCheckingDuration)
            if isOriginalVideo {
                Divider()
                Button("Trim") {
                    openTrimmer()
                }
                .disabled(isExporting || isCheckingDuration)
                Button("Make GIF") {
                    startGIFExport()
                }
                .disabled(isExporting || isCheckingDuration || activeDerivativeKind == .gif)
                Button("Compress for Sharing") {
                    startCompactExport()
                }
                .disabled(isExporting || isCheckingDuration || activeDerivativeKind == .compact)
                if let gifskiURL = gifskiAppURL {
                    Button("Open in Gifski") {
                        guard fd.fileExists(atPath: filePath) else { closeWindow(); return }
                        Analytics.previewAction("gifski", fileKind: "video")
                        NSWorkspace.shared.open([filePath.url], withApplicationAt: gifskiURL, configuration: NSWorkspace.OpenConfiguration())
                        closeWindow()
                    }
                    .disabled(isExporting || isCheckingDuration)
                }
            }
            Divider()
            Button("Move to Trash") {
                confirmAndTrashActiveFile()
            }
            .disabled(isExporting || isCheckingDuration)
            Button("Close") { closeWindow() }
                .disabled(isExporting || isCheckingDuration)
        }
    }

    private var thumbnailArea: some View {
        ZStack {
            Image(nsImage: frame)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .shadow(color: .black.opacity(0.22), radius: 3, y: 1.5)

            if isThumbHovered && !isExporting && !isDragging {
                ZStack {
                    Image(systemName: "circle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(.black)
                        .opacity(0.5)
                    Image(systemName: "play.circle")
                        .font(.system(size: 41))
                        .foregroundStyle(.white)
                        .shadow(radius: 4)
                }
                .allowsHitTesting(false)
            }

            if !isExporting {
                DraggableFileOverlay(
                    filePath: activePath,
                    dragImage: frame,
                    onClick: { openActiveFile() },
                    onHoverChange: { hovering in
                        isThumbHovered = hovering
                        if hovering {
                            isHovered = true
                        } else if let win = nsWindow, !win.frame.contains(NSEvent.mouseLocation) {
                            isHovered = false
                        }
                        updateAutoDismiss()
                    },
                    onDraggingChange: { dragging in
                        isDragging = dragging
                        updateAutoDismiss()
                    },
                    onDragDropped: {
                        Analytics.previewAction("drag", fileKind: activeFileKind)
                    }
                )
            }

            // Top-right switch back to original after creating a GIF / Compact copy.
            if isShowingDerivative && !isExporting && !isCheckingDuration {
                VStack {
                    HStack {
                        Spacer()
                        Button(action: {
                            activePath = filePath
                            activeDerivativeKind = nil
                            refreshFileSize()
                        }) {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text("Original")
                                    .font(.system(size: 10, weight: .medium))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.black.opacity(0.68))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }
                .padding(5)
            }

            // Bottom-right format + file size pill.
            if !isExporting && !badgeText.isEmpty {
                VStack {
                    Spacer()
                    HStack {
                        if isThumbHovered && !isDragging {
                            Text("Drag to share")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.92))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(Color.black.opacity(0.62))
                                .clipShape(Capsule())
                        }
                        Spacer()
                        Text(verbatim: badgeText)
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(isShowingDerivative ? Color.accentColor.opacity(0.88) : Color.black.opacity(0.65))
                            .clipShape(Capsule())
                    }
                }
                .padding(5)
                .allowsHitTesting(false)
            }

            // Inline export progress overlay.
            if let kind = exportKind {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.black.opacity(0.72))
                    VStack(spacing: 8) {
                        Text(verbatim: kind.progressTitle)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                        ProgressView(value: exportProgress, total: 1.0)
                            .progressViewStyle(.linear)
                            .tint(.white)
                            .frame(width: 170)
                        HStack(spacing: 12) {
                            Text(verbatim: "\(Int((exportProgress * 100).rounded()))%")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.85))
                            Button("Cancel") {
                                exportCancellation?.cancel()
                            }
                            .font(.system(size: 11, weight: .medium))
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    .padding(10)
                }
                .environment(\.colorScheme, .dark)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private var actionBar: some View {
        HStack(spacing: 4) {
            PreviewIconButton(
                systemName: copiedFeedback ? "checkmark" : "doc.on.doc",
                tint: copiedFeedback ? .green : .primary,
                disabled: isExporting,
                helpText: (copiedFeedback ? "Copied" : "Copy").local,
                action: { copyActiveFile() }
            )

            if isOriginalVideo {
                PreviewIconButton(
                    systemName: "scissors",
                    disabled: isExporting || isCheckingDuration,
                    helpText: "Trim".local,
                    action: { openTrimmer() }
                )

                let gifActive = (activeDerivativeKind == .gif)
                Button(action: { startGIFExport() }) {
                    Text(verbatim: "GIF")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(gifActive ? Color.white : Color.primary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(gifActive ? Color.accentColor : Color.primary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isExporting || isCheckingDuration || gifActive)
                .opacity((isExporting || isCheckingDuration) ? 0.4 : 1.0)
                .help("Make GIF")

                let compactActive = (activeDerivativeKind == .compact)
                PreviewIconButton(
                    systemName: "arrow.down.right.and.arrow.up.left",
                    tint: compactActive ? .accentColor : .primary,
                    isActive: compactActive,
                    disabled: isExporting || isCheckingDuration || compactActive,
                    helpText: "Compress for Sharing".local,
                    action: { startCompactExport() }
                )
            } else {
                PreviewIconButton(
                    systemName: "square.and.arrow.up",
                    disabled: isExporting || isCheckingDuration,
                    helpText: "Share…".local,
                    action: {
                        guard fd.fileExists(atPath: activePath) else { closeWindow(); return }
                        showSharingServicePicker(for: activePath.url)
                    }
                )
            }

            PreviewIconButton(
                systemName: "folder",
                disabled: isExporting || isCheckingDuration,
                helpText: "Show in Finder".local,
                action: {
                    revealActiveFile()
                }
            )

            Spacer()

            PreviewIconButton(
                systemName: "trash",
                tint: .secondary,
                disabled: isExporting || isCheckingDuration,
                helpText: "Move to Trash".local,
                action: { confirmAndTrashActiveFile() }
            )
        }
        .padding(.horizontal, 8)
        .frame(height: 36)
    }

    // MARK: - Actions

    private func refreshFileSize() {
        activeSize = MediaExporter.formattedFileSize(atPath: activePath) ?? ""
    }

    private func openActiveFile() {
        guard !isClosed, !isClosingExplicitly, !isExporting, !isCheckingDuration else { return }
        if fd.fileExists(atPath: activePath) {
            Analytics.previewAction("open", fileKind: activeFileKind)
            if activePath.pathExtension.lowercased() == "qma" {
                AppDelegate.shared.openQmaPlayer(url: activePath.url)
            } else {
                NSWorkspace.shared.open(activePath.url)
            }
            closeWindow()
        }
    }

    private func revealActiveFile() {
        guard !isClosed, !isClosingExplicitly, !isExporting, !isCheckingDuration else { return }
        if fd.fileExists(atPath: activePath) {
            Analytics.previewAction("finder", fileKind: activeFileKind)
            NSWorkspace.shared.activateFileViewerSelecting([activePath.url])
        }
        closeWindow()
    }

    private func copyActiveFile() {
        guard fd.fileExists(atPath: activePath) else { return }
        Analytics.previewAction("copy", fileKind: activeFileKind)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([activePath.url as NSURL])
        copiedFeedback = true
        copiedWorkItem?.cancel()
        let item = DispatchWorkItem {
            copiedFeedback = false
        }
        copiedWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: item)
    }

    private func openTrimmer() {
        guard !isClosed, !isClosingExplicitly, !isExporting, !isCheckingDuration else { return }
        guard fd.fileExists(atPath: filePath) else { closeWindow(); return }
        if AppDelegate.shared.openVideoTrimmer(url: filePath.url) {
            Analytics.previewAction("trim", fileKind: "video")
        }
        closeWindow()
    }

    private func startGIFExport() {
        guard !isClosed, !isClosingExplicitly, !isExporting, !isCheckingDuration, activeDerivativeKind != .gif else { return }
        if let existing = exportedGIFPath, fd.fileExists(atPath: existing) {
            activePath = existing
            activeDerivativeKind = .gif
            refreshFileSize()
            updateAutoDismiss()
            return
        }
        exportedGIFPath = nil
        guard fd.fileExists(atPath: filePath) else { closeWindow(); return }
        isCheckingDuration = true
        cancelDismiss()
        let url = filePath.url
        MediaExporter.loadVideoDuration(at: url) { duration in
            isCheckingDuration = false
            guard isCurrent, !isClosed, !isClosingExplicitly else { return }
            guard fd.fileExists(atPath: filePath) else { closeWindow(); return }
            if duration > 60 {
                cancelDismiss()
                isSharing = true
                NSApp.activate(ignoringOtherApps: true)
                let alert = createAlert(
                    level: .informational,
                    title: "Long Video for GIF",
                    message: "GIFs work best for short clips under 60 seconds. You can trim the video first, or export the full clip as a GIF.",
                    button1: "Trim First",
                    button2: "Export GIF"
                )
                alert.addButton(withTitle: "Cancel".local)
                let response = alert.runModal()
                isSharing = false
                guard isCurrent, !isClosed, !isClosingExplicitly else { return }
                switch response {
                case .alertFirstButtonReturn:
                    openTrimmer()
                    return
                case .alertSecondButtonReturn:
                    guard fd.fileExists(atPath: filePath) else { closeWindow(); return }
                    break
                default:
                    updateAutoDismiss()
                    return
                }
            }
            runExport(kind: .gif)
        }
    }

    private func startCompactExport() {
        guard !isClosed, !isClosingExplicitly, !isExporting, !isCheckingDuration, activeDerivativeKind != .compact else { return }
        if let existing = exportedCompactPath, fd.fileExists(atPath: existing) {
            activePath = existing
            activeDerivativeKind = .compact
            refreshFileSize()
            updateAutoDismiss()
            return
        }
        exportedCompactPath = nil
        guard fd.fileExists(atPath: filePath) else { closeWindow(); return }
        runExport(kind: .compact)
    }

    private func runExport(kind: ExportKind) {
        let token = ExportCancellation()
        exportKind = kind
        exportProgress = 0
        exportCancellation = token
        cancelDismiss()

        let sourceURL = filePath.url
        let startedAt = Date()
        let sourceBytes = DiskSpace.fileSize(at: sourceURL.path)
        let kindName = (kind == .gif) ? "gif" : "compact"
        let onProgress: (Double) -> Void = { p in
            guard isCurrent else { return }
            exportProgress = p
        }
        let onComplete: (Result<URL, Error>) -> Void = { result in
            if isCurrent {
                exportKind = nil
                exportCancellation = nil
            }
            switch result {
            case .success(let outputURL):
                Analytics.exportCompleted(
                    kind: kindName,
                    durationSeconds: Date().timeIntervalSince(startedAt),
                    sourceBytes: sourceBytes,
                    outputBytes: DiskSpace.fileSize(at: outputURL.path)
                )
                if copyToClipboard {
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    pasteboard.writeObjects([outputURL as NSURL])
                }
                if isCurrent && nsWindow?.isVisible == true {
                    switch kind {
                    case .gif: exportedGIFPath = outputURL.path
                    case .compact: exportedCompactPath = outputURL.path
                    }
                    activePath = outputURL.path
                    activeDerivativeKind = kind
                    if copyToClipboard {
                        copiedWorkItem?.cancel()
                        copiedFeedback = true
                        let item = DispatchWorkItem { copiedFeedback = false }
                        copiedWorkItem = item
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: item)
                    }
                    refreshFileSize()
                    updateAutoDismiss()
                } else {
                    SCContext.showNotification(
                        title: kind.doneNotificationTitle,
                        body: String(format: "File saved to: %@".local, outputURL.path),
                        id: "quickrecorder.export.\(UUID().uuidString)"
                    )
                }
            case .failure(let error):
                if case MediaExportError.cancelled = error {
                    Analytics.exportFailed(kind: kindName, reason: "cancelled")
                    if isCurrent { updateAutoDismiss() }
                    return
                }
                if case MediaExportError.alreadyCompact = error {
                    Analytics.exportFailed(kind: kindName, reason: "alreadyCompact")
                    SCContext.showNotification(
                        title: "Already Compact".local,
                        body: error.localizedDescription,
                        id: "quickrecorder.compact.\(UUID().uuidString)"
                    )
                    if isCurrent { updateAutoDismiss() }
                    return
                }
                if case MediaExportError.lowDiskSpace = error {
                    Analytics.exportFailed(kind: kindName, reason: "lowDiskSpace")
                } else if case MediaExportError.noVideoTrack = error {
                    Analytics.exportFailed(kind: kindName, reason: "noVideoTrack")
                } else {
                    Analytics.exportFailed(kind: kindName, reason: "error", error: error)
                }
                SCContext.showNotification(
                    title: "Failed to save file".local,
                    body: error.localizedDescription,
                    id: "quickrecorder.error.\(UUID().uuidString)"
                )
                if isCurrent { updateAutoDismiss() }
            }
        }

        switch kind {
        case .gif:
            MediaExporter.exportGIF(from: sourceURL, cancellation: token, progress: onProgress, completion: onComplete)
        case .compact:
            MediaExporter.exportCompactMP4(from: sourceURL, cancellation: token, progress: onProgress, completion: onComplete)
        }
    }

    private func confirmAndTrashActiveFile() {
        guard !isClosed, !isClosingExplicitly, !isExporting, !isCheckingDuration else { return }
        let targetPath = activePath
        guard fd.fileExists(atPath: targetPath) else { closeWindow(); return }
        cancelDismiss()
        isSharing = true
        NSApp.activate(ignoringOtherApps: true)
        // Default button is Cancel so pressing Return by accident never deletes a recording.
        let alert = createAlert(level: .warning, title: "Move this recording to the Trash?",
                                message: targetPath.lastPathComponent,
                                button1: "Cancel", button2: "Move to Trash")
        let response = alert.runModal()
        isSharing = false
        guard isCurrent, !isClosed, !isClosingExplicitly else { return }
        guard response == .alertSecondButtonReturn else {
            updateAutoDismiss()
            return
        }
        let trashedKind = activeFileKind
        do {
            try fd.trashItem(at: targetPath.url, resultingItemURL: nil)
            Analytics.previewAction("trash", fileKind: trashedKind)
        } catch {
            print("Failed to move file to Trash: \(error.localizedDescription)")
            SCContext.showNotification(
                title: "Failed to move file to Trash".local,
                body: error.localizedDescription,
                id: "quickrecorder.trash.error.\(UUID().uuidString)"
            )
            updateAutoDismiss()
            return
        }
        // If user trashed an exported GIF/Compact copy, clear its cache and return to the untouched original.
        if targetPath == exportedGIFPath { exportedGIFPath = nil }
        if targetPath == exportedCompactPath { exportedCompactPath = nil }
        if targetPath != filePath && fd.fileExists(atPath: filePath) {
            activePath = filePath
            activeDerivativeKind = nil
            refreshFileSize()
            updateAutoDismiss()
        } else {
            closeWindow()
        }
    }

    // MARK: - Window Lifecycle

    private var isCurrent: Bool { generation == PreviewView.activeGeneration }

    private var shouldPauseDismiss: Bool {
        isHovered || isThumbHovered || isDragging || isSharing || isExporting || isCheckingDuration
    }

    private func cancelDismiss() {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        guard !isClosingExplicitly else { return }
        if let pendingClose = closeWorkItem {
            pendingClose.cancel()
            closeWorkItem = nil
            withAnimation(.easeOut(duration: 0.12)) { opacity = 1.0 }
        }
    }

    private func updateAutoDismiss() {
        guard !isClosingExplicitly, !isClosed else { return }
        if shouldPauseDismiss {
            cancelDismiss()
        } else {
            scheduleDismiss()
        }
    }

    private func scheduleDismiss() {
        guard !isClosingExplicitly, !isClosed else { return }
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        guard closeWorkItem == nil else { return }
        let item = DispatchWorkItem {
            if isCurrent && !isClosingExplicitly && !shouldPauseDismiss {
                closeWindow(rescuable: true)
            }
        }
        dismissWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: item)
    }

    private func closeWindow(rescuable: Bool = false) {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        guard isCurrent, !isClosed else { return }
        if !rescuable {
            guard !isClosingExplicitly else { return }
            isClosingExplicitly = true
        }
        closeWorkItem?.cancel()
        withAnimation(.easeIn(duration: 0.2)) { opacity = 0.0 }
        let work = DispatchWorkItem {
            closeWorkItem = nil
            guard isCurrent else { return }
            if rescuable && (isExporting || isCheckingDuration || shouldPauseDismiss) {
                withAnimation(.easeOut(duration: 0.12)) { opacity = 1.0 }
                return
            }
            isClosed = true
            PreviewView.activeGeneration += 1
            nsWindow?.close()
            nsWindow?.contentView = nil
        }
        closeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    private func showSharingServicePicker(for url: URL) {
        guard !isClosed, !isClosingExplicitly, !isExporting, !isCheckingDuration else { return }
        if let window = nsWindow, let contentView = window.contentView {
            cancelDismiss()
            isSharing = true
            let sharedKind = activeFileKind
            sharingDelegate.onDidChooseService = { service in
                isSharing = false
                if service != nil {
                    Analytics.previewAction("share", fileKind: sharedKind)
                    DispatchQueue.main.async { closeWindow() }
                } else {
                    DispatchQueue.main.async { updateAutoDismiss() }
                }
            }
            let sharingPicker = NSSharingServicePicker(items: [url])
            sharingPicker.delegate = sharingDelegate
            let mouseInWindow = window.convertPoint(fromScreen: NSEvent.mouseLocation)
            let mouseInView = contentView.convert(mouseInWindow, from: nil)
            let anchor = contentView.bounds.contains(mouseInView)
                ? mouseInView
                : NSPoint(x: contentView.bounds.midX, y: 18)
            let anchorRect = NSRect(x: anchor.x - 1, y: anchor.y - 1, width: 2, height: 2)
            sharingPicker.show(relativeTo: anchorRect, of: contentView, preferredEdge: .minY)
        }
    }
}

private struct PreviewIconButton: View {
    let systemName: String
    var tint: Color = .primary
    var isActive: Bool = false
    var disabled: Bool = false
    let helpText: String
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 26, height: 24)
                .background(
                    isActive
                        ? Color.accentColor.opacity(0.16)
                        : (hovered && !disabled ? Color.primary.opacity(0.1) : Color.clear)
                )
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity((disabled && !isActive) ? 0.4 : 1.0)
        .onHover { hovered = $0 }
        .help(Text(verbatim: helpText))
        .accessibilityLabel(Text(verbatim: helpText))
    }
}

// MARK: - Native AppKit File Drag Source

private struct DraggableFileOverlay: NSViewRepresentable {
    let filePath: String
    let dragImage: NSImage
    let onClick: () -> Void
    let onHoverChange: (Bool) -> Void
    let onDraggingChange: (Bool) -> Void
    let onDragDropped: () -> Void

    func makeNSView(context: Context) -> DraggableFileNSView {
        let view = DraggableFileNSView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ nsView: DraggableFileNSView, context: Context) {
        nsView.filePath = filePath
        nsView.dragThumbnail = dragImage
        nsView.onClick = onClick
        nsView.onHoverChange = onHoverChange
        nsView.onDraggingChange = onDraggingChange
        nsView.onDragDropped = onDragDropped
    }
}

private final class DraggableFileNSView: NSView, NSDraggingSource {
    var filePath: String = ""
    var dragThumbnail: NSImage?
    var onClick: (() -> Void)?
    var onHoverChange: ((Bool) -> Void)?
    var onDraggingChange: ((Bool) -> Void)?
    var onDragDropped: (() -> Void)?

    private var mouseDownPoint: NSPoint?
    private var didBeginDrag = false
    private var hoverTrackingArea: NSTrackingArea?

    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = hoverTrackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        onHoverChange?(true)
    }

    override func mouseExited(with event: NSEvent) {
        onHoverChange?(false)
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        didBeginDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didBeginDrag, let start = mouseDownPoint else { return }
        let current = convert(event.locationInWindow, from: nil)
        guard hypot(current.x - start.x, current.y - start.y) >= 4 else { return }
        guard FileManager.default.fileExists(atPath: filePath) else { return }

        didBeginDrag = true
        let fileURL = URL(fileURLWithPath: filePath) as NSURL
        let item = NSDraggingItem(pasteboardWriter: fileURL)

        let badge = makeDragBadgeImage()
        let badgeSize = badge.size
        let frame = NSRect(
            x: current.x - badgeSize.width / 2,
            y: current.y - badgeSize.height / 2,
            width: badgeSize.width,
            height: badgeSize.height
        )
        item.setDraggingFrame(frame, contents: badge)
        onDraggingChange?(true)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        let shouldClick = !didBeginDrag && mouseDownPoint != nil
        mouseDownPoint = nil
        didBeginDrag = false
        if shouldClick {
            onClick?()
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        var view = superview
        while let current = view {
            if let m = current.menu(for: event) { return m }
            view = current.superview
        }
        return super.menu(for: event)
    }

    override func rightMouseDown(with event: NSEvent) {
        super.rightMouseDown(with: event)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        return .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        didBeginDrag = false
        mouseDownPoint = nil
        onDraggingChange?(false)
        if !operation.isEmpty {
            onDragDropped?()
        }
    }

    private func makeDragBadgeImage() -> NSImage {
        guard let src = dragThumbnail, src.size.width > 0, src.size.height > 0 else {
            return NSWorkspace.shared.icon(forFile: filePath)
        }
        let maxW: CGFloat = 176
        let maxH: CGFloat = 112
        let ratio = min(maxW / src.size.width, maxH / src.size.height, 1.0)
        let size = NSSize(width: max(48, (src.size.width * ratio).rounded()),
                          height: max(36, (src.size.height * ratio).rounded()))
        let img = NSImage(size: size)
        img.lockFocus()
        let rect = NSRect(origin: .zero, size: size)
        NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).addClip()
        src.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 0.92)
        img.unlockFocus()
        return img
    }
}

class SharingServicePickerDelegate: NSObject, NSSharingServicePickerDelegate {
    var onDidChooseService: ((NSSharingService?) -> Void)?

    func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        onDidChooseService?(service)
    }
}
