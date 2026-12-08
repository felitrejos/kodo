import AppKit
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct IconMenuTests {
    @Test func theSoundMenuItemShowsUntilKodoIsInIt() {
        let soundMenuItems = { (status: KodoOutput.Status) in
            self.items(of: IconMenu(model: PreviewData.model(kodoOutputStatus: status))).map(\.title).filter { $0.contains("Sound Menu") }
        }
        #expect(soundMenuItems(.notInstalled) == ["Add Kodo to Sound Menu…"])
        #expect(soundMenuItems(.outdated) == ["Update Kodo in Sound Menu…"])
        #expect(soundMenuItems(.installed).isEmpty)
        #expect(soundMenuItems(.unavailable).isEmpty)
    }

    @Test func theSoundMenuItemWaitsWhileAChangeIsUnderWay() async throws {
        let model = PreviewData.model(kodoOutputStatus: .notInstalled)
        let iconMenu = IconMenu(model: model)
        let add = try #require(items(of: iconMenu).first { $0.title == "Add Kodo to Sound Menu…" })
        #expect(iconMenu.validateMenuItem(add))
        model.soundMenu.run {
            try await Task.sleep(for: .milliseconds(200))
            throw CancellationError()
        }
        #expect(!iconMenu.validateMenuItem(add))
        while model.soundMenu.isInstalling {
            await Task.yield()
        }
        #expect(iconMenu.validateMenuItem(add))
    }

    private func items(of iconMenu: IconMenu) -> [NSMenuItem] {
        iconMenu.menuNeedsUpdate(iconMenu.menu)
        return iconMenu.menu.items
    }
}
