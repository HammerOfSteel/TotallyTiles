// App/Views/TransitionsView.swift
import SwiftUI
import WallpaperEngineKit

struct TransitionsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Transitions").font(.title2).bold()

            Picker("Style", selection: Binding(
                get: { viewModel.settings.transitionStyle },
                set: { viewModel.setTransitionStyle($0) }
            )) {
                Text("Crossfade").tag(TransitionStyle.crossfade)
                Text("Shifting Tiles").tag(TransitionStyle.slide)
                Text("Zoom / Ken Burns").tag(TransitionStyle.kenBurns)
                Text("Blur Dissolve").tag(TransitionStyle.blurDissolve)
                Text("Vintage Prints").tag(TransitionStyle.vintagePrints)
            }
            .pickerStyle(.segmented)

            let timing = viewModel.settings.timing

            VStack(alignment: .leading) {
                Text("Swap Interval: \(Int(timing.swapIntervalMinSeconds))s – \(Int(timing.swapIntervalMaxSeconds))s")
                HStack {
                    Slider(value: Binding(
                        get: { timing.swapIntervalMinSeconds },
                        set: { var t = timing; t.swapIntervalMinSeconds = $0; viewModel.setTiming(t) }
                    ), in: 2...30)
                    Slider(value: Binding(
                        get: { timing.swapIntervalMaxSeconds },
                        set: { var t = timing; t.swapIntervalMaxSeconds = $0; viewModel.setTiming(t) }
                    ), in: 2...60)
                }
            }

            VStack(alignment: .leading) {
                Text("Fade Duration: \(String(format: "%.1f", timing.fadeDurationSeconds))s")
                Slider(value: Binding(
                    get: { timing.fadeDurationSeconds },
                    set: { var t = timing; t.fadeDurationSeconds = $0; viewModel.setTiming(t) }
                ), in: 0.2...4.0)
            }

            VStack(alignment: .leading) {
                Text("Initial Stagger: \(String(format: "%.1f", timing.initialStaggerSeconds))s")
                Slider(value: Binding(
                    get: { timing.initialStaggerSeconds },
                    set: { var t = timing; t.initialStaggerSeconds = $0; viewModel.setTiming(t) }
                ), in: 0...5.0)
            }

            VStack(alignment: .leading) {
                Text("Animation Speed: \(String(format: "%.1f", timing.animationSpeedMultiplier))x")
                Slider(value: Binding(
                    get: { timing.animationSpeedMultiplier },
                    set: { var t = timing; t.animationSpeedMultiplier = $0; viewModel.setTiming(t) }
                ), in: 0.25...4.0)
            }
        }
        .padding()
    }
}
