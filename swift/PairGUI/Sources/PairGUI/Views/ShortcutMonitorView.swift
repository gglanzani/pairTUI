import AppKit
import SwiftUI

/// Installs a local key-down monitor so the TUI's single-letter shortcuts
/// (c/x, u, e, a, /, f, p, t, s, S, d, C, r, T, ?/h, j/k, esc) work in the GUI too.
/// Ignored while the user is typing in a text field or a sheet is open, and
/// only fires when no modifier keys are held (Cmd-based shortcuts stay on
/// the app's menu commands).
struct ShortcutMonitorView: NSViewRepresentable {
    var vm: AppViewModel

    func makeNSView(context: Context) -> NSView {
        context.coordinator.install(vm: vm)
        let view = NSView()
        // SwiftUI hands initial first-responder status to the first text field
        // in the window (the search box), which swallowed every single-letter
        // shortcut until the user clicked elsewhere. Start with no focused
        // field so j/k and friends work immediately.
        DispatchQueue.main.async {
            view.window?.makeFirstResponder(nil)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.vm = vm
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor
    final class Coordinator {
        weak var vm: AppViewModel?
        private var monitor: Any?

        func install(vm: AppViewModel) {
            self.vm = vm
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else { return event }
                return MainActor.assumeIsolated {
                    if self.isTypingInTextField {
                        // Escape still needs to get out of the search field.
                        if event.keyCode == 53, self.resignTextField() { return nil }
                        return event
                    }
                    if self.handle(event) { return nil }
                    return event
                }
            }
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }

        private var isTypingInTextField: Bool {
            NSApp.keyWindow?.firstResponder is NSTextView
        }

        /// Escape in the search field: clear it and hand focus back to the
        /// list so single-letter shortcuts resume working.
        private func resignTextField() -> Bool {
            guard let vm, !vm.isEditing, !vm.showColumnPicker else { return false }
            vm.clearSearchIfNeeded()
            NSApp.keyWindow?.makeFirstResponder(nil)
            return true
        }

        private func handle(_ event: NSEvent) -> Bool {
            guard let vm else { return false }
            guard event.modifierFlags.intersection([.command, .control, .option]).isEmpty else {
                return false
            }
            guard vm.dbLoaded, !vm.isEditing, !vm.showColumnPicker else { return false }
            guard let chars = event.charactersIgnoringModifiers, chars.count == 1 else { return false }

            switch chars {
            case "c", "x":
                vm.toggleSelected()
            case "u":
                vm.undoLastToggle()
            case "e", "a":
                vm.openEditForSelected()
            case "/":
                vm.focusSearch()
            case "f":
                vm.cycleStatusFilter()
            case "p":
                vm.cyclePriorityFilter()
            case "t":
                vm.cycleTypeFilter()
            case "s":
                vm.cycleSort()
            case "S":
                vm.toggleSortDirection()
            case "j":
                vm.moveSelection(by: 1)
            case "k":
                vm.moveSelection(by: -1)
            case "d":
                vm.showPreview.toggle()
            case "C":
                vm.showColumnPicker = true
            case "r":
                vm.refresh()
            case "T":
                vm.sendSelectedToThings()
            case "?", "h":
                vm.showShortcutHelp()
            case "\u{1b}":
                vm.clearSearchIfNeeded()
            default:
                return false
            }
            return true
        }
    }
}
