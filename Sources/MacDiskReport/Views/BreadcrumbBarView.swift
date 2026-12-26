import AppKit
import SwiftUI

/// Barre de navigation supérieure : Précédent / Suivant / Remonter + Fil d'Ariane cliquable + Actions.
struct BreadcrumbBarView: View {
    @ObservedObject var viewModel: DiskReportViewModel

    var body: some View {
        HStack(spacing: 10) {
            // Boutons Précédent / Suivant / Remonter
            HStack(spacing: 4) {
                Button {
                    viewModel.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                }
                .disabled(!viewModel.canGoBack)
                .help("Précédent")

                Button {
                    viewModel.goForward()
                } label: {
                    Image(systemName: "chevron.right")
                }
                .disabled(!viewModel.canGoForward)
                .help("Suivant")

                Button {
                    viewModel.goUp()
                } label: {
                    Image(systemName: "arrow.up")
                }
                .disabled(!viewModel.canGoUp)
                .help("Dossier parent")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            // Fil d'Ariane scrollable
            if let current = viewModel.currentNode {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        let chain = current.ancestorChain
                        ForEach(Array(chain.enumerated()), id: \.element.id) { index, node in
                            if index > 0 {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            let isCurrent = index == chain.count - 1
                            Button {
                                viewModel.navigate(to: node)
                            } label: {
                                HStack(spacing: 4) {
                                    if index == 0 {
                                        Image(systemName: "internaldrive.fill")
                                            .font(.caption)
                                    }
                                    Text(node.name)
                                        .font(.callout.weight(isCurrent ? .semibold : .regular))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(isCurrent ? Color.accentColor.opacity(0.15) : Color.clear)
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    viewModel.revealInFinder(node)
                                } label: {
                                    Label("Afficher dans le Finder", systemImage: "folder")
                                }
                                Button {
                                    viewModel.copyPath(node)
                                } label: {
                                    Label("Copier le chemin", systemImage: "doc.on.doc")
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Spacer()

            if let current = viewModel.currentNode {
                Button {
                    viewModel.revealInFinder(current)
                } label: {
                    Label("Finder", systemImage: "folder")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Ouvrir ce dossier dans le Finder")
            }

            Button {
                viewModel.rescanCurrentRoot()
            } label: {
                Label("Rescanner", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Relancer le scan complet")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(NSColor.windowBackgroundColor))
    }
}
