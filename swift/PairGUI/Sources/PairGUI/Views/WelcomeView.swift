import SwiftUI

struct WelcomeView: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "tray.full")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("No database open")
                .font(.title2.bold())
            Text("pairtui looks for .pair/pair.db in the current directory and its parents, or you can choose one manually.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 360)

            if let error = vm.dbOpenError {
                Text(error)
                    .foregroundStyle(.red)
                    .font(.caption)
            }

            Button("Choose Database…") {
                if let path = AppViewModel.pickDatabaseFile() {
                    vm.openDatabase(at: path)
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
