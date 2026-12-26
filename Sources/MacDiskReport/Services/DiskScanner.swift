import Foundation

/// Moteur de scan disque rapide, multi-thread, sécurisé contre les boucles de liens symboliques
/// et les doubles comptages APFS (firmlinks / volumes montés).
final class DiskScanner {
    private final class AtomicProgress: @unchecked Sendable {
        private let lock = NSLock()
        private var bytes: Int64 = 0
        private var files: Int = 0
        private var folders: Int = 0
        private var skipped: Int = 0
        private var currentPath: String = ""
        private var cancelled: Bool = false

        var isCancelled: Bool {
            lock.lock()
            defer { lock.unlock() }
            return cancelled
        }

        func cancel() {
            lock.lock()
            cancelled = true
            lock.unlock()
        }

        func recordFile(size: Int64) {
            lock.lock()
            bytes += size
            files += 1
            lock.unlock()
        }

        func recordFolder(path: String) {
            lock.lock()
            folders += 1
            currentPath = path
            lock.unlock()
        }

        func recordSkipped() {
            lock.lock()
            skipped += 1
            lock.unlock()
        }

        func snapshot() -> ScanProgress {
            lock.lock()
            defer { lock.unlock() }
            return ScanProgress(
                scannedBytes: bytes,
                scannedFiles: files,
                scannedFolders: folders,
                skippedItems: skipped,
                currentPath: currentPath
            )
        }
    }

    private static let resourceKeys: [URLResourceKey] = [
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .isPackageKey,
        .isAliasFileKey,
        .totalFileAllocatedSizeKey,
        .fileAllocatedSizeKey,
        .fileSizeKey
    ]

    /// Chemins virtuels / points de montage dupliqués à ignorer lorsqu'on scanne la racine "/".
    private static let rootExcludedPaths: Set<String> = [
        "/dev",
        "/Volumes",
        "/System/Volumes",
        "/Network",
        "/net",
        "/home",
        "/cores",
        "/.vol"
    ]

    private var activeProgress: AtomicProgress?

    func cancel() {
        activeProgress?.cancel()
    }

    /// Scanne un dossier ou volume donné de façon asynchrone et remonte la progression en direct.
    func scan(
        url: URL,
        onProgress: @escaping @Sendable (ScanProgress) -> Void
    ) async throws -> ScanResult {
        let startTime = Date()
        let standardizedRoot = url.standardizedFileURL
        let progress = AtomicProgress()
        self.activeProgress = progress

        // Tâche dédiée pour remonter la progression à ~10 Hz sans saturer le MainActor.
        let progressTask = Task.detached(priority: .utility) {
            while !Task.isCancelled && !progress.isCancelled {
                onProgress(progress.snapshot())
                try? await Task.sleep(nanoseconds: 100_000_000) // 100 ms
            }
        }

        defer {
            progressTask.cancel()
            self.activeProgress = nil
        }

        let isScanningSystemRoot = standardizedRoot.path == "/"

        let rootNode: FileNode = try await Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { throw CancellationError() }
            let node = self.scanRootConcurrently(
                url: standardizedRoot,
                isSystemRoot: isScanningSystemRoot,
                progress: progress
            )
            if progress.isCancelled || Task.isCancelled {
                throw CancellationError()
            }
            return node
        }.value

        let finalSnapshot = progress.snapshot()
        onProgress(finalSnapshot)

        return ScanResult(
            rootNode: rootNode,
            skippedItems: finalSnapshot.skippedItems,
            duration: Date().timeIntervalSince(startTime)
        )
    }

    /// Parallélise le scan sur les sous-dossiers de niveau 1 (et 2 si peu de dossiers à la racine)
    /// en limitant le nombre de threads actifs au nombre de cœurs CPU.
    private func scanRootConcurrently(
        url: URL,
        isSystemRoot: Bool,
        progress: AtomicProgress
    ) -> FileNode {
        let rootName = displayName(for: url)
        let rootNode = FileNode(
            name: rootName,
            url: url,
            isDirectory: true,
            isPackage: false
        )

        progress.recordFolder(path: url.path)

        let fm = FileManager.default
        let contents: [URL]
        do {
            contents = try fm.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: Self.resourceKeys,
                options: []
            )
        } catch {
            progress.recordSkipped()
            return rootNode
        }

        let maxWorkers = max(2, min(8, ProcessInfo.processInfo.activeProcessorCount))
        let semaphore = DispatchSemaphore(value: maxWorkers)
        let group = DispatchGroup()
        let queue = DispatchQueue(label: "com.macdiskreport.scanner", qos: .userInitiated, attributes: .concurrent)

        let childrenLock = NSLock()
        var directChildren: [FileNode] = []

        for childURL in contents {
            if progress.isCancelled { break }
            if shouldExclude(url: childURL, isSystemRoot: isSystemRoot) {
                continue
            }

            let values = try? childURL.resourceValues(forKeys: Set(Self.resourceKeys))
            if values?.isSymbolicLink == true {
                continue
            }

            let isDir = values?.isDirectory == true
            let isPackage = values?.isPackage == true

            if isDir {
                group.enter()
                semaphore.wait()
                queue.async {
                    defer {
                        semaphore.signal()
                        group.leave()
                    }
                    if progress.isCancelled { return }
                    let childNode = self.scanDirectoryRecursive(
                        url: childURL,
                        isPackage: isPackage,
                        isSystemRoot: isSystemRoot,
                        progress: progress
                    )
                    childNode.parent = rootNode
                    childrenLock.lock()
                    directChildren.append(childNode)
                    childrenLock.unlock()
                }
            } else {
                let fileSize = Self.allocatedSize(from: values)
                let fileNode = FileNode(
                    name: childURL.lastPathComponent,
                    url: childURL,
                    isDirectory: false,
                    isPackage: false,
                    fileExtension: childURL.pathExtension.lowercased(),
                    size: fileSize,
                    fileCount: 1,
                    folderCount: 0,
                    parent: rootNode
                )
                progress.recordFile(size: fileSize)
                childrenLock.lock()
                directChildren.append(fileNode)
                childrenLock.unlock()
            }
        }

        group.wait()

        directChildren.sort { $0.size > $1.size }
        rootNode.children = directChildren

        var totalSize: Int64 = 0
        var totalFiles = 0
        var totalFolders = 0
        for child in directChildren {
            totalSize += child.size
            totalFiles += child.fileCount
            totalFolders += child.folderCount + (child.isDirectory ? 1 : 0)
        }
        rootNode.size = totalSize
        rootNode.fileCount = totalFiles
        rootNode.folderCount = totalFolders

        return rootNode
    }

    private func scanDirectoryRecursive(
        url: URL,
        isPackage: Bool,
        isSystemRoot: Bool,
        progress: AtomicProgress
    ) -> FileNode {
        let node = FileNode(
            name: url.lastPathComponent,
            url: url,
            isDirectory: true,
            isPackage: isPackage,
            fileExtension: url.pathExtension.lowercased()
        )

        if progress.isCancelled { return node }
        progress.recordFolder(path: url.path)

        let fm = FileManager.default
        let contents: [URL]
        do {
            contents = try fm.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: Self.resourceKeys,
                options: []
            )
        } catch {
            progress.recordSkipped()
            return node
        }

        var children: [FileNode] = []
        children.reserveCapacity(contents.count)

        var totalSize: Int64 = 0
        var totalFiles = 0
        var totalFolders = 0

        for childURL in contents {
            if progress.isCancelled { break }
            if shouldExclude(url: childURL, isSystemRoot: isSystemRoot) {
                continue
            }

            let values = try? childURL.resourceValues(forKeys: Set(Self.resourceKeys))
            if values?.isSymbolicLink == true {
                continue
            }

            let isDir = values?.isDirectory == true
            let childIsPackage = values?.isPackage == true

            if isDir {
                let childNode = scanDirectoryRecursive(
                    url: childURL,
                    isPackage: childIsPackage,
                    isSystemRoot: isSystemRoot,
                    progress: progress
                )
                childNode.parent = node
                children.append(childNode)
                totalSize += childNode.size
                totalFiles += childNode.fileCount
                totalFolders += childNode.folderCount + 1
            } else {
                let fileSize = Self.allocatedSize(from: values)
                let fileNode = FileNode(
                    name: childURL.lastPathComponent,
                    url: childURL,
                    isDirectory: false,
                    isPackage: false,
                    fileExtension: childURL.pathExtension.lowercased(),
                    size: fileSize,
                    fileCount: 1,
                    folderCount: 0,
                    parent: node
                )
                progress.recordFile(size: fileSize)
                children.append(fileNode)
                totalSize += fileSize
                totalFiles += 1
            }
        }

        children.sort { $0.size > $1.size }
        node.children = children
        node.size = totalSize
        node.fileCount = totalFiles
        node.folderCount = totalFolders

        return node
    }

    private func shouldExclude(url: URL, isSystemRoot: Bool) -> Bool {
        guard isSystemRoot else { return false }
        let path = url.path
        if Self.rootExcludedPaths.contains(path) {
            return true
        }
        return false
    }

    private static func allocatedSize(from values: URLResourceValues?) -> Int64 {
        if let totalAlloc = values?.totalFileAllocatedSize {
            return Int64(totalAlloc)
        }
        if let alloc = values?.fileAllocatedSize {
            return Int64(alloc)
        }
        if let logical = values?.fileSize {
            return Int64(logical)
        }
        return 0
    }

    private func displayName(for url: URL) -> String {
        if url.path == "/" {
            if let volName = try? url.resourceValues(forKeys: [.volumeNameKey]).volumeName, !volName.isEmpty {
                return volName
            }
            return "Macintosh HD"
        }
        return url.lastPathComponent
    }
}

/// Utilitaires d'analyse sur un sous-arbre (Top 50 fichiers, répartition par type).
enum TreeAnalyzer {
    /// Retourne les `limit` plus gros fichiers contenus sous `node` (triés par taille décroissante).
    static func topLargestFiles(under root: FileNode, limit: Int = 50) -> [FileNode] {
        var files: [FileNode] = []
        var stack: [FileNode] = [root]

        while let current = stack.popLast() {
            if !current.isDirectory {
                if current.size > 0 {
                    files.append(current)
                }
            } else {
                for child in current.children {
                    stack.append(child)
                }
            }
        }

        files.sort { $0.size > $1.size }
        if files.count > limit {
            return Array(files.prefix(limit))
        }
        return files
    }

    /// Calcule la répartition par catégorie et par extension pour tous les fichiers sous `root`.
    static func fileTypeBreakdown(under root: FileNode) -> (categories: [CategoryStat], extensions: [ExtensionStat]) {
        var extSizes: [String: (size: Int64, count: Int, category: FileCategory)] = [:]
        var stack: [FileNode] = [root]

        while let current = stack.popLast() {
            if current.isPackage && current.isDirectory {
                // Traiter un bundle (.app, .dmg, etc.) comme une entrée Application si c'est une app,
                // tout en permettant sinon de compter ses fichiers internes.
                if current.fileExtension == "app" {
                    let key = "app"
                    var entry = extSizes[key] ?? (0, 0, .applications)
                    entry.size += current.size
                    entry.count += 1
                    extSizes[key] = entry
                    continue
                }
            }

            if !current.isDirectory {
                let ext = current.fileExtension.lowercased()
                let category = FileCategory.classify(fileExtension: ext)
                var entry = extSizes[ext] ?? (0, 0, category)
                entry.size += current.size
                entry.count += 1
                extSizes[ext] = entry
            } else {
                for child in current.children {
                    stack.append(child)
                }
            }
        }

        let allExtensions: [ExtensionStat] = extSizes.map { key, val in
            ExtensionStat(ext: key, category: val.category, totalSize: val.size, fileCount: val.count)
        }.sorted { $0.totalSize > $1.totalSize }

        var byCategory: [FileCategory: [ExtensionStat]] = [:]
        for extStat in allExtensions {
            byCategory[extStat.category, default: []].append(extStat)
        }

        let categories: [CategoryStat] = FileCategory.allCases.compactMap { cat in
            guard let exts = byCategory[cat], !exts.isEmpty else { return nil }
            let totalSize = exts.reduce(0) { $0 + $1.totalSize }
            let totalCount = exts.reduce(0) { $0 + $1.fileCount }
            return CategoryStat(
                category: cat,
                totalSize: totalSize,
                fileCount: totalCount,
                topExtensions: Array(exts.prefix(8))
            )
        }.sorted { $0.totalSize > $1.totalSize }

        return (categories, allExtensions)
    }
}
