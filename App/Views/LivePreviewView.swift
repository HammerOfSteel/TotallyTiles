// App/Views/LivePreviewView.swift
import SwiftUI
import AppKit

struct LivePreviewView: NSViewRepresentable {
    let desktopWindowController: DesktopWindowController

    func makeNSView(context: Context) -> NSImageView {
        let imageView = NSImageView()
        imageView.imageScaling = .scaleProportionallyUpOrDown
        context.coordinator.startRefreshing(imageView: imageView, desktopWindowController: desktopWindowController)
        return imageView
    }

    func updateNSView(_ nsView: NSImageView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        private var timer: Timer?

        func startRefreshing(imageView: NSImageView, desktopWindowController: DesktopWindowController) {
            timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak imageView] _ in
                imageView?.image = desktopWindowController.snapshotImage()
            }
        }

        deinit {
            timer?.invalidate()
        }
    }
}
