// App/Views/AboutView.swift
import SwiftUI

struct AboutView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "square.grid.2x2.fill")
                .font(.system(size: 48))
            Text("TotallyTiles").font(.title).bold()
            Text("A living masonry wallpaper gallery for your desktop.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}
