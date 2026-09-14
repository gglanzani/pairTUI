import SwiftUI

struct ContentView: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        Group {
            if vm.db == nil {
                WelcomeView()
            } else {
                mainBody
            }
        }
        .sheet(isPresented: $vm.isEditing) {
            EditIssueView()
        }
        .sheet(isPresented: $vm.showColumnPicker, onDismiss: { vm.closeColumnPicker() }) {
            ColumnPickerView()
        }
        .background(ShortcutMonitorView(vm: vm))
    }

    private var mainBody: some View {
        VStack(spacing: 0) {
            FilterBar()
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            Divider()

            if vm.showPreview {
                HSplitView {
                    IssueListView()
                        .frame(minWidth: 380)
                    PreviewPane()
                        .frame(minWidth: 260)
                }
            } else {
                IssueListView()
            }

            Divider()
            StatusBar()
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
        }
        .toolbar {
            ToolbarItemGroup {
                Button {
                    vm.refresh()
                } label: {
                    Label("Reload", systemImage: "arrow.clockwise")
                }
                .help("Reload from the database")

                Button {
                    vm.toggleSelected()
                } label: {
                    let closed = vm.selectedIssue?.status == "closed"
                    Label(closed ? "Reopen" : "Close", systemImage: closed ? "arrow.uturn.left.circle" : "checkmark.circle")
                }
                .disabled(vm.selectedIssue == nil)
                .help("Close or reopen the selected issue")

                Button {
                    vm.openEditForSelected()
                } label: {
                    Label("Edit", systemImage: "square.and.pencil")
                }
                .disabled(vm.selectedIssue == nil)
                .help("Edit the selected issue")

                Toggle(isOn: $vm.showPreview) {
                    Label("Preview", systemImage: "sidebar.right")
                }
                .help("Show or hide the body preview")

                Button {
                    vm.showColumnPicker = true
                } label: {
                    Label("Columns", systemImage: "slider.horizontal.3")
                }
                .help("Choose visible columns")
            }
        }
    }
}
