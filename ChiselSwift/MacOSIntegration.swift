import AppKit
import Foundation
import Observation

@Observable
@MainActor
final class IncomingFilesCoordinator {
    static let shared = IncomingFilesCoordinator()

    private(set) var revision: Int = 0
    private var pendingURLs: [URL] = []
    @ObservationIgnored
    var openMainWindow: (() -> Void)?

    func enqueue(_ urls: [URL]) {
        let fileURLs = urls.filter(\.isFileURL)
        guard !fileURLs.isEmpty else { return }
        pendingURLs.append(contentsOf: fileURLs)
        revision += 1
    }

    func takePendingURLs() -> [URL] {
        let urls = pendingURLs
        pendingURLs.removeAll()
        return urls
    }
}

@MainActor
final class ChiselAppDelegate: NSObject, NSApplicationDelegate {
    private var instancePort: CFMessagePort?
    private var duplicateTarget: NSRunningApplication?
    private var forwardedURLs: [URL] = []

    func applicationWillFinishLaunching(_ notification: Notification) {
        // a port name has a single owner, so of two copies starting together only one steps aside
        instancePort = claimInstancePort()
        if instancePort == nil {
            duplicateTarget = otherRunningInstance()
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let existing = duplicateTarget {
            forwardToExistingInstance(existing)
            return
        }
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            IncomingFilesCoordinator.shared.openMainWindow?()
        }
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        let fileURLs = urls.filter(\.isFileURL)
        guard !fileURLs.isEmpty else { return }
        if duplicateTarget != nil {
            forwardedURLs.append(contentsOf: fileURLs)
            return
        }
        deliver(fileURLs)
    }

    @objc func compressFiles(
        _ pasteboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        guard let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL],
              !urls.isEmpty else {
            return
        }
        if duplicateTarget != nil {
            forwardedURLs.append(contentsOf: urls)
            return
        }
        deliver(urls)
    }

    private func deliver(_ urls: [URL]) {
        IncomingFilesCoordinator.shared.enqueue(urls)
        if let openMainWindow = IncomingFilesCoordinator.shared.openMainWindow {
            openMainWindow()
        } else if let visibleMain = NSApp.windows.first(where: { $0.canBecomeMain && $0.isVisible }) {
            visibleMain.makeKeyAndOrderFront(nil)
        }
        NSApp.activate()
    }

    private func claimInstancePort() -> CFMessagePort? {
        guard let bundleID = Bundle.main.bundleIdentifier else { return nil }
        return CFMessagePortCreateLocal(nil, "\(bundleID).instance" as CFString, { _, _, _, _ in nil }, nil, nil)
    }

    private func otherRunningInstance() -> NSRunningApplication? {
        guard let bundleID = Bundle.main.bundleIdentifier else { return nil }
        let currentPID = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication
            .runningApplications(withBundleIdentifier: bundleID)
            .first { $0.processIdentifier != currentPID && !$0.isTerminated }
    }

    private func forwardToExistingInstance(_ existing: NSRunningApplication) {
        for window in NSApp.windows {
            window.orderOut(nil)
        }
        let urls = forwardedURLs
        forwardedURLs.removeAll()
        if !urls.isEmpty, let bundleURL = existing.bundleURL {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            Task {
                _ = try? await NSWorkspace.shared.open(urls, withApplicationAt: bundleURL, configuration: config)
                NSApp.terminate(nil)
            }
        } else {
            existing.activate()
            NSApp.terminate(nil)
        }
    }
}
