// App/Views/SidebarSection.swift
import SwiftUI

enum SidebarSection: String, CaseIterable, Identifiable {
    case collections = "Collections"
    case layout = "Layout"
    case transitions = "Transitions"
    case general = "General"
    case about = "About"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .collections: return "folder"
        case .layout: return "square.grid.3x2"
        case .transitions: return "wand.and.stars"
        case .general: return "gearshape"
        case .about: return "info.circle"
        }
    }
}
