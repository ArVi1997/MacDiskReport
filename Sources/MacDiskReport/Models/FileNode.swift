import Foundation

/// Représente un fichier ou un dossier dans l'arborescence scannée.
final class FileNode: Identifiable, Hashable {
    let id: UUID
    let name: String
    let url: URL
    let isDirectory: Bool
    let isPackage: Bool
    let fileExtension: String
    let category: FileCategory

    /// Taille réellement occupée sur le disque (en octets).
    var size: Int64
    /// Nombre total de fichiers contenus (1 pour un fichier simple).
    var fileCount: Int
    /// Nombre total de sous-dossiers contenus.
    var folderCount: Int
    /// Enfants directs, triés par taille décroissante.
    var children: [FileNode]
    /// Lien faible vers le parent pour naviguer et recalculer les tailles après suppression.
    weak var parent: FileNode?

    init(
        id: UUID = UUID(),
        name: String,
        url: URL,
        isDirectory: Bool,
        isPackage: Bool = false,
        fileExtension: String = "",
        size: Int64 = 0,
        fileCount: Int = 0,
        folderCount: Int = 0,
        children: [FileNode] = [],
        parent: FileNode? = nil
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.fileExtension = fileExtension
        self.category = isDirectory && !isPackage
            ? .other
            : FileCategory.classify(fileExtension: fileExtension, isPackage: isPackage)
        self.size = size
        self.fileCount = fileCount
        self.folderCount = folderCount
        self.children = children
        self.parent = parent
    }

    /// Peut-on naviguer dans ce nœud pour voir son contenu ?
    var isNavigable: Bool {
        isDirectory && !children.isEmpty
    }

    /// Pourcentage par rapport à la taille du dossier parent.
    func percentage(of total: Int64) -> Double {
        guard total > 0 else { return 0 }
        return Double(size) / Double(total)
    }

    /// Chemin de nœuds depuis la racine jusqu'à ce nœud (pour le fil d'Ariane).
    var ancestorChain: [FileNode] {
        var chain: [FileNode] = []
        var cursor: FileNode? = self
        while let node = cursor {
            chain.append(node)
            cursor = node.parent
        }
        return chain.reversed()
    }

    static func == (lhs: FileNode, rhs: FileNode) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

/// Formateur de taille lisible (Ko, Mo, Go, To) adapté à macOS.
enum SizeFormatter {
    private static let formatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowsNonnumericFormatting = false
        f.isAdaptive = true
        return f
    }()

    static func string(from bytes: Int64) -> String {
        formatter.string(fromByteCount: max(0, bytes))
    }

    static func percentString(_ ratio: Double) -> String {
        let pct = ratio * 100.0
        if pct < 0.1 && pct > 0 {
            return "< 0,1 %"
        }
        return String(format: "%.1f %%", pct).replacingOccurrences(of: ".", with: ",")
    }
}
