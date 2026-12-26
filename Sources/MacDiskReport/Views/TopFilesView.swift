import AppKit
import SwiftUI

/// Onglet "Top 50 Fichiers" façon JDiskReport : liste des plus gros fichiers dans le dossier courant.
struct TopFilesView: View {
    @ObservedObject var viewModel: DiskReportViewModel
    @State private var filterText: String = ""

    private var filteredFiles: [FileNode] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return viewModel.topFiles }
        return viewModel.topFiles.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed)
                || $0.url.path.localizedCaseInsensitiveContains(trimmed)
                || $0.category.rawValue.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // En-tête
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Top 50 des plus gros fichiers")
                        .font(.title3.weight(.semibold))
                    if let current = viewModel.currentNode {
                        Text("Dans « \(current.name) » • \(viewModel.topFiles.count) fichiers listés")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                    TextField("Filtrer par nom, chemin ou type…", text: $filterText)
                        .textFieldStyle(.plain)
                        .frame(width: 220)
                    if !filterText.isEmpty {
                        Button {
                            filterText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(Color(NSColor.controlBackgroundColor))
                )
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()

            let files = filteredFiles
            let maxFileSize = files.first?.size ?? 1

            if files.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary)
                    Text("Aucun fichier trouvé dans ce périmètre.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(files.enumerated()), id: \.element.id) { index, file in
                            TopFileRow(
                                rank: index + 1,
                                file: file,
                                maxFileSize: maxFileSize,
                                onRevealInFinder: { viewModel.revealInFinder(file) },
                                onOpen: { viewModel.openItem(file) },
                                onGoToParentInChart: {
                                    if let parent = file.parent {
                                        viewModel.selectedTab = .overview
                                        viewModel.navigate(to: parent)
                                        viewModel.selectedNodeID = file.id
                                    }
                                },
                                onCopyPath: { viewModel.copyPath(file) },
                                onMoveToTrash: { viewModel.requestMoveToTrash(file) }
                            )
                        }
                    }
                    .padding(12)
                }
            }
        }
    }
}

private struct TopFileRow: View {
    let rank: Int
    let file: FileNode
    let maxFileSize: Int64
    let onRevealInFinder: () -> Void
    let onOpen: () -> Void
    let onGoToParentInChart: () -> Void
    let onCopyPath: () -> Void
    let onMoveToTrash: () -> Void

    @State private var isHovered = false

    private var relativeBar: CGFloat {
        guard maxFileSize > 0 else { return 0 }
        return CGFloat(Double(file.size) / Double(maxFileSize))
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("#\(rank)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(rank <= 3 ? file.category.color : .secondary)
                .frame(width: 30, alignment: .trailing)

            Image(nsImage: DiskActions.icon(for: file.url))
                .resizable()
                .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(file.name)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(file.category.rawValue)
                        .font(.system(size: 10, weight: .medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(file.category.color.opacity(0.16)))
                        .foregroundStyle(file.category.color)
                }
                Text(file.url.deletingLastPathComponent().path)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Barre relative au #1
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(file.category.color)
                        .frame(width: max(4, geo.size.width * relativeBar))
                }
            }
            .frame(width: 110, height: 6)

            Text(SizeFormatter.string(from: file.size))
                .font(.callout.weight(.semibold).monospacedDigit())
                .frame(width: 85, alignment: .trailing)

            Button {
                onRevealInFinder()
            } label: {
                Image(systemName: "magnifyingglass.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Afficher dans le Finder")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isHovered ? Color.primary.opacity(0.06) : Color(NSColor.controlBackgroundColor).opacity(0.5))
        )
        .onHover { isHovered = $0 }
        .contextMenu {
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
                onGoToParentInChart()
            } label: {
                Label("Voir le dossier dans le graphique", systemImage: "chart.pie")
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
}
