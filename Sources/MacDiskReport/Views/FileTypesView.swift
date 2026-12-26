import AppKit
import SwiftUI

/// Onglet "Types de fichiers" façon JDiskReport : répartition par catégorie + top extensions.
struct FileTypesView: View {
    @ObservedObject var viewModel: DiskReportViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredCategory: FileCategory?

    private var totalCategorizedSize: Int64 {
        viewModel.categoryStats.reduce(0) { $0 + $1.totalSize }
    }

    private var categorySlices: [(stat: CategoryStat, start: Angle, end: Angle, fraction: Double)] {
        let total = totalCategorizedSize
        guard total > 0 else { return [] }
        var angle = -90.0
        return viewModel.categoryStats.map { stat in
            let fraction = Double(stat.totalSize) / Double(total)
            let sweep = fraction * 360.0
            let result = (stat, Angle.degrees(angle), Angle.degrees(angle + sweep), fraction)
            angle += sweep
            return result
        }
    }

    var body: some View {
        if viewModel.categoryStats.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 36))
                    .foregroundStyle(.secondary)
                Text("Aucun fichier à catégoriser dans ce dossier.")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HSplitView {
                // Gauche : Graphique circulaire par catégorie + légende détaillée
                VStack(spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Répartition par catégorie")
                                .font(.title3.weight(.semibold))
                            if let current = viewModel.currentNode {
                                Text("Dans « \(current.name) » • \(SizeFormatter.string(from: totalCategorizedSize))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    // Anneau des catégories
                    GeometryReader { geo in
                        let dim = min(geo.size.width, geo.size.height)
                        let outerRadius = max(1, (dim / 2.0) - 16.0)
                        ZStack {
                            ForEach(categorySlices, id: \.stat.id) { item in
                                let isHovered = hoveredCategory == item.stat.category
                                let isDimmed = hoveredCategory != nil && !isHovered
                                let shape = PieSliceShape(
                                    startAngle: item.start,
                                    endAngle: item.end,
                                    innerRadiusRatio: 0.52,
                                    explodeOffset: isHovered ? 8 : 0
                                )
                                shape
                                    .fill(item.stat.category.color, style: FillStyle(eoFill: true))
                                    .overlay(
                                        shape.stroke(
                                            colorScheme == .dark ? Color.black.opacity(0.45) : Color.white.opacity(0.9),
                                            lineWidth: categorySlices.count > 1 ? 1.5 : 0
                                        )
                                    )
                                    .opacity(isDimmed ? 0.48 : 1.0)
                                    .contentShape(shape, eoFill: true)
                                    .onHover { hovering in
                                        withAnimation(.easeOut(duration: 0.14)) {
                                            hoveredCategory = hovering ? item.stat.category : (hoveredCategory == item.stat.category ? nil : hoveredCategory)
                                        }
                                    }
                            }

                            VStack(spacing: 3) {
                                if let hovered = hoveredCategory,
                                   let stat = viewModel.categoryStats.first(where: { $0.category == hovered }) {
                                    Image(systemName: hovered.symbolName)
                                        .font(.title3)
                                        .foregroundStyle(hovered.color)
                                    Text(hovered.rawValue)
                                        .font(.callout.weight(.semibold))
                                    Text(SizeFormatter.string(from: stat.totalSize))
                                        .font(.headline.bold())
                                    Text("\(stat.fileCount.formatted()) fichiers")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("Total")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(SizeFormatter.string(from: totalCategorizedSize))
                                        .font(.title3.bold())
                                    Text("\(viewModel.categoryStats.count) catégories")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(width: max(90, outerRadius * 0.9))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(minHeight: 220, maxHeight: 290)

                    // Liste des catégories
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(viewModel.categoryStats) { stat in
                                let ratio = totalCategorizedSize > 0
                                    ? Double(stat.totalSize) / Double(totalCategorizedSize)
                                    : 0
                                let isHovered = hoveredCategory == stat.category
                                HStack(spacing: 10) {
                                    Image(systemName: stat.category.symbolName)
                                        .frame(width: 24, height: 24)
                                        .background(RoundedRectangle(cornerRadius: 6).fill(stat.category.color.opacity(0.18)))
                                        .foregroundStyle(stat.category.color)

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(stat.category.rawValue)
                                            .font(.callout.weight(.medium))
                                        Text("\(stat.fileCount.formatted()) fichiers")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Text(SizeFormatter.percentString(ratio))
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)

                                    Text(SizeFormatter.string(from: stat.totalSize))
                                        .font(.callout.weight(.semibold).monospacedDigit())
                                        .frame(width: 82, alignment: .trailing)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(isHovered ? stat.category.color.opacity(0.15) : Color(NSColor.controlBackgroundColor).opacity(0.5))
                                )
                                .onHover { hoveredCategory = $0 ? stat.category : (hoveredCategory == stat.category ? nil : hoveredCategory) }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 14)
                    }
                }
                .frame(minWidth: 340)

                // Droite : Top Extensions détaillé
                VStack(spacing: 0) {
                    HStack {
                        Text("Détail par extension")
                            .font(.title3.weight(.semibold))
                        Spacer()
                        Text("\(viewModel.extensionStats.count) extensions")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    HStack {
                        Text("Extension").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Catégorie").frame(width: 120, alignment: .leading)
                        Text("Fichiers").frame(width: 72, alignment: .trailing)
                        Text("Taille").frame(width: 84, alignment: .trailing)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)

                    Divider()

                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(viewModel.extensionStats.prefix(100))) { extStat in
                                HStack {
                                    HStack(spacing: 8) {
                                        Circle()
                                            .fill(extStat.category.color)
                                            .frame(width: 8, height: 8)
                                        Text(extStat.displayName)
                                            .font(.callout.weight(.medium).monospaced())
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    Text(extStat.category.rawValue)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 120, alignment: .leading)

                                    Text(extStat.fileCount.formatted())
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .frame(width: 72, alignment: .trailing)

                                    Text(SizeFormatter.string(from: extStat.totalSize))
                                        .font(.callout.weight(.semibold).monospacedDigit())
                                        .frame(width: 84, alignment: .trailing)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(hoveredCategory == extStat.category ? extStat.category.color.opacity(0.12) : Color.clear)
                                )
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
                .frame(minWidth: 360)
            }
        }
    }
}
