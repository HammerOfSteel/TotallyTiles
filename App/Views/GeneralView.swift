// App/Views/GeneralView.swift
import SwiftUI

struct GeneralView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("General").font(.title2).bold()

            Toggle("Launch at Login", isOn: Binding(
                get: { viewModel.settings.launchAtLogin },
                set: { viewModel.setLaunchAtLogin($0) }
            ))

            Toggle("Pause animations on battery power", isOn: Binding(
                get: { viewModel.settings.pauseOnBattery },
                set: { viewModel.setPauseOnBattery($0) }
            ))

            Toggle("Pause when desktop is not visible", isOn: Binding(
                get: { viewModel.settings.pauseWhenNotVisible },
                set: { viewModel.setPauseWhenNotVisible($0) }
            ))

            Text("Multi-monitor: all displays currently mirror the same collection and layout.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}
