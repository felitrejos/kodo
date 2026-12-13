import AppKit
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct IconMenuTests {
    @Test func theMenuListsItsItemsInOrder() {
        let titles = items(of: IconMenu(model: PreviewData.model(kodoOutputStatus: .installed))).map(\.title)
        #expect(titles == ["Open at Login", "Show Hidden", "", "Remove Kodo from Sound Menu…", "", "Quit Kodo"])
    }

    @Test func theSoundMenuItemsFollowTheDriver() {
        let soundMenuItems = { (status: KodoOutput.Status) in
            self.items(of: IconMenu(model: PreviewData.model(kodoOutputStatus: status))).map(\.title).filter { $0.contains("Sound Menu") }
        }
        #expect(soundMenuItems(.notInstalled) == ["Add Kodo to Sound Menu…"])
        #expect(soundMenuItems(.outdated) == ["Update Kodo in Sound Menu…", "Remove Kodo from Sound Menu…"])
        #expect(soundMenuItems(.installed) == ["Remove Kodo from Sound Menu…"])
        #expect(soundMenuItems(.unavailable).isEmpty)
    }

    @Test func showHiddenBringsBackAHiddenSpeakerOrApp() throws {
        let model = PreviewData.model(hiddenApps: ["Dia"])
        let iconMenu = IconMenu(model: model)
        let hidden = try #require(items(of: iconMenu).first { $0.title == "Show Hidden" }?.submenu)
        #expect(hidden.items.map(\.title) == ["LG UltraFine", "Dia"])
        for item in hidden.items {
            NSApplication.shared.sendAction(try #require(item.action), to: item.target, from: item)
        }
        #expect(model.devices.hiddenOutputs.isEmpty)
        #expect(model.mixer.hiddenApps.isEmpty)
    }

    @Test func showHiddenIsLeftOutWhileNothingIsHidden() {
        let model = KodoModel(previewOutputs: [PreviewData.speakers], apps: [], settings: KodoSettings(), defaultOutputID: PreviewData.speakers.id)
        #expect(!items(of: IconMenu(model: model)).contains { $0.title == "Show Hidden" })
    }

    @Test func theSoundMenuItemsWaitWhileAChangeIsUnderWay() async throws {
        let model = PreviewData.model(kodoOutputStatus: .outdated)
        let iconMenu = IconMenu(model: model)
        let soundMenuItems = items(of: iconMenu).filter { $0.title.contains("Sound Menu") }
        #expect(soundMenuItems.count == 2)
        #expect(soundMenuItems.allSatisfy(iconMenu.validateMenuItem))
        model.soundMenu.run {
            try await Task.sleep(for: .milliseconds(200))
            throw CancellationError()
        }
        #expect(!soundMenuItems.contains(where: iconMenu.validateMenuItem))
        while model.soundMenu.isInstalling {
            await Task.yield()
        }
        #expect(soundMenuItems.allSatisfy(iconMenu.validateMenuItem))
    }

    private func items(of iconMenu: IconMenu) -> [NSMenuItem] {
        iconMenu.menuNeedsUpdate(iconMenu.menu)
        return iconMenu.menu.items
    }
}
