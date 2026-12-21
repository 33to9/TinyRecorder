//
//  Sparkle.swift
//  TinyRecorder
//
//  Created by apple on 2024/5/2.
//

import AppKit
import SwiftUI
import Sparkle

/// Prevents automatic update checks, update dialogs, or relaunches from interrupting an active
/// recording, countdown, or post-recording audio mix/export.
final class SparkleUpdaterDelegate: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    static let shared = SparkleUpdaterDelegate()

    private var pendingInstallHandler: (() -> Void)?
    private var retryTimer: Timer?

    private static var isBusy: Bool {
        SCContext.streamType != nil || PopoverState.shared.isCountingDown || SCContext.pendingMixes > 0
    }

    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        if case .updatesInBackground = updateCheck, Self.isBusy {
            throw NSError(
                domain: "com.33to9.TinyRecorder.Sparkle",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Deferred background update check while recording."]
            )
        }
    }

    func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem, untilInvoking installHandler: @escaping () -> Void) -> Bool {
        guard Self.isBusy else { return false }
        pendingInstallHandler = installHandler
        if retryTimer == nil {
            let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
                self?.resumePendingInstallIfIdle()
            }
            RunLoop.main.add(timer, forMode: .common)
            retryTimer = timer
        }
        return true
    }

    private func resumePendingInstallIfIdle() {
        guard !Self.isBusy, let handler = pendingInstallHandler else { return }
        pendingInstallHandler = nil
        retryTimer?.invalidate()
        retryTimer = nil
        handler()
    }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        !Self.isBusy
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if handleShowingUpdate {
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}

// This view model class publishes when new updates can be checked by the user
final class CheckForUpdatesViewModel: ObservableObject {
    @Published var canCheckForUpdates = false

    init(updater: SPUUpdater) {
        updater.publisher(for: \.canCheckForUpdates)
            .assign(to: &$canCheckForUpdates)
    }
}

// This is the view for the Check for Updates menu item
// Note this intermediate view is necessary for the disabled state on the menu item to work properly before Monterey.
// See https://stackoverflow.com/questions/68553092/menu-not-updating-swiftui-bug for more info
struct CheckForUpdatesView: View {
    @StateObject private var checkForUpdatesViewModel: CheckForUpdatesViewModel
    private let updater: SPUUpdater
    
    init(updater: SPUUpdater) {
        self.updater = updater
        self._checkForUpdatesViewModel = StateObject(wrappedValue: CheckForUpdatesViewModel(updater: updater))
    }
    
    var body: some View {
        Button("Check for Updates…", action: updater.checkForUpdates)
            .disabled(!checkForUpdatesViewModel.canCheckForUpdates)
    }
}

struct UpdaterSettingsView: View {
    private let updater: SPUUpdater
    
    @State private var automaticallyChecksForUpdates: Bool
    @State private var automaticallyDownloadsUpdates: Bool
    
    init(updater: SPUUpdater) {
        self.updater = updater
        self._automaticallyChecksForUpdates = State(initialValue: updater.automaticallyChecksForUpdates)
        self._automaticallyDownloadsUpdates = State(initialValue: updater.automaticallyDownloadsUpdates)
    }
    
    var body: some View {
        SToggle("Automatically check for updates", isOn: $automaticallyChecksForUpdates)
            .onChange(of: automaticallyChecksForUpdates) { newValue in
                if updater.automaticallyChecksForUpdates != newValue {
                    updater.automaticallyChecksForUpdates = newValue
                }
            }
            .onReceive(updater.publisher(for: \.automaticallyChecksForUpdates)) { value in
                if automaticallyChecksForUpdates != value {
                    automaticallyChecksForUpdates = value
                }
            }
        Divider().opacity(0.5)
        SToggle("Automatically download updates", isOn: $automaticallyDownloadsUpdates)
            .disabled(!automaticallyChecksForUpdates)
            .onChange(of: automaticallyDownloadsUpdates) { newValue in
                if updater.automaticallyDownloadsUpdates != newValue {
                    updater.automaticallyDownloadsUpdates = newValue
                }
            }
            .onReceive(updater.publisher(for: \.automaticallyDownloadsUpdates)) { value in
                if automaticallyDownloadsUpdates != value {
                    automaticallyDownloadsUpdates = value
                }
            }
    }
}
