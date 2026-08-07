// App/AppDelegate.swift
import AppKit
import WallpaperEngineKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    static private(set) var shared: AppDelegate!

    let settingsStore: SettingsStore
    var desktopWindowController: DesktopWindowController?
    var statusItemController: StatusItemController?

    override init() {
        let supportDir = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TotallyTiles", isDirectory: true)
        let settingsURL = supportDir.appendingPathComponent("settings.json")
        self.settingsStore = SettingsStore(fileURL: settingsURL)
        super.init()
        AppDelegate.shared = self
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        let desktopWindowController = DesktopWindowController(settingsStore: settingsStore)
        desktopWindowController.start()
        self.desktopWindowController = desktopWindowController

        let statusItemController = StatusItemController(desktopWindowController: desktopWindowController)
        statusItemController.install()
        self.statusItemController = statusItemController
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
