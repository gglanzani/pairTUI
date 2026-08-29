import SwiftUI

@main
struct PairGUIApp: App {
    @StateObject private var viewModel = AppViewModel()

    var body: some Scene {
        WindowGroup("pairtui") {
            ContentView()
                .environmentObject(viewModel)
                .frame(minWidth: 760, minHeight: 480)
        }
        .commands {
            CommandGroup(replacing: .newItem) { }
            CommandMenu("Database") {
                Button("Open Database…") {
                    if let path = AppViewModel.pickDatabaseFile() {
                        viewModel.openDatabase(at: path)
                    }
                }
                .keyboardShortcut("o", modifiers: [.command])

                Button("Reload") {
                    viewModel.refresh()
                }
                .keyboardShortcut("r", modifiers: [.command])
                .disabled(viewModel.db == nil)

                Divider()

                Button(viewModel.selectedIssue?.status == "closed" ? "Reopen Issue" : "Close Issue") {
                    viewModel.toggleSelected()
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(viewModel.selectedIssue == nil)

                Button("Undo Last Toggle") {
                    viewModel.undoLastToggle()
                }
                .keyboardShortcut("z", modifiers: [.command])
                .disabled(viewModel.lastToggledID == nil)

                Button("Edit Issue…") {
                    viewModel.openEditForSelected()
                }
                .keyboardShortcut("e", modifiers: [.command])
                .disabled(viewModel.selectedIssue == nil)

                Divider()

                Button("Show Columns…") {
                    viewModel.showColumnPicker = true
                }
                .disabled(viewModel.db == nil)

                Toggle("Show Body Preview", isOn: $viewModel.showPreview)
                    .disabled(viewModel.db == nil)
            }
        }
    }
}
