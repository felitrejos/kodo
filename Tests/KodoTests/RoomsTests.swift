import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct RoomsTests {
    private let speakers = PreviewData.speakers
    private let klipsch = PreviewData.klipsch
    private let airPods = PreviewData.airPods

    @Test func syncPausesWhileEverySpeakerInTheGroupIsAway() {
        let model = KodoModel(previewOutputs: [airPods], apps: [], settings: PreviewData.settings, isSyncOn: true, defaultOutputID: airPods.id)
        #expect(!model.isSyncOn)
        #expect(model.isSyncPaused)
    }

    @Test func aNewGroupTakesTheNextFreeNameAndStaysOnWithNoSpeakers() {
        let model = PreviewData.model()
        model.addGroup()
        #expect(model.group.name == "Group 2")
        #expect(model.group.outputs.isEmpty)
        #expect(model.isSyncOn)
        model.addGroup()
        #expect(model.group.name == "Group 3")
        #expect(model.groups.count == 4)
    }

    @Test func renamingTrimsAndIgnoresABlankName() {
        let model = PreviewData.model()
        model.renameGroup(to: "  Kitchen ")
        #expect(model.group.name == "Kitchen")
        model.renameGroup(to: "   ")
        #expect(model.group.name == "Kitchen")
    }

    @Test func deletingAGroupSwitchesToTheFirstAndKeepsTheLastOne() {
        let model = PreviewData.model()
        model.selectGroup(model.groups[1].id)
        model.deleteGroup()
        #expect(model.groups.map(\.name) == ["Living Room"])
        #expect(model.group.name == "Living Room")
        model.deleteGroup()
        #expect(model.groups.count == 1)
    }

    @Test func choosingASpeakerWithSyncOnAddsOrRemovesIt() {
        let model = PreviewData.model()
        model.choose(airPods)
        #expect(model.isSelected(airPods))
        #expect(model.activeOutputs == [speakers, klipsch, airPods])
        model.choose(airPods)
        #expect(!model.isSelected(airPods))
    }

    @Test func choosingASpeakerWithSyncOffPlaysThroughIt() {
        let model = PreviewData.model(isSyncOn: false)
        model.choose(airPods)
        #expect(model.isActive(airPods))
        #expect(!model.isActive(klipsch))
        #expect(!model.isSelected(airPods))
    }

    @Test func aHiddenSpeakerLeavesTheListAndTheGroup() {
        let model = PreviewData.model()
        model.devices.setHidden(true, for: klipsch)
        #expect(model.activeOutputs == [speakers])
        #expect(!model.devices.listedOutputs.contains(klipsch))
        #expect(!model.devices.routableOutputs.contains(klipsch))
        model.devices.showsHiddenOutputs = true
        #expect(model.devices.listedOutputs.contains(klipsch))
    }

    @Test func showingHiddenSpeakersEndsWhenNoneAreLeft() {
        let model = PreviewData.model()
        model.devices.showsHiddenOutputs = true
        model.devices.setHidden(false, for: PreviewData.display)
        #expect(model.devices.hiddenOutputCount == 0)
        #expect(!model.devices.showsHiddenOutputs)
    }

    @Test func theLeadIsTheWirelessSpeakerElseTheBuiltInOne() {
        let model = PreviewData.model()
        #expect(model.leadSpeaker == klipsch)
        model.choose(klipsch)
        #expect(model.leadSpeaker == speakers)
    }

    @Test func measurementsTakenWithTodaysLeadLineTheGroupUp() throws {
        var settings = PreviewData.settings
        settings.activeGroup.measuredLeadUID = "klipsch"
        let model = KodoModel(previewOutputs: [speakers, klipsch], apps: [], settings: settings, isSyncOn: true, defaultOutputID: klipsch.id)
        #expect(!model.needsCalibration)
        #expect(model.measurement(for: klipsch) != nil)
        #expect(try #require(model.delay(for: klipsch)) == 0.2685 - 0.2496)
        #expect(model.delay(for: speakers) == 0)
    }

    @Test func measurementsTakenWithAnotherLeadAreIgnored() {
        let model = PreviewData.model()
        #expect(model.needsCalibration)
        #expect(model.measurement(for: klipsch) == nil)
        #expect(model.delay(for: klipsch) == 0)
    }

    @Test func aNudgeDelaysTheSpeakerAndClearsWhenItReturnsToZero() {
        let model = PreviewData.model()
        model.nudge(klipsch, by: 0.002)
        #expect(model.trim(for: klipsch) == 0.002)
        #expect(model.delay(for: klipsch) == 0.002)
        model.nudge(klipsch, by: -0.002)
        #expect(model.group.trims[klipsch.uid] == nil)
    }

    @Test func aSpeakerSliderShowsItsOwnVolume() {
        let model = PreviewData.model()
        #expect(model.volume(for: klipsch) == 0.6)
        model.setVolume(0.3, for: klipsch)
        #expect(model.volume(for: klipsch) == 0.3)
    }

    @Test func withSyncOffOnlyTheMacsOutputHasASlider() {
        let model = PreviewData.model(isSyncOn: false)
        #expect(model.volume(for: klipsch) == 0.6)
        #expect(model.volume(for: speakers) == nil)
    }

    @Test func movingAMutedSpeakersSliderUnmutesIt() {
        let model = PreviewData.model()
        model.toggleMute(klipsch)
        #expect(model.isMuted(klipsch))
        model.setVolume(0.5, for: klipsch)
        #expect(!model.isMuted(klipsch))
    }

    @Test func theMenuBarIconFollowsSyncAndMute() {
        let model = PreviewData.model()
        #expect(model.menuBarStyle == .filled)
        model.toggleMute(speakers)
        model.toggleMute(klipsch)
        #expect(model.menuBarStyle == .muted)

        let off = PreviewData.model(isSyncOn: false)
        #expect(off.menuBarStyle == .outlined)
        off.toggleMute(klipsch)
        #expect(off.menuBarStyle == .muted)
    }
}
