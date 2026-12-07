import AppKit
import Carbon.HIToolbox
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct IconMenuTests {
    @Test func groupsAreListedWithTheCurrentOneChecked() {
        let model = PreviewData.model()
        let groups = items(of: IconMenu(model: model), under: "Groups")
        #expect(groups.prefix(model.rooms.groups.count).map(\.title) == model.rooms.groups.map(\.name))
        #expect(groups.filter { $0.state == .on }.map(\.title) == [model.rooms.group.name])
    }

    @Test func choosingAGroupSwitchesToIt() throws {
        let model = PreviewData.model()
        let iconMenu = IconMenu(model: model)
        let other = try #require(model.rooms.groups.last)
        choose(try #require(items(of: iconMenu, under: "Groups").first { $0.title == other.name }))
        #expect(model.rooms.group.id == other.id)
    }

    @Test func aGroupCanBeDeletedUntilItIsTheLastOne() throws {
        let model = PreviewData.model()
        let iconMenu = IconMenu(model: model)
        let delete = { try #require(self.items(of: iconMenu, under: "Groups").first { $0.title.hasPrefix("Delete") }) }
        #expect(iconMenu.validateMenuItem(try delete()))
        while model.rooms.groups.count > 1 {
            model.rooms.deleteGroup()
        }
        #expect(!iconMenu.validateMenuItem(try delete()))
    }

    @Test func choosingASceneAppliesIt() throws {
        let model = PreviewData.model()
        model.scenes.save(named: "Work")
        let discord = try #require(model.mixer.apps.first { $0.name == "Discord" })
        model.mixer.toggleMute(discord)
        let iconMenu = IconMenu(model: model)
        choose(try #require(items(of: iconMenu, under: "Scenes").first { $0.title == "Work" }))
        #expect(model.mixer.isMuted(discord))
    }

    @Test func scenesCanBeDeletedOnceThereAreAny() throws {
        let model = PreviewData.model()
        let iconMenu = IconMenu(model: model)
        #expect(items(of: iconMenu, under: "Scenes").map(\.title) == ["Save Current Setup…"])
        model.scenes.save(named: "Work")
        let delete = try #require(items(of: iconMenu, under: "Scenes").first { $0.title == "Delete" }?.submenu)
        choose(try #require(delete.items.first { $0.title == "Work" }))
        #expect(model.scenes.scenes.isEmpty)
    }

    @Test func theSyncItemTurnsSyncOffAndBackOn() throws {
        let model = PreviewData.model(isSyncOn: true)
        let iconMenu = IconMenu(model: model)
        choose(try #require(items(of: iconMenu).first { $0.title == "Turn Sync Off" }))
        #expect(!model.rooms.isSyncEnabled)
        choose(try #require(items(of: iconMenu).first { $0.title == "Turn Sync On" }))
        #expect(model.rooms.isSyncEnabled)
    }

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

    @Test func theMicItemMutesAndUnmutesTheMic() throws {
        let model = PreviewData.model()
        let iconMenu = IconMenu(model: model)
        choose(try #require(items(of: iconMenu).first { $0.title == "Mute Microphone" }))
        #expect(model.microphone.isMuted)
        choose(try #require(items(of: iconMenu).first { $0.title == "Unmute Microphone" }))
        #expect(!model.microphone.isMuted)
    }

    @Test func theMicItemIsOffForAMicWithNoMuteSwitch() throws {
        let model = PreviewData.model()
        let iconMenu = IconMenu(model: model)
        let mute = { try #require(self.items(of: iconMenu).first { $0.title == "Mute Microphone" }) }
        #expect(iconMenu.validateMenuItem(try mute()))
        model.microphone.choose(PreviewData.iPhone)
        #expect(!iconMenu.validateMenuItem(try mute()))
    }

    @Test func theMicItemShowsTheMuteShortcut() throws {
        let model = PreviewData.model()
        model.setMuteShortcut(Shortcut(event: try keyEvent("m", code: UInt16(kVK_ANSI_M), modifiers: [.control, .option])))
        let mute = try #require(items(of: IconMenu(model: model)).first { $0.title == "Mute Microphone" })
        #expect(mute.keyEquivalent == "m")
        #expect(mute.keyEquivalentModifierMask == [.control, .option])
    }

    @Test func aMuteAskedForOnAMicWithNoMuteSwitchCanEnd() throws {
        let model = PreviewData.model()
        let iconMenu = IconMenu(model: model)
        model.microphone.toggleMute()
        model.microphone.choose(PreviewData.iPhone)
        #expect(iconMenu.validateMenuItem(try #require(items(of: iconMenu).first { $0.title == "Unmute Microphone" })))
    }

    @Test func aMacWithNoMicHasNoMicItem() {
        let model = KodoModel(previewOutputs: [PreviewData.speakers], apps: [], settings: KodoSettings(), isSyncOn: false, defaultOutputID: PreviewData.speakers.id)
        #expect(!items(of: IconMenu(model: model)).contains { $0.title.contains("Microphone") })
    }

    private func items(of iconMenu: IconMenu, under title: String? = nil) -> [NSMenuItem] {
        iconMenu.menuNeedsUpdate(iconMenu.menu)
        guard let title else {
            return iconMenu.menu.items
        }
        return iconMenu.menu.items.first { $0.title == title }?.submenu?.items ?? []
    }

    private func choose(_ item: NSMenuItem) {
        _ = (item.target as? NSObject)?.perform(item.action, with: item)
    }
}
