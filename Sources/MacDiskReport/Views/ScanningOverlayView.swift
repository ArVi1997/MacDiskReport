import AppKit
import SwiftUI

/// Écran de progression temps réel pendant le scan disque.
struct ScanningOverlayView: View {
    @ObservedObject var viewModel: DiskReportViewModel

    var body: some View {
        VStack(spacing: 20) {
            ProgressView()
                .controlSize(.large)
                .scaleEffect(1.2)

            VStack(spacing: 6) {
                Text("Analyse du stockage en cours…")
                    .font(.title2.weight(.semibold))

                Text(SizeFormatter.string(from: viewModel.scanProgress.scannedBytes))
                    .font(.system(size: 32, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.accentColor)
            }

            HStack(spacing: 24) {
                VStack(spacing: 2) {
                    Text(viewModel.scanProgress.scannedFiles.formatted())
                        .font(.headline.monospacedDigit())
                    Text("Fichiers")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Divider().frame(height: 28)
                VStack(spacing: 2) {
                    Text(viewModel.scanProgress.scannedFolders.formatted())
                        .font(.headline.monospacedDigit())
                    Text("Dossiers")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if viewModel.scanProgress.skippedItems > 0 {
                    Divider().frame(height: 28)
                    VStack(spacing: 2) {
                        Text(viewModel.scanProgress.skippedItems.formatted())
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(.orange)
                        Text("Protégés")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(NSColor.controlBackgroundColor))
            )

            Text(viewModel.scanProgress.currentPath)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 520)

            Button(role: .cancel) {
                viewModel.cancelScan()
            } label: {
                Label("Annuler le scan", systemImage: "stop.circle")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
