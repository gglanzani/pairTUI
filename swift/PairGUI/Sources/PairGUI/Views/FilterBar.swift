import SwiftUI

struct FilterBar: View {
    @EnvironmentObject var vm: AppViewModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        HStack(spacing: 16) {
            Picker("Status", selection: $vm.filters.status) {
                Text("Open").tag("open")
                Text("Closed").tag("closed")
                Text("All").tag("")
            }
            .pickerStyle(.segmented)
            .frame(width: 220)
            .onChange(of: vm.filters.status) { _ in vm.refresh() }

            Picker("Priority", selection: $vm.filters.priority) {
                Text("All priorities").tag("")
                ForEach(priorityOptions, id: \.self) { p in
                    Text(p.uppercased()).tag(p)
                }
            }
            .frame(width: 150)
            .onChange(of: vm.filters.priority) { _ in vm.refresh() }

            Picker("Type", selection: $vm.filters.type) {
                Text("All types").tag("")
                ForEach(typeOptions, id: \.self) { t in
                    Text(t.capitalized).tag(t)
                }
            }
            .frame(width: 160)
            .onChange(of: vm.filters.type) { _ in vm.refresh() }

            Spacer()

            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search", text: $vm.filters.search)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
                    .focused($searchFocused)
                    .onSubmit { vm.refresh() }
                    .onChange(of: vm.focusSearchToken) { _ in searchFocused = true }
                if !vm.filters.search.isEmpty {
                    Button {
                        vm.filters.search = ""
                        vm.refresh()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
