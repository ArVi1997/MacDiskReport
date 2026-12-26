import AppKit
import SwiftUI

/// Liste triée des dossiers et fichiers du répertoire courant, synchronisée avec le graphique circulaire.
struct ItemListView: View {
    @ObservedObject var viewModel: DiskReportViewModel

    var body: some View {
        VStack(spacing: 0) {
            // Barre d'en-tête / recherche / filtre
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                    TextField("Filtrer dans ce dossier…", text: $viewModel.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.callout)
                    if !viewModel.searchQuery.isEmpty {
                        Button {
                            viewModel.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(Color(NSColor.controlBackgroundColor))
                )

                if viewModel.showOnlyOtherGroupInList {
                    Button {
                        viewModel.showOnlyOtherGroupInList = false
                    } label: {
                        Label("Autres", systemImage: "xmark.circle.fill")
                            .font(.caption)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            // En-tête de colonnes
            HStack(spacing: 8) {
                Text("Nom")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Part")
                    .frame(width: 96, alignment: .trailing)
                Text("Taille")
                    .frame(width: 80, alignment: .trailing)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.bottom, 6)

            Divider()

            // Liste des éléments
            let items = viewModel.filteredChildren
            let parentSize = viewModel.currentNode?.size ?? 0

            if items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text(viewModel.searchQuery.isEmpty ? "Aucun élément" : "Aucun résultat pour « \(viewModel.searchQuery) »")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(items) { node in
                            ItemRowView(
                                node: node,
                                parentSize: parentSize,
                                sliceColor: viewModel.sliceColorMap[node.id] ?? ChartPalette.otherColor,
                                isHovered: viewModel.hoveredNodeID == node.id,
                                isSelected: viewModel.selectedNodeID == node.id,
                                onHoverChange: { hovering in
                                    withAnimation(.easeOut(duration: 0.12)) {
                                        if hovering {
                                            viewModel.hoveredNodeID = node.id
                                            viewModel.hoveredOtherGroup = false
                                        } else if viewModel.hoveredNodeID == node.id {
                                            viewModel.hoveredNodeID = nil
                                        }
                                    }
                                },
                                onTap: {
                                    if node.isDirectory {
                                        viewModel.navigate(to: node)
                                    } else {
                                        viewModel.selectedNodeID = node.id
                                    }
                                },
                                onRevealInFinder: { viewModel.revealInFinder(node) },
                                onOpen: { viewModel.openItem(node) },
                                onCopyPath: { viewModel.copyPath(node) },
                                onMoveToTrash: { viewModel.requestMoveToTrash(node) }
                            )
                        }
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 6)
                }
            }
        }
    }
}

private struct ItemRowView: View {
    let node: FileNode
    let parentSize: Int64
    let sliceColor: Color
    let isHovered: Bool
    let isSelected: Bool
    let onHoverChange: (Bool) -> Void
    let onTap: () -> Void
    let onRevealInFinder: () -> Void
    let onOpen: () -> Void
    let onCopyPath: () -> Void
    let onMoveToTrash: () -> Void

    private var ratio: Double {
        node.percentage(of: parentSize)
    }

    var body: some View {
        HStack(spacing: 8) {
            // Pastille de couleur liée à la tranche du graphique
            RoundedRectangle(cornerRadius: 2.5)
                .fill(sliceColor)
                .frame(width: 6, height: 22)

            // Icône système macOS
            Image(nsImage: DiskActions.icon(for: node.url))
                .resizable()
                .frame(width: 18, height: 18)

            // Nom et sous-infos
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(node.name)
                        .font(.callout.weight(node.isDirectory ? .medium : .regular))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if node.isDirectory {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                if node.isDirectory {
                    Text("\(node.fileCount.formatted()) fichiers")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                } else {
                    Text(node.category.rawValue)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Barre proportionnelle + pourcentage
            VStack(alignment: .trailing, spacing: 3) {
                Text(SizeFormatter.percentString(ratio))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                GeometryReader { barGeo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(sliceColor)
                            .frame(width: max(2, barGeo.size.width * CGFloat(min(1, ratio))))
                    }
                }
                .frame(width: 72, height: 5)
            }
            .frame(width: 84, alignment: .trailing)

            // Taille formatée
            Text(SizeFormatter.string(from: node.size))
                .font(.callout.weight(.semibold).monospacedDigit())
                .frame(width: 78, alignment: .trailing)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(backgroundColor)
        )
        .contentShape(Rectangle())
        .onHover(perform: onHoverChange)
        .onTapGesture(perform: onTap)
        .contextMenu {
            if node.isDirectory {
                Button {
                    onTap()
                } label: {
                    Label("Explorer ce dossier", systemImage: "chart.pie")
                }
                Divider()
            }

            Button {
                onRevealInFinder()
            } label: {
                Label("Afficher dans le Finder", systemImage: "folder")
            }

            Button {
                onOpen()
            } label: {
                Label("Ouvrir", systemImage: "arrow.up.forward.square")
            }

            Button {
                onCopyPath()
            } label: {
                Label("Copier le chemin", systemImage: "doc.on.doc")
            }

            Divider()

            Button(role: .destructive) {
                onMoveToTrash()
            } label: {
                Label("Mettre à la corbeille…", systemImage: "trash")
            }
        }
    }

    private var backgroundColor: Color {
        if isHovered {
            return sliceColor.opacity(0.16)
        }
        if isSelected {
            return Color.accentColor.opacity(0.14)
        }
        return Color.clear
    }
}
