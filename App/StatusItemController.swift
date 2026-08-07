// App/StatusItemController.swift
import AppKit

final class StatusItemController: NSObject {
    private let desktopWindowController: DesktopWindowController
    private var statusItem: NSStatusItem?
    private var isPaused = false
    private var pauseResumeItem: NSMenuItem?

    init(desktopWindowController: DesktopWindowController) {
        self.desktopWindowController = desktopWindowController
    }

    func install() {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: "TotallyTiles")

        let menu = NSMenu()

        let pauseResumeItem = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "")
        pauseResumeItem.target = self
        menu.addItem(pauseResumeItem)
        self.pauseResumeItem = pauseResumeItem

        let nextCollectionItem = NSMenuItem(title: "Next Collection", action: #selector(nextCollection), keyEquivalent: "")
        nextCollectionItem.target = self
        menu.addItem(nextCollectionItem)

        menu.addItem(.separator())

        let openSettingsItem = NSMenuItem(title: "Open Settings…", action: #selector(openSettings), keyEquivalent: ",")
        openSettingsItem.target = self
        menu.addItem(openSettingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit TotallyTiles", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)

        statusItem.menu = menu
        self.statusItem = statusItem
    }

    @objc private func togglePause() {
        isPaused.toggle()
        desktopWindowController.setPaused(isPaused)
        pauseResumeItem?.title = isPaused ? "Resume" : "Pause"
    }

    @objc private func nextCollection() {
        // Cycling to the next collection re-scans and rebuilds using the
        // already-persisted collections list; the SwiftUI Collections view
        // (Task 18) owns the actual "set active collection" mutation, so
        // this simply requests a window rebuild after that mutation.
        desktopWindowController.rebuildWindows()
    }

    @objc private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        for window in NSApp.windows where window.contentViewController != nil || window.title == "TotallyTiles" {
            window.makeKeyAndOrderFront(nil)
        }
    }
}
