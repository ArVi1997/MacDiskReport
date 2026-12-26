import AppKit
import Foundation
import SwiftUI

enum MainTab: String, CaseIterable, Identifiable {
    case overview = "Vue Disque"
    case topFiles = "Top 50 Fichiers"
    case fileTypes = "Types de fichiers"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .overview: return "chart.pie.fill"
        case .topFiles: return "list.number"
        case .fileTypes: return "square.grid.2x2.fill"
        }
    }
}

enum ChartStyle: String, CaseIterable, Identifiable {
    case donut = "Anneau"
    case pie = "Camembert"

    var id: String { rawValue }
}

struct ScanProgress: Sendable {
    var scannedBytes: Int64 = 0
    var scannedFiles: Int = 0
    var scannedFolders: Int = 0
    var skippedItems: Int = 0
    var currentPath: String = ""
}

struct ScanResult {
    let rootNode: FileNode
    let skippedItems: Int
    let duration: TimeInterval
}

struct VolumeInfo: Identifiable, Hashable {
    let id: String
    let name: String
    let url: URL
    let totalCapacity: Int64
    let availableCapacity: Int64
    let isRemovable: Bool
    let isInternal: Bool

    var usedCapacity: Int64 {
        max(0, totalCapacity - availableCapacity)
    }

    var usedRatio: Double {
        guard totalCapacity > 0 else { return 0 }
        return min(1.0, Double(usedCapacity) / Double(totalCapacity))
    }
}

struct CategoryStat: Identifiable {
    let category: FileCategory
    let totalSize: Int64
    let fileCount: Int
    let topExtensions: [ExtensionStat]

    var id: FileCategory { category }
}

struct ExtensionStat: Identifiable {
    let ext: String
    let category: FileCategory
    let totalSize: Int64
    let fileCount: Int

    var id: String { ext }
    var displayName: String {
        ext.isEmpty ? "(sans extension)" : ".\(ext)"
    }
}

/// Tranche affichée dans le graphique circulaire.
struct ChartSlice: Identifiable {
    let id: String
    let title: String
    let size: Int64
    let fraction: Double
    let startAngle: Angle
    let endAngle: Angle
    let color: Color
    /// Nœud correspondant (nil pour la tranche agrégée "Autres éléments").
    let node: FileNode?
    /// Nombre d'éléments regroupés si `node == nil`.
    let groupedNodes: [FileNode]

    var isOtherGroup: Bool { node == nil }
}

/// Palette de couleurs harmonieuse, lisible en mode clair comme en mode sombre.
enum ChartPalette {
    static let colors: [Color] = [
        Color(red: 0.16, green: 0.50, blue: 0.96), // Bleu vif
        Color(red: 0.95, green: 0.36, blue: 0.30), // Corail / Rouge
        Color(red: 0.18, green: 0.76, blue: 0.49), // Vert émeraude
        Color(red: 0.98, green: 0.65, blue: 0.15), // Ambre
        Color(red: 0.62, green: 0.38, blue: 0.92), // Violet
        Color(red: 0.12, green: 0.73, blue: 0.80), // Cyan / Turquoise
        Color(red: 0.94, green: 0.34, blue: 0.63), // Rose framboise
        Color(red: 0.49, green: 0.75, blue: 0.22), // Vert pomme
        Color(red: 0.96, green: 0.49, blue: 0.20), // Orange
        Color(red: 0.34, green: 0.45, blue: 0.86), // Indigo
        Color(red: 0.85, green: 0.68, blue: 0.18), // Or
        Color(red: 0.30, green: 0.68, blue: 0.62)  // Sarcelle
    ]

    static let otherColor = Color(NSColor.systemGray).opacity(0.65)

    static func color(at index: Int) -> Color {
        colors[index % colors.count]
    }
}
