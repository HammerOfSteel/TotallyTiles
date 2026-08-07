// App/Views/LayoutView.swift
import SwiftUI
import WallpaperEngineKit

struct LayoutView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Layout").font(.title2).bold()

            Picker("Wallpaper Mode", selection: Binding(
                get: { viewModel.settings.wallpaperMode },
                set: { viewModel.setWallpaperMode($0) }
            )) {
                Text("Masonry Grid").tag(WallpaperMode.masonryGrid)
                Text("Vintage Prints").tag(WallpaperMode.vintagePrints)
            }
            .pickerStyle(.segmented)

            switch viewModel.settings.wallpaperMode {
            case .masonryGrid:
                Toggle("Dynamic Auto-Masonry", isOn: Binding(
                    get: { viewModel.settings.autoMasonryEnabled },
                    set: { viewModel.setAutoMasonryEnabled($0) }
                ))

                if viewModel.settings.autoMasonryEnabled {
                    Stepper(
                        "Columns: \(viewModel.settings.autoMasonryColumnCount)",
                        value: Binding(
                            get: { viewModel.settings.autoMasonryColumnCount },
                            set: { viewModel.setAutoMasonryColumnCount($0) }
                        ),
                        in: 2...8
                    )
                } else {
                    Picker("Preset", selection: Binding(
                        get: { viewModel.settings.activeLayoutPresetID },
                        set: { viewModel.setActiveLayoutPreset(id: $0) }
                    )) {
                        ForEach(LayoutPresets.all) { preset in
                            Text(preset.name).tag(preset.id)
                        }
                    }
                    .pickerStyle(.inline)
                }

            case .vintagePrints:
                let vintagePrints = viewModel.settings.vintagePrints
                VStack(alignment: .leading) {
                    Text("Scene Duration: \(Int(vintagePrints.sceneDurationSeconds))s")
                    Slider(value: Binding(
                        get: { vintagePrints.sceneDurationSeconds },
                        set: { var s = vintagePrints; s.sceneDurationSeconds = $0; viewModel.setVintagePrintsSettings(s) }
                    ), in: 5...60)
                }
            }
        }
        .padding()
    }
}
