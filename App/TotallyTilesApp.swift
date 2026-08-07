// App/TotallyTilesApp.swift
import SwiftUI

@main
struct TotallyTilesApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            MainWindowView(settingsStore: appDelegate.settingsStore)
        }
    }
}
