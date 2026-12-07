import AppKit
import SwiftUI
import Carbon.HIToolbox
import Testing

/// Pictures of the panel for a person to look at, written to the folder in `SNAPSHOTS`
/// (`TEST_RUNNER_SNAPSHOTS` through xcodebuild). Nothing is compared.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["SNAPSHOTS"] != nil))
struct Snapshots {

    @Test func panel() async throws {
        for scheme in [ColorScheme.light, .dark] {
            let suffix = scheme == .light ? "light" : "dark"
            try await shot("sync-on-\(suffix)", PreviewData.model(), scheme)
            try await shot("sync-off-\(suffix)", PreviewData.model(isSyncOn: false), scheme)
            try await shot("no-apps-\(suffix)", KodoModel(previewOutputs: [PreviewData.speakers, PreviewData.klipsch], apps: [], settings: PreviewData.settings, isSyncOn: true, defaultOutputID: PreviewData.klipsch.id, kodoOutputStatus: .unavailable), scheme)
            try await shot("increase-contrast-\(suffix)", PreviewData.model(), scheme) { AnyView($0.environment(\._colorSchemeContrast, .increased)) }
            try await shot("highlight-\(suffix)", PreviewData.model(), scheme, downs: 1)
            try await shot("highlight-contrast-\(suffix)", PreviewData.model(), scheme, downs: 5) { AnyView($0.environment(\._colorSchemeContrast, .increased)) }
            try await shot("mic-in-use-\(suffix)", micModel(muted: false), scheme)
            try await shot("mic-muted-\(suffix)", micModel(muted: true), scheme)
            try await shot("mic-unmutable-\(suffix)", micModel(muted: true, on: PreviewData.iPhone), scheme)
        }
        try await shot("reduce-transparency", PreviewData.model(), .light, opaque: true) { AnyView($0.environment(\._accessibilityReduceTransparency, true)) }
        try await shot("reduce-motion", PreviewData.model(), .light) { AnyView($0.environment(\._accessibilityReduceMotion, true)) }
    }

    @Test func settings() async throws {
        for scheme in [ColorScheme.light, .dark] {
            let model = PreviewData.model(kodoOutputStatus: .notInstalled, hiddenApps: ["Zoom"])
            model.setMuteShortcut(Shortcut(event: try keyEvent("m", code: UInt16(kVK_ANSI_M), modifiers: [.control, .option])))
            model.priority.learnDevices()
            model.priority.setOn(true, for: .outputs)
            model.priority.setOn(true, for: .inputs)
            model.priority.setNeverUse(true, for: PreviewData.airPodsMax.uid, in: .outputs)
            let host = NSHostingView(rootView: SettingsView(model: model))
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

    /// Writes each menu bar glyph eight times its size, black on white as a template draws.
    @Test func menuBarIcons() throws {
        let folder = try #require(ProcessInfo.processInfo.environment["SNAPSHOTS"])
        for style in [MenuBarIcon.Style.filled, .outlined, .muted] {
            for micMuted in [false, true] {
                let icon = MenuBarIcon.image(style, micMuted: micMuted)
                let bitmap = try #require(NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: 144, pixelsHigh: 144, bitsPerSample: 8, samplesPerPixel: 4,
                    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
                NSColor.white.setFill()
                NSRect(x: 0, y: 0, width: 144, height: 144).fill()
                icon.draw(in: NSRect(x: 0, y: 0, width: 144, height: 144))
                NSGraphicsContext.restoreGraphicsState()
                try bitmap.representation(using: .png, properties: [:])?.write(to: URL(filePath: "\(folder)/icon-\(style)\(micMuted ? "-mic-muted" : "").png"))
            }
        }
    }

    /// The sample panel with Zoom and Discord on the mic, muted or not, on `input`.
    private func micModel(muted: Bool, on input: AudioDevice = PreviewData.macMicrophone) -> KodoModel {
        let model = PreviewData.model()
        model.mixer.update(PreviewData.apps.map { app in
            var app = app
            app.isRecording = app.id == "Zoom" || app.id == "Discord"
            return app
        })
        model.microphone.setMuted(muted)
        model.microphone.choose(input)
        return model
    }

    private func shot(_ name: String, _ model: KodoModel, _ scheme: ColorScheme, opaque: Bool = false, downs: Int = 0, environment: (AnyView) -> AnyView = { $0 }) async throws {
        let fill = opaque ? Color(nsColor: .windowBackgroundColor) : scheme == .light ? Color(white: 0.97, opacity: 0.94) : Color(white: 0.14, opacity: 0.94)
        let root = environment(AnyView(MenuContent(model: model)))
            .frame(width: Design.menuWidth)
            .background(fill, in: .rect(cornerRadius: Design.panelCornerRadius))
            .environment(\.colorScheme, scheme)
        let host = NSHostingView(rootView: PanelView(height: Design.maxPanelHeight) { root })
        let window = Panel()
        window.setContentSize(host.fittingSize)
        window.isOpaque = true
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        window.appearance = NSAppearance(named: scheme == .light ? .aqua : .darkAqua)
        window.backgroundColor = scheme == .light ? NSColor(white: 0.55, alpha: 1) : NSColor(white: 0.08, alpha: 1)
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
