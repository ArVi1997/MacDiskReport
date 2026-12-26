import AppKit
import SwiftUI

/// Écran d'accueil : sélection rapide d'un volume monté ou d'un dossier clé du Mac.
struct EmptyStateView: View {
    @ObservedObject var viewModel: DiskReportViewModel

    private var quickFolders: [(title: String, subtitle: String, icon: String, url: URL)] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            ("Dossier personnel", home.path, "house.fill", home),
            ("Téléchargements", "Fichiers téléchargés", "arrow.down.circle.fill", home.appendingPathComponent("Downloads")),
            ("Documents", "Vos documents", "folder.fill", home.appendingPathComponent("Documents")),
            ("Bureau", "Fichiers du bureau", "menubar.dock.rectangle", home.appendingPathComponent("Desktop")),
            ("Applications", "/Applications", "square.grid.2x2.fill", URL(fileURLWithPath: "/Applications"))
        ].filter { FileManager.default.fileExists(atPath: $0.url.path) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                // En-tête héro
                VStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(
                                AngularGradient(
                                    colors: [
                                        ChartPalette.colors[0],
                                        ChartPalette.colors[1],
                                        ChartPalette.colors[2],
                                        ChartPalette.colors[3],
                                        ChartPalette.colors[4],
                                        ChartPalette.colors[0]
                                    ],
                                    center: .center
                                )
                            )
                            .frame(width: 68, height: 68)
                            .shadow(color: .black.opacity(0.15), radius: 10, x: 0, y: 4)
                        Circle()
                            .fill(Color(NSColor.windowBackgroundColor))
                            .frame(width: 30, height: 30)
                    }

                    Text("MacDiskReport")
                        .font(.largeTitle.bold())
                    Text("Analysez l'espace disque de votre Mac, explorez vos dossiers en graphique circulaire et ouvrez n'importe quel élément dans le Finder.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 520)

                    Button {
                        viewModel.pickFolderAndScan()
                    } label: {
                        Label("Choisir un dossier à analyser…", systemImage: "folder.badge.plus")
                            .font(.callout.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.top, 4)
                }
                .padding(.top, 24)

                // Volumes montés
                if !viewModel.volumes.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Disques & Volumes")
                                .font(.headline)
                            Spacer()
                            Button {
                                viewModel.refreshVolumes()
                            } label: {
                                Label("Actualiser", systemImage: "arrow.clockwise")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                        }

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14) {
                            ForEach(viewModel.volumes) { volume in
                                VolumeCard(volume: volume) {
                                    viewModel.startScan(at: volume.url)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: 820)
                }

                // Raccourcis dossiers fréquents
                VStack(alignment: .leading, spacing: 12) {
                    Text("Accès rapides")
                        .font(.headline)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 12)], spacing: 12) {
                        ForEach(quickFolders, id: \.url) { folder in
                            Button {
                                viewModel.startScan(at: folder.url)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Image(systemName: folder.icon)
                                        .font(.title2)
                                        .foregroundStyle(Color.accentColor)
                                    Text(folder.title)
                                        .font(.callout.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(folder.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(Color(NSColor.controlBackgroundColor))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: 820)

                // Astuce Accès complet au disque
                HStack(spacing: 12) {
                    Image(systemName: "lock.shield")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Astuce macOS pour scanner tout le disque")
                            .font(.caption.weight(.semibold))
                        Text("Pour analyser les dossiers protégés (Bibliothèque, Mail, Messages…), vous pouvez autoriser MacDiskReport dans Réglages Système › Confidentialité et sécurité › Accès complet au disque.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Ouvrir les réglages") {
                        DiskActions.openFullDiskAccessSettings()
                    }
                    .controlSize(.small)
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(NSColor.controlBackgroundColor).opacity(0.7))
                )
                .frame(maxWidth: 820)
                .padding(.bottom, 24)
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct VolumeCard: View {
    let volume: VolumeInfo
    let onScan: () -> Void
    @State private var isHovered = false

    private var barColor: Color {
        if volume.usedRatio > 0.9 { return .red }
        if volume.usedRatio > 0.75 { return .orange }
        return .accentColor
    }

    var body: some View {
        Button(action: onScan) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: volume.isRemovable ? "externaldrive.fill" : "internaldrive.fill")
                        .font(.title2)
                        .foregroundStyle(barColor)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(volume.name)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text("\(SizeFormatter.string(from: volume.availableCapacity)) disponibles sur \(SizeFormatter.string(from: volume.totalCapacity))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.1))
                        Capsule()
                            .fill(barColor)
                            .frame(width: max(6, geo.size.width * CGFloat(volume.usedRatio)))
                    }
                }
                .frame(height: 8)

                HStack {
                    Text("\(SizeFormatter.string(from: volume.usedCapacity)) utilisés")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("Analyser →")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(NSColor.controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isHovered ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.08), lineWidth: isHovered ? 1.5 : 1)
            )
            .shadow(color: isHovered ? Color.black.opacity(0.08) : .clear, radius: 6, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
