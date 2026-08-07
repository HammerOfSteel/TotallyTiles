// App/Views/CollectionsView.swift
import SwiftUI
import WallpaperEngineKit

struct CollectionsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Collections").font(.title2).bold()
            List {
                ForEach(viewModel.settings.collections) { collection in
                    HStack {
                        Image(systemName: collection.isValid ? "folder" : "exclamationmark.triangle")
                            .foregroundStyle(collection.isValid ? AnyShapeStyle(.primary) : AnyShapeStyle(Color.yellow))
                        Text(collection.name)
                        Spacer()
                        if viewModel.settings.activeCollectionID == collection.id {
                            Text("Active").foregroundStyle(.secondary)
                        } else {
                            Button("Set Active") { viewModel.setActiveCollection(id: collection.id) }
                        }
                        Button(role: .destructive) {
                            viewModel.removeCollection(id: collection.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
            Button("Add Folder…") { presentFolderPicker() }
        }
        .padding()
    }

    private func presentFolderPicker() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.addCollection(url: url)
        }
    }
}
