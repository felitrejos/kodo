import KodoCore
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ScenesTests {
    private let airPods = PreviewData.airPods
    private let macMicrophone = PreviewData.macMicrophone

    private func app(_ name: String, in model: KodoModel) throws -> AudioApp {
        try #require(model.mixer.apps.first { $0.name == name })
    }

    /// The sample model on the AirPods mic, muted, saved as a scene.
    private func savedScene() throws -> (KodoModel, SavedScene) {
        let model = PreviewData.model()
        model.microphone.choose(airPods)
        model.microphone.setMuted(true)
        model.scenes.save(named: "Work")
        return (model, try #require(model.scenes.scenes.first))
    }

    @Test func applyingASceneBringsBackTheRoomTheAppsAndTheMic() throws {
        let (model, work) = try savedScene()
        let livingRoom = model.rooms.group.id
        model.rooms.selectGroup(try #require(model.rooms.groups.last).id)
        model.rooms.setSyncOn(false)
        model.mixer.setSliderValue(1, for: try app("Dia", in: model))
        model.mixer.toggleMute(try app("Discord", in: model))
        model.mixer.setRoute(nil, for: try app("Zoom", in: model))
        model.microphone.choose(macMicrophone)
        model.microphone.setMuted(false)

        model.scenes.apply(work.id)

        #expect(model.rooms.group.id == livingRoom)
        #expect(model.rooms.isSyncEnabled)
        #expect(model.mixer.volume(for: try app("Dia", in: model)) == 0.45)
        #expect(model.mixer.isMuted(try app("Discord", in: model)))
        #expect(model.mixer.route(for: try app("Zoom", in: model)) == airPods)
        #expect(model.devices.defaultInputID == airPods.id)
        #expect(model.devices.inputMutes[airPods.id] == true)
    }

    @Test func anAppTheSceneDidNotSaveKeepsItsVolume() throws {
        let (model, work) = try savedScene()
        let radio = PreviewData.app("Radio", at: "/Applications/Radio.app", processes: [106], playing: true)
        model.mixer.update(PreviewData.apps + [radio])
        model.mixer.setSliderValue(0.3, for: radio)
        let volume = model.mixer.volume(for: radio)

        model.scenes.apply(work.id)

        #expect(model.mixer.volume(for: radio) == volume)
    }

    @Test func anAppSavedAtFullVolumeGoesBackToBeingLeftAlone() throws {
        let model = PreviewData.model()
        let music = try app("Music", in: model)
        model.mixer.setSliderValue(VolumeScale.fullPosition, for: music)
        model.scenes.save(named: "Plain")
        let plain = try #require(model.scenes.scenes.first)
        model.mixer.setSliderValue(0.2, for: music)

        model.scenes.apply(plain.id)

        #expect(model.mixer.volume(for: music) == 1)
        #expect(!model.mixer.adjustedApps.contains(music))
    }

    @Test func aSceneWhoseGroupIsGoneStillSetsTheAppsAndTheMic() throws {
        let model = PreviewData.model()
        model.rooms.selectGroup(try #require(model.rooms.groups.last).id)
        model.microphone.setMuted(true)
        model.scenes.save(named: "Desk")
        let desk = try #require(model.scenes.scenes.first)
        model.rooms.deleteGroup()
        model.mixer.toggleMute(try app("Discord", in: model))
        model.microphone.setMuted(false)

        model.scenes.apply(desk.id)

        #expect(model.rooms.group.id == model.rooms.groups[0].id)
        #expect(model.mixer.isMuted(try app("Discord", in: model)))
        #expect(model.microphone.isMuted)
    }

    @Test func aMicThatIsAwayIsSkippedButTheMuteStillApplies() throws {
        var settings = PreviewData.settings
        let scene = SavedScene(name: "Calls", groupID: settings.activeGroupID, syncOn: false, apps: [:], inputUID: airPods.uid, micMuted: true)
        settings.scenes = [scene]
        let model = KodoModel(
            previewOutputs: [PreviewData.speakers], inputs: [macMicrophone], mutableInputs: [macMicrophone.id],
            apps: [], settings: settings, isSyncOn: false, defaultOutputID: PreviewData.speakers.id, defaultInputID: macMicrophone.id)

        model.scenes.apply(scene.id)

        #expect(model.devices.defaultInputID == macMicrophone.id)
        #expect(model.microphone.isMuted)
        #expect(model.devices.inputMutes[macMicrophone.id] == true)
    }

    @Test func anAppHiddenSinceIsLeftAlone() throws {
        let (model, work) = try savedScene()
        let zoom = try app("Zoom", in: model)
        model.mixer.hide(zoom)

        model.scenes.apply(work.id)

        #expect(!model.mixer.adjustedApps.contains(zoom))
    }

    @Test func aBlankNameBecomesTheNextFreeSceneNumber() {
        let model = PreviewData.model()
        model.scenes.save(named: "  ")
        model.scenes.save(named: "")
        #expect(model.scenes.scenes.map(\.name) == ["Scene 1", "Scene 2"])
    }
}
