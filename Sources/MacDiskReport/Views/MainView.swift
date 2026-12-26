import AppKit
import SwiftUI

/// Vue principale de l'application MacDiskReport.
struct MainView: View {
    @ObservedObject var viewModel: DiskReportViewModel

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 210, ideal: 250, max: 340)
        } detail: {
            ZStack(alignment: .bottom) {
                detailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let toast = viewModel.toastMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(toast)
                            .font(.callout.weight(.medium))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(.ultraThickMaterial, in: Capsule())
                    .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)
                    .padding(.bottom, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: viewModel.toastMessage)
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                if viewModel.rootNode != nil {
                    Button {
                        viewModel.returnHome()
                    } label: {
                        Label("Accueil", systemImage: "house")
                    }
                    .help("Revenir au choix des disques et dossiers")
                }

                Button {
                    viewModel.pickFolderAndScan()
                } label: {
                    Label("Scanner un dossier…", systemImage: "folder.badge.plus")
                }
                .help("Choisir un dossier à scanner (⌘O)")
            }

            ToolbarItem(placement: .principal) {
                if viewModel.rootNode != nil && !viewModel.isScanning {
                    Picker("Vue", selection: $viewModel.selectedTab) {
                        ForEach(MainTab.allCases) { tab in
                            Label(tab.rawValue, systemImage: tab.symbolName)
                                .tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(minWidth: 360)
                }
            }
        }
        .alert(
            "Mettre à la corbeille ?",
            isPresented: Binding(
                get: { viewModel.pendingTrashNode != nil },
                set: { if !$0 { viewModel.pendingTrashNode = nil } }
            ),
            presenting: viewModel.pendingTrashNode
        ) { node in
            Button("Annuler", role: .cancel) {
                viewModel.pendingTrashNode = nil
            }
            Button("Mettre à la corbeille", role: .destructive) {
                viewModel.confirmMoveToTrash()
            }
        } message: { node in
            Text("Voulez-vous déplacer « \(node.name) » (\(SizeFormatter.string(from: node.size))) vers la corbeille ? Vous pourrez toujours le restaurer depuis la Corbeille du Finder.")
        }
        .alert(
            "Erreur",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                viewModel.errorMessage = nil
            }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    // MARK: - Sidebar (Arborescence + Volumes)

    private var sidebar: some View {
        List {
            if let root = viewModel.rootNode {
                Section("Arborescence scannée") {
                    SidebarTreeNodeView(
                        node: root,
                        rootSize: root.size,
                        currentNodeID: viewModel.currentNode?.id,
                        onSelect: { viewModel.navigate(to: $0) },
                        onReveal: { viewModel.revealInFinder($0) },
                        onTrash: { viewModel.requestMoveToTrash($0) }
                    )
                    .id(viewModel.treeRevision)
                }
            }

            Section("Disques & Volumes") {
                ForEach(viewModel.volumes) { vol in
                    Button {
                        viewModel.startScan(at: vol.url)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: vol.isRemovable ? "externaldrive.fill" : "internaldrive.fill")
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(vol.name)
                                    .lineLimit(1)
                                Text("\(SizeFormatter.string(from: vol.availableCapacity)) libres")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            Section("Dossiers rapides") {
                let home = FileManager.default.homeDirectoryForCurrentUser
                sidebarQuickButton("Dossier personnel", icon: "house.fill", url: home)
                sidebarQuickButton("Téléchargements", icon: "arrow.down.circle.fill", url: home.appendingPathComponent("Downloads"))
                sidebarQuickButton("Documents", icon: "folder.fill", url: home.appendingPathComponent("Documents"))
                sidebarQuickButton("Applications", icon: "square.grid.2x2.fill", url: URL(fileURLWithPath: "/Applications"))
            }
        }
        .listStyle(.sidebar)
    }

    private func sidebarQuickButton(_ title: String, icon: String, url: URL) -> some View {
        Button {
            viewModel.startScan(at: url)
        } label: {
            Label(title, systemImage: icon)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Detail Content

    @ViewBuilder
    private var detailContent: some View {
        if viewModel.isScanning {
            ScanningOverlayView(viewModel: viewModel)
        } else if viewModel.currentNode != nil {
            VStack(spacing: 0) {
                BreadcrumbBarView(viewModel: viewModel)
                Divider()

                if viewModel.showFullDiskAccessBanner {
                    fullDiskAccessBanner
                    Divider()
                }

                switch viewModel.selectedTab {
                case .overview:
                    HSplitView {
                        PieChartView(viewModel: viewModel)
                            .frame(minWidth: 380, idealWidth: 480)
                        ItemListView(viewModel: viewModel)
                            .frame(minWidth: 340, idealWidth: 420)
                    }
                case .topFiles:
                    TopFilesView(viewModel: viewModel)
                case .fileTypes:
                    FileTypesView(viewModel: viewModel)
                }

                // Barre d'état discrète en bas
                statusBar
            }
        } else {
            EmptyStateView(viewModel: viewModel)
        }
    }

    private var fullDiskAccessBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text("\(viewModel.skippedItems) dossier(s) protégé(s) par macOS n'ont pas pu être lus.")
                .font(.caption)
            Spacer()
            Button("Accès complet au disque…") {
                DiskActions.openFullDiskAccessSettings()
            }
            .controlSize(.small)
            Button {
                viewModel.showFullDiskAccessBanner = false
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Color.orange.opacity(0.10))
    }

    private var statusBar: some View {
        HStack(spacing: 12) {
            if let root = viewModel.rootNode {
                Text("Racine : \(root.url.path)")
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Text("Scanné en \(String(format: "%.1f", viewModel.scanDuration)) s • \(root.fileCount.formatted()) fichiers • \(root.folderCount.formatted()) dossiers")
                    .monospacedDigit()
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 5)
        .background(Color(NSColor.windowBackgroundColor))
    }
}

/// Nœud récursif de l'arborescence dans la barre latérale (affiche les sous-dossiers par taille décroissante).
private struct SidebarTreeNodeView: View {
    let node: FileNode
    let rootSize: Int64
    let currentNodeID: UUID?
    let onSelect: (FileNode) -> Void
    let onReveal: (FileNode) -> Void
    let onTrash: (FileNode) -> Void

    @State private var isExpanded: Bool = false

    private var subFolders: [FileNode] {
        node.children.filter { $0.isDirectory && $0.size > 0 }
    }

    var body: some View {
        if subFolders.isEmpty {
            rowLabel
        } else {
            DisclosureGroup(isExpanded: $isExpanded) {
                ForEach(subFolders.prefix(40)) { child in
                    SidebarTreeNodeView(
                        node: child,
                        rootSize: rootSize,
                        currentNodeID: currentNodeID,
                        onSelect: onSelect,
                        onReveal: onReveal,
                        onTrash: onTrash
                    )
                }
            } label: {
                rowLabel
            }
            .onAppear {
                if node.parent == nil {
                    isExpanded = true
                }
            }
        }
    }

    private var rowLabel: some View {
        let isCurrent = node.id == currentNodeID
        return Button {
            onSelect(node)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: node.parent == nil ? "internaldrive.fill" : "folder.fill")
                    .font(.caption)
                    .foregroundStyle(isCurrent ? Color.accentColor : .secondary)
                Text(node.name)
                    .font(.callout.weight(isCurrent ? .semibold : .regular))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                Text(SizeFormatter.string(from: node.size))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(isCurrent ? Color.accentColor.opacity(0.16) : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                onReveal(node)
            } label: {
                Label("Afficher dans le Finder", systemImage: "folder")
            }
            if node.parent != nil {
                Divider()
                Button(role: .destructive) {
                    onTrash(node)
                } label: {
                    Label("Mettre à la corbeille…", systemImage: "trash")
                }
            }
        }
    }
}
