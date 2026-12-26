import AppKit
import Foundation
import SwiftUI

@MainActor
final class DiskReportViewModel: ObservableObject {
    // MARK: - Volumes & Scan State
    @Published var volumes: [VolumeInfo] = []
    @Published var isScanning: Bool = false
    @Published var scanProgress: ScanProgress = ScanProgress()
    @Published var scanDuration: TimeInterval = 0
    @Published var skippedItems: Int = 0
    @Published var showFullDiskAccessBanner: Bool = false
    @Published var errorMessage: String?

    // MARK: - Tree & Navigation
    @Published var rootNode: FileNode?
    @Published var currentNode: FileNode?
    @Published var treeRevision: Int = 0
    @Published var backStack: [FileNode] = []
    @Published var forwardStack: [FileNode] = []

    // MARK: - UI Selection & Presentation
    @Published var selectedTab: MainTab = .overview
    @Published var chartStyle: ChartStyle = .donut
    @Published var hoveredNodeID: UUID?
    @Published var hoveredOtherGroup: Bool = false
    @Published var selectedNodeID: UUID?
    @Published var searchQuery: String = ""
    @Published var showOnlyOtherGroupInList: Bool = false

    // MARK: - Analytics (scoped to currentNode)
    @Published var currentSlices: [ChartSlice] = []
    @Published var sliceColorMap: [UUID: Color] = [:]
    @Published var topFiles: [FileNode] = []
    @Published var categoryStats: [CategoryStat] = []
    @Published var extensionStats: [ExtensionStat] = []

    // MARK: - Trash Confirmation
    @Published var pendingTrashNode: FileNode?
    @Published var toastMessage: String?

    private let scanner = DiskScanner()
    private var scanTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    init() {
        refreshVolumes()
    }

    func refreshVolumes() {
        volumes = DiskActions.mountedVolumes()
    }

    // MARK: - Scanning

    func pickFolderAndScan() {
        let panel = NSOpenPanel()
        panel.title = "Choisir un dossier ou un volume à analyser"
        panel.prompt = "Analyser"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = false

        if panel.runModal() == .OK, let url = panel.url {
            startScan(at: url)
        }
    }

    func startScan(at url: URL) {
        cancelScan()

        isScanning = true
        errorMessage = nil
        scanProgress = ScanProgress(currentPath: url.path)
        skippedItems = 0
        showFullDiskAccessBanner = false
        hoveredNodeID = nil
        selectedNodeID = nil
        showOnlyOtherGroupInList = false

        scanTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await self.scanner.scan(url: url) { progress in
                    Task { @MainActor [weak self] in
                        self?.scanProgress = progress
                    }
                }
                self.isScanning = false
                self.rootNode = result.rootNode
                self.currentNode = result.rootNode
                self.backStack = []
                self.forwardStack = []
                self.scanDuration = result.duration
                self.skippedItems = result.skippedItems
                self.showFullDiskAccessBanner = result.skippedItems > 0
                self.searchQuery = ""
                self.recomputeCurrentNodeViews()
                self.refreshVolumes()
            } catch is CancellationError {
                self.isScanning = false
            } catch {
                self.isScanning = false
                self.errorMessage = "Impossible d'analyser \(url.path) : \(error.localizedDescription)"
            }
        }
    }

    func rescanCurrentRoot() {
        guard let root = rootNode else { return }
        startScan(at: root.url)
    }

    func cancelScan() {
        scanner.cancel()
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
    }

    func returnHome() {
        cancelScan()
        rootNode = nil
        currentNode = nil
        backStack = []
        forwardStack = []
        currentSlices = []
        sliceColorMap = [:]
        topFiles = []
        categoryStats = []
        extensionStats = []
        hoveredNodeID = nil
        selectedNodeID = nil
        searchQuery = ""
        showOnlyOtherGroupInList = false
        refreshVolumes()
    }

    // MARK: - Navigation (Drill-Down)

    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }
    var canGoUp: Bool { currentNode?.parent != nil }

    func navigate(to node: FileNode) {
        guard node.isDirectory else {
            selectedNodeID = node.id
            return
        }
        guard node.id != currentNode?.id else { return }
        if let current = currentNode {
            backStack.append(current)
        }
        forwardStack.removeAll()
        currentNode = node
        resetSelectionAndRecompute()
    }

    func goBack() {
        guard let previous = backStack.popLast() else { return }
        if let current = currentNode {
            forwardStack.append(current)
        }
        currentNode = previous
        resetSelectionAndRecompute()
    }

    func goForward() {
        guard let next = forwardStack.popLast() else { return }
        if let current = currentNode {
            backStack.append(current)
        }
        currentNode = next
        resetSelectionAndRecompute()
    }

    func goUp() {
        guard let parent = currentNode?.parent else { return }
        navigate(to: parent)
    }

    private func resetSelectionAndRecompute() {
        hoveredNodeID = nil
        hoveredOtherGroup = false
        selectedNodeID = nil
        searchQuery = ""
        showOnlyOtherGroupInList = false
        recomputeCurrentNodeViews()
    }

    // MARK: - Chart Slices & Derived Analytics

    func recomputeCurrentNodeViews() {
        guard let node = currentNode else {
            currentSlices = []
            sliceColorMap = [:]
            topFiles = []
            categoryStats = []
            extensionStats = []
            return
        }

        // 1. Tranches du graphique circulaire (top éléments significatifs + regroupement "Autres")
        let (slices, colors) = buildChartSlices(for: node)
        currentSlices = slices
        sliceColorMap = colors

        // 2. Top 50 des plus gros fichiers dans le dossier courant
        topFiles = TreeAnalyzer.topLargestFiles(under: node, limit: 50)

        // 3. Répartition par type / extension dans le dossier courant
        let breakdown = TreeAnalyzer.fileTypeBreakdown(under: node)
        categoryStats = breakdown.categories
        extensionStats = breakdown.extensions
    }

    private func buildChartSlices(for node: FileNode) -> ([ChartSlice], [UUID: Color]) {
        let nonZeroChildren = node.children.filter { $0.size > 0 }
        let total = nonZeroChildren.reduce(Int64(0)) { $0 + $1.size }
        guard total > 0 else { return ([], [:]) }

        let maxNamedSlices = 11
        let minSliceFraction = 0.015 // 1,5 %

        var primaryNodes: [FileNode] = []
        var groupedNodes: [FileNode] = []

        for (index, child) in nonZeroChildren.enumerated() {
            let fraction = Double(child.size) / Double(total)
            if index < maxNamedSlices && (fraction >= minSliceFraction || index < 5) {
                primaryNodes.append(child)
            } else {
                groupedNodes.append(child)
            }
        }

        // Si un seul élément reste dans "Autres", autant l'afficher directement.
        if groupedNodes.count == 1, let single = groupedNodes.first {
            primaryNodes.append(single)
            groupedNodes.removeAll()
        }

        var slices: [ChartSlice] = []
        var colorMap: [UUID: Color] = [:]
        var currentAngle = -90.0 // Commence à midi (12h)

        for (index, child) in primaryNodes.enumerated() {
            let fraction = Double(child.size) / Double(total)
            let sweep = fraction * 360.0
            let color = ChartPalette.color(at: index)
            colorMap[child.id] = color

            slices.append(
                ChartSlice(
                    id: child.id.uuidString,
                    title: child.name,
                    size: child.size,
                    fraction: fraction,
                    startAngle: .degrees(currentAngle),
                    endAngle: .degrees(currentAngle + sweep),
                    color: color,
                    node: child,
                    groupedNodes: []
                )
            )
            currentAngle += sweep
        }

        if !groupedNodes.isEmpty {
            let otherSize = groupedNodes.reduce(Int64(0)) { $0 + $1.size }
            let fraction = Double(otherSize) / Double(total)
            let sweep = max(0.5, 270.0 - currentAngle)
            for item in groupedNodes {
                colorMap[item.id] = ChartPalette.otherColor
            }
            slices.append(
                ChartSlice(
                    id: "other-group",
                    title: "Autres (\(groupedNodes.count) éléments)",
                    size: otherSize,
                    fraction: fraction,
                    startAngle: .degrees(currentAngle),
                    endAngle: .degrees(currentAngle + sweep),
                    color: ChartPalette.otherColor,
                    node: nil,
                    groupedNodes: groupedNodes
                )
            )
        }

        return (slices, colorMap)
    }

    /// Enfants filtrés pour la liste de droite (recherche + filtre éventuel sur le groupe "Autres").
    var filteredChildren: [FileNode] {
        guard let current = currentNode else { return [] }
        var list = current.children

        if showOnlyOtherGroupInList,
           let otherSlice = currentSlices.first(where: { $0.isOtherGroup }) {
            let ids = Set(otherSlice.groupedNodes.map(\.id))
            list = list.filter { ids.contains($0.id) }
        }

        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            list = list.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
        }
        return list
    }

    var hoveredSlice: ChartSlice? {
        if hoveredOtherGroup {
            return currentSlices.first(where: { $0.isOtherGroup })
        }
        guard let hoveredNodeID else { return nil }
        return currentSlices.first(where: { $0.node?.id == hoveredNodeID })
    }

    // MARK: - Finder & Trash Actions

    func revealInFinder(_ node: FileNode) {
        DiskActions.revealInFinder(node.url)
    }

    func openItem(_ node: FileNode) {
        DiskActions.openItem(node.url)
    }

    func copyPath(_ node: FileNode) {
        DiskActions.copyPath(node.url)
        showToast("Chemin copié : \(node.name)")
    }

    func requestMoveToTrash(_ node: FileNode) {
        pendingTrashNode = node
    }

    func confirmMoveToTrash() {
        guard let node = pendingTrashNode else { return }
        pendingTrashNode = nil

        do {
            try DiskActions.moveToTrash(node.url)
            removeNodeFromTree(node)
            showToast("« \(node.name) » déplacé vers la corbeille (\(SizeFormatter.string(from: node.size)) libérés)")
            refreshVolumes()
        } catch {
            errorMessage = "Impossible de mettre « \(node.name) » à la corbeille : \(error.localizedDescription)"
        }
    }

    /// Met à jour instantanément l'arborescence et les graphiques après suppression sans rescanner.
    private func removeNodeFromTree(_ node: FileNode) {
        let removedSize = node.size
        let removedFiles = node.fileCount
        let removedFolders = node.folderCount + (node.isDirectory ? 1 : 0)

        if let parent = node.parent {
            parent.children.removeAll { $0.id == node.id }

            // Propage la diminution de taille sur tous les ancêtres et retri les enfants.
            var cursor: FileNode? = parent
            while let ancestor = cursor {
                ancestor.size = max(0, ancestor.size - removedSize)
                ancestor.fileCount = max(0, ancestor.fileCount - removedFiles)
                ancestor.folderCount = max(0, ancestor.folderCount - removedFolders)
                ancestor.children.sort { $0.size > $1.size }
                cursor = ancestor.parent
            }
        }

        // Si le nœud supprimé était le dossier courant, remonter au parent.
        if currentNode?.id == node.id {
            currentNode = node.parent ?? rootNode
        }

        // Nettoyer les piles d'historique si elles référencent le nœud supprimé.
        backStack.removeAll { $0.id == node.id }
        forwardStack.removeAll { $0.id == node.id }

        if hoveredNodeID == node.id { hoveredNodeID = nil }
        if selectedNodeID == node.id { selectedNodeID = nil }

        treeRevision += 1
        recomputeCurrentNodeViews()
    }

    private func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}
