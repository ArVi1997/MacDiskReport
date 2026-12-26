import AppKit
import SwiftUI

/// Forme géométrique exacte d'une tranche de camembert ou d'anneau (Donut).
/// Utilisée à la fois pour le dessin ET pour `.contentShape(...)`, garantissant
/// un survol, un clic et un clic droit précis au pixel près sur chaque section.
struct PieSliceShape: Shape {
    var startAngle: Angle
    var endAngle: Angle
    var innerRadiusRatio: CGFloat
    var explodeOffset: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(innerRadiusRatio, explodeOffset) }
        set {
            innerRadiusRatio = newValue.first
            explodeOffset = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let minDim = min(rect.width, rect.height)
        let outerRadius = max(1, (minDim / 2.0) - 16.0)
        let innerRadius = outerRadius * max(0, min(0.85, innerRadiusRatio))

        let midRadians = (startAngle.radians + endAngle.radians) / 2.0
        let center = CGPoint(
            x: rect.midX + cos(midRadians) * explodeOffset,
            y: rect.midY + sin(midRadians) * explodeOffset
        )

        var path = Path()
        let spanDegrees = abs(endAngle.degrees - startAngle.degrees)

        if spanDegrees >= 359.9 {
            // Cas particulier : un seul élément représente 100 % du dossier.
            path.addEllipse(in: CGRect(
                x: center.x - outerRadius,
                y: center.y - outerRadius,
                width: outerRadius * 2,
                height: outerRadius * 2
            ))
            if innerRadius > 1 {
                path.addEllipse(in: CGRect(
                    x: center.x - innerRadius,
                    y: center.y - innerRadius,
                    width: innerRadius * 2,
                    height: innerRadius * 2
                ))
            }
            return path
        }

        let startOuter = CGPoint(
            x: center.x + cos(startAngle.radians) * outerRadius,
            y: center.y + sin(startAngle.radians) * outerRadius
        )

        if innerRadius > 1 {
            let endInner = CGPoint(
                x: center.x + cos(endAngle.radians) * innerRadius,
                y: center.y + sin(endAngle.radians) * innerRadius
            )
            path.move(to: startOuter)
            path.addArc(
                center: center,
                radius: outerRadius,
                startAngle: startAngle,
                endAngle: endAngle,
                clockwise: false
            )
            path.addLine(to: endInner)
            path.addArc(
                center: center,
                radius: innerRadius,
                startAngle: endAngle,
                endAngle: startAngle,
                clockwise: true
            )
            path.closeSubpath()
        } else {
            path.move(to: center)
            path.addLine(to: startOuter)
            path.addArc(
                center: center,
                radius: outerRadius,
                startAngle: startAngle,
                endAngle: endAngle,
                clockwise: false
            )
            path.closeSubpath()
        }

        return path
    }
}

/// Graphique circulaire interactif façon JDiskReport.
struct PieChartView: View {
    @ObservedObject var viewModel: DiskReportViewModel
    @Environment(\.colorScheme) private var colorScheme

    private var innerRatio: CGFloat {
        viewModel.chartStyle == .donut ? 0.50 : 0.0
    }

    var body: some View {
        VStack(spacing: 12) {
            // Barre d'en-tête du graphique
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.currentNode?.name ?? "")
                        .font(.title3.weight(.semibold))
                        .lineLimit(1)
                    if let current = viewModel.currentNode {
                        Text("\(SizeFormatter.string(from: current.size)) • \(current.children.count) éléments directs • \(current.fileCount.formatted()) fichiers")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Picker("Style", selection: $viewModel.chartStyle) {
                    ForEach(ChartStyle.allCases) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 170)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            if viewModel.currentSlices.isEmpty {
                emptyChartPlaceholder
            } else {
                // Zone du graphique circulaire
                GeometryReader { geo in
                    let size = min(geo.size.width, geo.size.height)
                    let outerRadius = max(1, (size / 2.0) - 16.0)

                    ZStack {
                        // Tranches interactives
                        ForEach(viewModel.currentSlices) { slice in
                            let isHovered = isSliceHovered(slice)
                            let isDimmed = (viewModel.hoveredNodeID != nil || viewModel.hoveredOtherGroup) && !isHovered
                            let sliceShape = PieSliceShape(
                                startAngle: slice.startAngle,
                                endAngle: slice.endAngle,
                                innerRadiusRatio: innerRatio,
                                explodeOffset: isHovered ? 9 : 0
                            )

                            sliceShape
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            slice.color.opacity(isHovered ? 1.0 : 0.92),
                                            slice.color.opacity(isHovered ? 0.85 : 0.72)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    style: FillStyle(eoFill: true)
                                )
                                .overlay(
                                    sliceShape
                                        .stroke(
                                            colorScheme == .dark ? Color.black.opacity(0.45) : Color.white.opacity(0.9),
                                            lineWidth: viewModel.currentSlices.count > 1 ? 1.8 : 0
                                        )
                                )
                                .shadow(color: isHovered ? slice.color.opacity(0.35) : .clear, radius: 10, x: 0, y: 4)
                                .opacity(isDimmed ? 0.52 : 1.0)
                                .contentShape(sliceShape, eoFill: true)
                                .onHover { hovering in
                                    withAnimation(.easeOut(duration: 0.14)) {
                                        if hovering {
                                            if let node = slice.node {
                                                viewModel.hoveredNodeID = node.id
                                                viewModel.hoveredOtherGroup = false
                                            } else {
                                                viewModel.hoveredNodeID = nil
                                                viewModel.hoveredOtherGroup = true
                                            }
                                        } else {
                                            if let node = slice.node, viewModel.hoveredNodeID == node.id {
                                                viewModel.hoveredNodeID = nil
                                            } else if slice.isOtherGroup && viewModel.hoveredOtherGroup {
                                                viewModel.hoveredOtherGroup = false
                                            }
                                        }
                                    }
                                }
                                .onTapGesture {
                                    handleSliceTap(slice)
                                }
                                .contextMenu {
                                    sliceContextMenu(for: slice)
                                }
                        }

                        // Étiquettes de pourcentage sur les grandes tranches (>= 6 %)
                        ForEach(viewModel.currentSlices) { slice in
                            if slice.fraction >= 0.065 {
                                let midRad = (slice.startAngle.radians + slice.endAngle.radians) / 2.0
                                let labelRadius = viewModel.chartStyle == .donut
                                    ? outerRadius * 0.75
                                    : outerRadius * 0.62
                                let isHovered = isSliceHovered(slice)
                                let offset = isHovered ? 9.0 : 0.0

                                Text(SizeFormatter.percentString(slice.fraction))
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .shadow(color: .black.opacity(0.45), radius: 2, x: 0, y: 1)
                                    .position(
                                        x: geo.size.width / 2.0 + cos(midRad) * (labelRadius + offset),
                                        y: geo.size.height / 2.0 + sin(midRad) * (labelRadius + offset)
                                    )
                                    .allowsHitTesting(false)
                            }
                        }

                        // Centre interactif en mode Anneau (Donut)
                        if viewModel.chartStyle == .donut {
                            centerDonutInfo(diameter: outerRadius * 0.94)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(minHeight: 280)

                // Barre d'info contextuelle en bas du graphique
                hoverInfoBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }
        }
    }

    // MARK: - Subviews

    private var emptyChartPlaceholder: some View {
        VStack(spacing: 10) {
            Image(systemName: "folder")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Ce dossier est vide ou ne contient aucun fichier mesurable.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if viewModel.canGoUp {
                Button("Remonter au dossier parent") {
                    viewModel.goUp()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func centerDonutInfo(diameter: CGFloat) -> some View {
        let hovered = viewModel.hoveredSlice

        VStack(spacing: 4) {
            if let slice = hovered {
                Circle()
                    .fill(slice.color)
                    .frame(width: 10, height: 10)
                Text(slice.title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(SizeFormatter.string(from: slice.size))
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                Text(SizeFormatter.percentString(slice.fraction))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                if let node = slice.node {
                    Text(node.isDirectory ? "Cliquer pour explorer" : "Fichier • Clic droit : Finder")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                } else {
                    Text("Cliquer pour filtrer la liste")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            } else if let current = viewModel.currentNode {
                Text(current.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(SizeFormatter.string(from: current.size))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                if viewModel.canGoUp {
                    Button {
                        viewModel.goUp()
                    } label: {
                        Label("Remonter", systemImage: "arrow.turn.left.up")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .padding(.top, 2)
                }
            }
        }
        .padding(14)
        .frame(width: max(100, diameter), height: max(100, diameter))
    }

    private var hoverInfoBar: some View {
        HStack(spacing: 10) {
            if let slice = viewModel.hoveredSlice {
                Circle()
                    .fill(slice.color)
                    .frame(width: 10, height: 10)
                Text(slice.title)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Spacer()
                Text(SizeFormatter.string(from: slice.size))
                    .font(.callout.weight(.semibold).monospacedDigit())
                Text("(\(SizeFormatter.percentString(slice.fraction)))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            } else {
                Image(systemName: "cursorarrow.click.2")
                    .foregroundStyle(.secondary)
                Text("Clic gauche sur un dossier pour l'explorer • Clic droit sur une section pour l'ouvrir dans le Finder")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(NSColor.controlBackgroundColor))
        )
    }

    // MARK: - Interaction Helpers

    private func isSliceHovered(_ slice: ChartSlice) -> Bool {
        if slice.isOtherGroup {
            return viewModel.hoveredOtherGroup
        }
        return slice.node?.id == viewModel.hoveredNodeID
    }

    private func handleSliceTap(_ slice: ChartSlice) {
        if let node = slice.node {
            if node.isDirectory {
                withAnimation(.easeInOut(duration: 0.2)) {
                    viewModel.navigate(to: node)
                }
            } else {
                viewModel.selectedNodeID = node.id
            }
        } else {
            // Clic sur "Autres" : filtre la liste de droite sur ces éléments
            withAnimation(.easeInOut(duration: 0.15)) {
                viewModel.showOnlyOtherGroupInList.toggle()
            }
        }
    }

    @ViewBuilder
    private func sliceContextMenu(for slice: ChartSlice) -> some View {
        if let node = slice.node {
            if node.isDirectory {
                Button {
                    viewModel.navigate(to: node)
                } label: {
                    Label("Explorer ce dossier dans le graphique", systemImage: "chart.pie")
                }
                Divider()
            }

            Button {
                viewModel.revealInFinder(node)
            } label: {
                Label("Afficher dans le Finder", systemImage: "folder")
            }

            Button {
                viewModel.openItem(node)
            } label: {
                Label("Ouvrir", systemImage: "arrow.up.forward.square")
            }

            Button {
                viewModel.copyPath(node)
            } label: {
                Label("Copier le chemin", systemImage: "doc.on.doc")
            }

            Divider()

            Button(role: .destructive) {
                viewModel.requestMoveToTrash(node)
            } label: {
                Label("Mettre à la corbeille…", systemImage: "trash")
            }
        } else {
            Button {
                viewModel.showOnlyOtherGroupInList.toggle()
            } label: {
                Label(
                    viewModel.showOnlyOtherGroupInList
                        ? "Afficher tous les éléments dans la liste"
                        : "Filtrer ces \(slice.groupedNodes.count) éléments dans la liste",
                    systemImage: "line.3.horizontal.decrease.circle"
                )
            }
            if let current = viewModel.currentNode {
                Button {
                    viewModel.revealInFinder(current)
                } label: {
                    Label("Afficher le dossier parent dans le Finder", systemImage: "folder")
                }
            }
        }
    }
}
