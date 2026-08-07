// App/Views/MainWindowView.swift
import SwiftUI
import WallpaperEngineKit

struct MainWindowView: View {
    @ObservedObject private var settingsViewModel: SettingsViewModel
    @State private var selectedSection: SidebarSection? = .collections

    init(settingsStore: SettingsStore) {
        self.settingsViewModel = SettingsViewModel(settingsStore: settingsStore)
    }

    var body: some View {
        NavigationSplitView {
            List(SidebarSection.allCases, selection: $selectedSection) { section in
                Label(section.rawValue, systemImage: section.systemImage).tag(section)
            }
            .navigationTitle("TotallyTiles")
        } detail: {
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
}
