import AppKit
import SwiftUI
import Testing

/// Pictures of the panel for a person to look at, written to the folder in `SNAPSHOTS`
/// (`TEST_RUNNER_SNAPSHOTS` through xcodebuild), in the default blue accent whatever this
/// Mac's is. Nothing is compared. `menu-sync-*` and
/// `menu-output-*` are the README's, in `assets/screenshots`.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["SNAPSHOTS"] != nil))
struct Snapshots {

    @Test func panel() async throws {
        for scheme in [ColorScheme.light, .dark] {
            let suffix = scheme == .light ? "light" : "dark"
            try await shot("menu-sync-\(suffix)", PreviewData.model(), scheme)
            try await shot("menu-output-\(suffix)", PreviewData.model(ticks: ["klipsch"]), scheme)
            try await shot("no-apps-\(suffix)", KodoModel(previewOutputs: [PreviewData.speakers, PreviewData.klipsch], apps: [], settings: PreviewData.settings, defaultOutputID: PreviewData.klipsch.id, kodoOutputStatus: .unavailable), scheme)
            try await shot("increase-contrast-\(suffix)", PreviewData.model(), scheme) { AnyView($0.environment(\._colorSchemeContrast, .increased)) }
            try await shot("highlight-\(suffix)", PreviewData.model(), scheme, downs: 1)
            try await shot("highlight-contrast-\(suffix)", PreviewData.model(), scheme, downs: 5) { AnyView($0.environment(\._colorSchemeContrast, .increased)) }
            var away = PreviewData.settings
            away.ticks = ["klipsch", "airpods"]
            away.speakerNames = ["airpods": PreviewData.airPods.name]
            try await shot("away-\(suffix)", KodoModel(previewOutputs: [PreviewData.speakers, PreviewData.klipsch], apps: PreviewData.apps, settings: away, defaultOutputID: PreviewData.klipsch.id), scheme)
        }
        let speakerProblem = PreviewData.model()
        speakerProblem.problems.show("Couldn't play here.", about: .speaker(uid: PreviewData.airPods.uid))
        try await shot("problem-speaker", speakerProblem, .light)
        let microphoneProblem = PreviewData.model()
        microphoneProblem.problems.show("Kodo needs the microphone to align your speakers.", about: .align, fix: .openMicrophoneSettings)
        try await shot("problem-microphone", microphoneProblem, .light)
        try await shot("reduce-transparency", PreviewData.model(), .light, opaque: true) { AnyView($0.environment(\._accessibilityReduceTransparency, true)) }
        try await shot("reduce-motion", PreviewData.model(), .light) { AnyView($0.environment(\._accessibilityReduceMotion, true)) }
    }

    @Test func settings() async throws {
        for scheme in [ColorScheme.light, .dark] {
            let host = NSHostingView(rootView: SettingsView(model: PreviewData.model(kodoOutputStatus: .notInstalled, hiddenApps: ["Zoom"])))
            let window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: scheme == .light ? .aqua : .darkAqua)
            window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
            window.contentView = host
            window.setContentSize(host.fittingSize)
            window.orderFrontRegardless()
            try await Task.sleep(for: .milliseconds(900))
            try capture(window, as: "settings-\(scheme == .light ? "light" : "dark")")
            window.orderOut(nil)
        }
    }

    private func shot(_ name: String, _ model: KodoModel, _ scheme: ColorScheme, opaque: Bool = false, downs: Int = 0, environment: (AnyView) -> AnyView = { $0 }) async throws {
        let fill = opaque ? Color(nsColor: .windowBackgroundColor) : scheme == .light ? Color(white: 0.97, opacity: 0.94) : Color(white: 0.14, opacity: 0.94)
        let root = environment(AnyView(MenuContent(model: model)))
            .frame(width: Design.menuWidth)
            .background(fill, in: .rect(cornerRadius: Design.panelCornerRadius))
            .environment(\.colorScheme, scheme)
            .tint(.blue)
        let host = NSHostingView(rootView: PanelView(height: Design.maxPanelHeight) { root })
        let window = Panel()
        window.setContentSize(host.fittingSize)
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        window.appearance = NSAppearance(named: scheme == .light ? .aqua : .darkAqua)
        window.contentView = host
        window.orderFrontRegardless()
        window.makeKey()
        try await Task.sleep(for: .milliseconds(900))
        window.setContentSize(host.fittingSize)
        for _ in 0..<downs {
            try window.press(.down)
        }
        try await Task.sleep(for: .milliseconds(300))
        try capture(window, as: name)
        window.orderOut(nil)
    }

    private func capture(_ window: NSWindow, as name: String) throws {
        let folder = try #require(ProcessInfo.processInfo.environment["SNAPSHOTS"])
        let capture = try Process.run(URL(filePath: "/usr/sbin/screencapture"), arguments: ["-o", "-x", "-l", "\(window.windowNumber)", "\(folder)/\(name).png"])
        capture.waitUntilExit()
        #expect(capture.terminationStatus == 0, "screencapture needs Screen Recording for the test runner")
    }
}
