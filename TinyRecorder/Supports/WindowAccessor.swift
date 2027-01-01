//
//  WindowAccessor.swift
//  xHistory
//
//  Created by apple on 2024/11/7.
//

import AppKit
import SwiftUI

struct WindowAccessor: NSViewRepresentable {
    var onWindowOpen: ((NSWindow?) -> Void)?
    var onWindowActive: ((NSWindow?) -> Void)?
    var onWindowDeactivate: ((NSWindow?) -> Void)?
    var onWindowClose: (() -> Void)?
    var onVisibilityChange: ((Bool) -> Void)?

    func makeNSView(context: Context) -> ObserverView {
        let view = ObserverView()
        view.onWindowOpen = onWindowOpen
        view.onWindowActive = onWindowActive
        view.onWindowDeactivate = onWindowDeactivate
        view.onWindowClose = onWindowClose
        view.onVisibilityChange = onVisibilityChange
        return view
    }

    func updateNSView(_ nsView: ObserverView, context: Context) {
        nsView.onWindowOpen = onWindowOpen
        nsView.onWindowActive = onWindowActive
        nsView.onWindowDeactivate = onWindowDeactivate
        nsView.onWindowClose = onWindowClose
        nsView.onVisibilityChange = onVisibilityChange
    }

    /// Observes window lifecycle via NotificationCenter instead of replacing `window.delegate`,
    /// preserving DocumentGroup, Settings, and SwiftUI system window delegates.
    final class ObserverView: NSView {
        var onWindowOpen: ((NSWindow?) -> Void)?
        var onWindowActive: ((NSWindow?) -> Void)?
        var onWindowDeactivate: ((NSWindow?) -> Void)?
        var onWindowClose: (() -> Void)?
        var onVisibilityChange: ((Bool) -> Void)?

        private weak var observedWindow: NSWindow?
        private var observers: [NSObjectProtocol] = []
        private var lastReportedVisibility: Bool?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window !== observedWindow else { return }
            removeObservers()
            observedWindow = window
            guard let window else {
                reportVisibility(false)
                return
            }
            let center = NotificationCenter.default
            observers.append(center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                self?.reportVisibility(false)
                self?.onWindowClose?()
            })
            observers.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self, weak window] _ in
                self?.onWindowActive?(window)
                self?.refreshVisibility()
            })
            observers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self, weak window] _ in
                self?.onWindowDeactivate?(window)
                self?.refreshVisibility()
            })
            if onVisibilityChange != nil {
                observers.append(center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                    self?.refreshVisibility()
                })
                observers.append(center.addObserver(forName: NSWindow.willMiniaturizeNotification, object: window, queue: .main) { [weak self] _ in
                    self?.reportVisibility(false)
                })
                observers.append(center.addObserver(forName: NSWindow.didDeminiaturizeNotification, object: window, queue: .main) { [weak self] _ in
                    DispatchQueue.main.async { self?.refreshVisibility() }
                })
                observers.append(center.addObserver(forName: NSApplication.didHideNotification, object: NSApp, queue: .main) { [weak self] _ in
                    self?.reportVisibility(false)
                })
                observers.append(center.addObserver(forName: NSApplication.didUnhideNotification, object: NSApp, queue: .main) { [weak self] _ in
                    DispatchQueue.main.async { self?.refreshVisibility() }
                })
                observers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: NSApp, queue: .main) { [weak self] _ in
                    DispatchQueue.main.async { self?.refreshVisibility() }
                })
                observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: NSApp, queue: .main) { [weak self] _ in
                    DispatchQueue.main.async { self?.refreshVisibility() }
                })
            }
            DispatchQueue.main.async { [weak self, weak window] in
                self?.onWindowOpen?(window)
                self?.refreshVisibility()
            }
        }

        private func refreshVisibility() {
            guard onVisibilityChange != nil else { return }
            guard let window = observedWindow,
                  !NSApp.isHidden,
                  window.isVisible,
                  !window.isMiniaturized,
                  window.occlusionState.contains(.visible) else {
                reportVisibility(false)
                return
            }
            reportVisibility(true)
        }

        private func reportVisibility(_ visible: Bool) {
            guard let handler = onVisibilityChange else { return }
            guard lastReportedVisibility != visible else { return }
            lastReportedVisibility = visible
            handler(visible)
        }

        private func removeObservers() {
            for observer in observers {
                NotificationCenter.default.removeObserver(observer)
            }
            observers.removeAll()
        }

        deinit {
            removeObservers()
        }
    }
}

/// Empty space that moves its window when dragged. Put it behind a borderless panel's
/// controls: `isMovableByWindowBackground` alone may not move a window from SwiftUI
/// content, which left the main toolbar stuck in place (#8).
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    final class DragView: NSView {
        // The toolbar is a non-activating panel: its first click must start the drag too
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}
