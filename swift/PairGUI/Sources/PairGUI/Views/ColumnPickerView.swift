import SwiftUI

struct ColumnPickerView: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Columns")
                .font(.title3.bold())
                .padding()

            List {
                ForEach(vm.columns) { col in
                    HStack {
                        Image(systemName: col.enabled ? "checkmark.square.fill" : "square")
                            .foregroundStyle(col.key == .title ? Color.secondary : Color.accentColor)
                        Text(col.label)
                        if col.key == .title {
                            Text("(always on)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        vm.toggleColumn(col.key)
                    }
                }
            }

            Divider()
            HStack {
                Spacer()
                Button("Done") { vm.closeColumnPicker() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(width: 320, height: 440)
    }
}
