import Foundation

@main
struct VerifyScanner {
    static func assertTrue(_ condition: Bool, _ message: String) {
        if !condition {
            fputs("FAIL: \(message)\n", stderr)
            exit(1)
        }
    }

    static func main() async {
        do {
            let fm = FileManager.default
            let tempDir = fm.temporaryDirectory
                .appendingPathComponent("MacDiskReportSelfTest-\(UUID().uuidString)", isDirectory: true)
            try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: tempDir) }

            let videosDir = tempDir.appendingPathComponent("Videos", isDirectory: true)
            let docsDir = tempDir.appendingPathComponent("Docs", isDirectory: true)
            let nestedDir = videosDir.appendingPathComponent("Vacances", isDirectory: true)
            try fm.createDirectory(at: nestedDir, withIntermediateDirectories: true)
            try fm.createDirectory(at: docsDir, withIntermediateDirectories: true)

            let bigVideo = nestedDir.appendingPathComponent("film.mp4")
            let smallPdf = docsDir.appendingPathComponent("rapport.pdf")
            let rootZip = tempDir.appendingPathComponent("backup.zip")

            try Data(repeating: 0xAB, count: 120_000).write(to: bigVideo)
            try Data(repeating: 0xCD, count: 20_000).write(to: smallPdf)
            try Data(repeating: 0xEF, count: 60_000).write(to: rootZip)

            // Lien symbolique circulaire qui ne doit pas provoquer de boucle infinie.
            let loopLink = nestedDir.appendingPathComponent("loop-to-root")
            try fm.createSymbolicLink(at: loopLink, withDestinationURL: tempDir)

            let scanner = DiskScanner()
            let result = try await scanner.scan(url: tempDir) { _ in }

            assertTrue(result.rootNode.fileCount == 3, "Expected 3 files, got \(result.rootNode.fileCount)")
            assertTrue(result.rootNode.folderCount == 3, "Expected 3 folders, got \(result.rootNode.folderCount)")
            assertTrue(result.rootNode.children.count == 3, "Expected 3 direct children, got \(result.rootNode.children.count)")
            assertTrue(result.rootNode.children.first?.name == "Videos", "Expected Videos first, got \(result.rootNode.children.first?.name ?? "nil")")
            assertTrue(result.rootNode.size >= 200_000, "Expected allocated size >= 200000, got \(result.rootNode.size)")

            // Vérifier la chaîne d'ancêtres (fil d'Ariane)
            let videosNode = result.rootNode.children.first!
            let vacancesNode = videosNode.children.first!
            assertTrue(vacancesNode.ancestorChain.map(\.name) == [tempDir.lastPathComponent, "Videos", "Vacances"], "Unexpected ancestor chain")

            // Vérifier Top 50 fichiers
            let topFiles = TreeAnalyzer.topLargestFiles(under: result.rootNode, limit: 10)
            assertTrue(topFiles.map(\.name) == ["film.mp4", "backup.zip", "rapport.pdf"], "Unexpected topFiles order: \(topFiles.map(\.name))")

            // Vérifier répartition par catégories et extensions
            let breakdown = TreeAnalyzer.fileTypeBreakdown(under: result.rootNode)
            assertTrue(breakdown.categories.first?.category == .videos, "Expected .videos first")
            assertTrue(breakdown.extensions.count == 3, "Expected 3 extensions, got \(breakdown.extensions.count)")

            // Vérifier la classification d'extensions
            assertTrue(FileCategory.classify(fileExtension: "mov") == .videos, "mov -> videos")
            assertTrue(FileCategory.classify(fileExtension: "heic") == .images, "heic -> images")
            assertTrue(FileCategory.classify(fileExtension: "dmg") == .archives, "dmg -> archives")
            assertTrue(FileCategory.classify(fileExtension: "swift") == .code, "swift -> code")
            assertTrue(FileCategory.classify(fileExtension: "ts") == .code, "ts -> code")
            assertTrue(FileCategory.classify(fileExtension: "pdf") == .documents, "pdf -> documents")
            assertTrue(FileCategory.classify(fileExtension: "app", isPackage: true) == .applications, "app package -> applications")

            print("OK: Tous les tests DiskScanner, TreeAnalyzer, Symlink-Loop et FileCategory ont réussi !")
        } catch {
            fputs("FAIL: \(error)\n", stderr)
            exit(1)
        }
    }
}
