// App/Views/MainWindowView.swift
import SwiftUI
import WallpaperEngineKit

struct MainWindowView: View {
    @ObservedObject private var settingsViewModel: SettingsViewModel
    @State private var selectedSection: SidebarSection? = .collections
    private let desktopWindowController: DesktopWindowController?

    init(settingsStore: SettingsStore) {
        self.settingsViewModel = SettingsViewModel(settingsStore: settingsStore)
        self.desktopWindowController = AppDelegate.shared?.desktopWindowController
    }

    var body: some View {
        NavigationSplitView {
            List(SidebarSection.allCases, selection: $selectedSection) { section in
                Label(section.rawValue, systemImage: section.systemImage).tag(section)
            }
            .navigationTitle("TotallyTiles")
        } detail: {
            VStack(spacing: 0) {
                if let desktopWindowController {
                    LivePreviewView(desktopWindowController: desktopWindowController)
                        .frame(height: 220)
                        .background(Color.black)
                }
                Divider()
                switch selectedSection {
                case .collections:
                    CollectionsView(viewModel: settingsViewModel)
                case .layout:
                    LayoutView(viewModel: settingsViewModel)
                case .transitions:
                    TransitionsView(viewModel: settingsViewModel)
                case .general:
                    GeneralView(viewModel: settingsViewModel)
                case .about, .none:
                    AboutView()
                }
            }
        }
        .onChange(of: settingsViewModel.settings) { _ in
            desktopWindowController?.settingsDidChange()
        }
    }
}
