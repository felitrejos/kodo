import AppKit
import SwiftUI
import Testing

/// The panel from the keyboard, with real key presses sent to a key window.
@MainActor
@Suite(.timeLimit(.minutes(1)), .serialized)
struct PanelKeyboardTests {
    private let speakers = PreviewData.speakers

    @Test func downThenRightTurnsTheFirstSpeakerUp() async throws {
        let model = PreviewData.model()
        let panel = try await show(model)
        defer { panel.orderOut(nil) }
        try panel.press(.down)
        try panel.press(.right)
        #expect(try abs(#require(model.rooms.volume(for: speakers)) - 0.65) < 0.0001)
    }

    @Test func returnTakesTheHighlightedSpeakersTickOff() async throws {
        let model = PreviewData.model()
        let panel = try await show(model)
        defer { panel.orderOut(nil) }
        try panel.press(.down)
        try panel.press(.return)
        #expect(!model.rooms.isTicked(speakers))
    }

    @Test func returnWithNothingHighlightedDoesNothing() async throws {
        let model = PreviewData.model()
        let panel = try await show(model)
        defer { panel.orderOut(nil) }
        try panel.press(.return)
        #expect(model.rooms.isTicked(speakers))
    }

    @Test func returnOnTheFirstAppMutesIt() async throws {
        let model = PreviewData.model()
        let dia = try #require(model.mixer.visibleApps.first)
        let panel = try await show(model)
        defer { panel.orderOut(nil) }
        for _ in 0..<(model.devices.listedOutputs.count + 2) {
            try panel.press(.down)
        }
        try panel.press(.return)
        #expect(model.mixer.isMuted(dia))
    }

    @Test func theKeysSkipAnAwaySpeakerWhoseTickCannotComeOff() async throws {
        var settings = PreviewData.settings
        settings.ticks = ["airpods"]
        settings.speakerNames = ["airpods": PreviewData.airPods.name]
        let model = KodoModel(previewOutputs: [speakers, PreviewData.klipsch], apps: PreviewData.apps, settings: settings, defaultOutputID: PreviewData.klipsch.id)
        let dia = try #require(model.mixer.visibleApps.first)
        let panel = try await show(model)
        defer { panel.orderOut(nil) }
        for _ in 0..<(model.devices.listedOutputs.count + 1) {
            try panel.press(.down)
        }
        try panel.press(.return)
        #expect(model.mixer.isMuted(dia))
    }

    @Test func escapeCloses() async throws {
        var closed = false
        let panel = try await show(PreviewData.model())
        panel.closes = { closed = true }
        defer { panel.orderOut(nil) }
        try panel.press(.escape)
        #expect(closed)
    }

    /// Shows the panel beside the pointer, never under it, so hover can't move the highlight.
    private func show(_ model: KodoModel) async throws -> Panel {
        let panel = Panel()
        panel.contentView = NSHostingView(rootView: MenuContent(model: model).frame(width: Design.menuWidth))
        panel.setContentSize(CGSize(width: Design.menuWidth, height: 500))
        panel.setFrameOrigin(NSPoint(x: NSEvent.mouseLocation.x + 50, y: NSEvent.mouseLocation.y + 50))
        panel.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(300))
        return panel
    }
}
