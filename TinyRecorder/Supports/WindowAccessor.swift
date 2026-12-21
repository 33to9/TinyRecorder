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

    func makeNSView(context: Context) -> ObserverView {
        let view = ObserverView()
        view.onWindowOpen = onWindowOpen
        view.onWindowActive = onWindowActive
        view.onWindowDeactivate = onWindowDeactivate
        view.onWindowClose = onWindowClose
        return view
    }

    func updateNSView(_ nsView: ObserverView, context: Context) {
        nsView.onWindowOpen = onWindowOpen
        nsView.onWindowActive = onWindowActive
        nsView.onWindowDeactivate = onWindowDeactivate
        nsView.onWindowClose = onWindowClose
    }

    /// Observes window lifecycle via NotificationCenter instead of replacing `window.delegate`,
    /// preserving DocumentGroup, Settings, and SwiftUI system window delegates.
    final class ObserverView: NSView {
        var onWindowOpen: ((NSWindow?) -> Void)?
        var onWindowActive: ((NSWindow?) -> Void)?
        var onWindowDeactivate: ((NSWindow?) -> Void)?
        var onWindowClose: (() -> Void)?

        private weak var observedWindow: NSWindow?
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window !== observedWindow else { return }
            removeObservers()
            observedWindow = window
            guard let window else { return }
            let center = NotificationCenter.default
            observers.append(center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                self?.onWindowClose?()
            })
            observers.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self, weak window] _ in
                self?.onWindowActive?(window)
            })
            observers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self, weak window] _ in
                self?.onWindowDeactivate?(window)
            })
            DispatchQueue.main.async { [weak self, weak window] in
                self?.onWindowOpen?(window)
            }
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
