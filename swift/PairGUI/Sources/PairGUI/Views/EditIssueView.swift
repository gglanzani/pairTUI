import SwiftUI

struct EditIssueView: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Edit \(vm.editData.id)")
                    .font(.title3.bold())
                Spacer()
            }
            .padding()

            Form {
                TextField("Title", text: $vm.editData.title)

                Picker("Priority", selection: $vm.editData.priority) {
                    ForEach(priorityOptions, id: \.self) { p in
                        Text(p.uppercased()).tag(p)
                    }
                }
                Picker("Type", selection: $vm.editData.type) {
                    ForEach(typeOptions, id: \.self) { t in
                        Text(t.capitalized).tag(t)
                    }
                }
                TextField("Assignee", text: $vm.editData.assignee)
                TextField("Estimate (minutes)", text: $vm.editData.estimate)
                TextField("Parent", text: $vm.editData.parent)
                TextField("Notes", text: $vm.editData.notes)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Body")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $vm.editData.body)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 180)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(Color.secondary.opacity(0.3))
                        )
                }
            }
            .padding()

            Divider()
            HStack {
                Spacer()
                Button("Cancel") { vm.cancelEdit() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") { vm.saveEdit() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
            .padding()
        }
        .frame(width: 560, height: 640)
    }
}
