import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct MacDiskReportApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var viewModel = DiskReportViewModel()

    var body: some Scene {
        WindowGroup("MacDiskReport") {
            MainView(viewModel: viewModel)
                .frame(minWidth: 960, minHeight: 620)
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1180, height: 740)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Scanner un dossier…") {
                    viewModel.pickFolderAndScan()
                }
                .keyboardShortcut("o", modifiers: [.command])

                Button("Rescanner") {
                    viewModel.rescanCurrentRoot()
                }
                .keyboardShortcut("r", modifiers: [.command])
                .disabled(viewModel.rootNode == nil || viewModel.isScanning)
            }

            CommandMenu("Navigation") {
                Button("Précédent") {
                    viewModel.goBack()
                }
                .keyboardShortcut("[", modifiers: [.command])
                .disabled(!viewModel.canGoBack)

                Button("Suivant") {
                    viewModel.goForward()
                }
                .keyboardShortcut("]", modifiers: [.command])
                .disabled(!viewModel.canGoForward)

                Button("Dossier parent") {
                    viewModel.goUp()
                }
                .keyboardShortcut(.upArrow, modifiers: [.command])
                .disabled(!viewModel.canGoUp)

                Divider()

                Button("Afficher le dossier courant dans le Finder") {
                    if let current = viewModel.currentNode {
                        viewModel.revealInFinder(current)
                    }
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(viewModel.currentNode == nil)
            }
        }
    }
}
