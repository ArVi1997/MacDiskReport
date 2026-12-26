import AppKit
import Foundation

/// Actions système macOS natives (Finder, Corbeille, Volumes, Réglages Système).
enum DiskActions {
    /// Ouvre le Finder et sélectionne l'élément (fichier ou dossier).
    static func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Ouvre directement le fichier ou le dossier avec l'application par défaut (ou dans le Finder).
    static func openItem(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    /// Copie le chemin POSIX dans le presse-papiers.
    static func copyPath(_ url: URL) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(url.path, forType: .string)
    }

    /// Déplace l'élément vers la corbeille macOS.
    @discardableResult
    static func moveToTrash(_ url: URL) throws -> URL? {
        var resultingURL: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
        return resultingURL as URL?
    }

    /// Ouvre Réglages Système -> Confidentialité et sécurité -> Accès complet au disque.
    static func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Liste les volumes montés sur le Mac (disque interne, disques externes, clés USB).
    static func mountedVolumes() -> [VolumeInfo] {
        let keys: [URLResourceKey] = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey,
            .volumeIsRemovableKey,
            .volumeIsInternalKey,
            .volumeIsBrowsableKey
        ]

        guard let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: keys,
            options: [.skipHiddenVolumes]
        ) else {
            return []
        }

        return urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
            let name = values.volumeName ?? url.lastPathComponent
            let total = Int64(values.volumeTotalCapacity ?? 0)
            let available: Int64
            if let important = values.volumeAvailableCapacityForImportantUsage, important > 0 {
                available = important
            } else {
                available = Int64(values.volumeAvailableCapacity ?? 0)
            }
            guard total > 0 else { return nil }
            return VolumeInfo(
                id: url.path,
                name: name,
                url: url,
                totalCapacity: total,
                availableCapacity: available,
                isRemovable: values.volumeIsRemovable ?? false,
                isInternal: values.volumeIsInternal ?? (url.path == "/")
            )
        }
    }

    /// Icône native macOS pour un fichier ou dossier donné.
    static func icon(for url: URL) -> NSImage {
        let img = NSWorkspace.shared.icon(forFile: url.path)
        img.size = NSSize(width: 20, height: 20)
        return img
    }
}
