import SwiftUI

struct StatusBar: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        HStack(spacing: 12) {
            Text("\(vm.issues.count) issues")
                .foregroundStyle(.secondary)
            Text("Sort: \(vm.sort.column.label) \(vm.sort.descending ? "desc" : "asc")")
                .foregroundStyle(.secondary)
            Spacer()
            if !vm.statusMessage.isEmpty {
                Text(vm.statusMessage)
                    .foregroundStyle(.secondary)
            }
            if vm.lastToggledID != nil {
                Button("Undo") { vm.undoLastToggle() }
                    .buttonStyle(.link)
            }
        }
        .font(.caption)
    }
}
