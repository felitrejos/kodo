import AppKit
import Carbon.HIToolbox
import SwiftUI

/// A button that shows a shortcut, and takes the next combination typed in its window as the
/// new one. Escape stops recording, Delete clears the shortcut, and so does leaving the window.
struct ShortcutRecorder: View {
    @Binding var shortcut: Shortcut?
    @Binding var isRecording: Bool

    @State private var monitor: Any?
    @State private var resignObserver: NSObjectProtocol?
    @State private var refused = false

    var body: some View {
        HStack {
            if refused {
                Text("Hold ⌘ or ⌃ and one more key")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            }
            Button(title) {
                if isRecording {
                    stop()
                } else {
                    record()
                }
            }
        }
        .onDisappear(perform: stop)
    }

    private var title: String {
        if isRecording {
            return "Type Shortcut…"
        }
        return shortcut?.description ?? "Record Shortcut"
    }

    private func record() {
        guard let window = NSApp.keyWindow else {
            return
        }
        refused = false
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window === window else {
                return event
            }
            take(event)
            return nil
        }
        resignObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { _ in
            MainActor.assumeIsolated(stop)
        }
    }

    private func take(_ event: NSEvent) {
        switch Int(event.keyCode) {
        case kVK_Escape:
            stop()
        case kVK_Delete, kVK_ForwardDelete:
            shortcut = nil
            stop()
        default:
            guard let typed = Shortcut(event: event) else {
                refused = true
                return
            }
            shortcut = typed
            stop()
        }
    }

    private func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
        }
        monitor = nil
        resignObserver = nil
        refused = false
        isRecording = false
    }
}
