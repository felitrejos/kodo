import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct RoomsTests {
    private let speakers = PreviewData.speakers
    private let klipsch = PreviewData.klipsch
    private let airPods = PreviewData.airPods

    @Test func syncPausesWhileEverySpeakerInTheGroupIsAway() {
        let model = KodoModel(previewOutputs: [airPods], apps: [], settings: PreviewData.settings, isSyncOn: true, defaultOutputID: airPods.id)
        #expect(!model.rooms.isSyncOn)
        #expect(model.rooms.isSyncPaused)
    }

    @Test func aNewGroupWithoutANameTakesTheNextFreeOneAndStaysOnWithNoSpeakers() {
        let model = PreviewData.model()
        model.rooms.addGroup(named: "")
        #expect(model.rooms.group.name == "Group 2")
        #expect(model.rooms.group.outputs.isEmpty)
        #expect(model.rooms.isSyncOn)
        model.rooms.addGroup(named: "  ")
        #expect(model.rooms.group.name == "Group 3")
        #expect(model.rooms.groups.count == 4)
    }

    @Test func aNewGroupKeepsTheNameYouGaveIt() {
        let model = PreviewData.model()
        model.rooms.addGroup(named: " Kitchen ")
        #expect(model.rooms.group.name == "Kitchen")
    }

    @Test func renamingTrimsAndIgnoresABlankName() {
        let model = PreviewData.model()
        model.rooms.renameGroup(to: "  Kitchen ")
        #expect(model.rooms.group.name == "Kitchen")
        model.rooms.renameGroup(to: "   ")
        #expect(model.rooms.group.name == "Kitchen")
    }

    @Test func deletingAGroupSwitchesToTheFirstAndKeepsTheLastOne() {
        let model = PreviewData.model()
        model.rooms.selectGroup(model.rooms.groups[1].id)
        model.rooms.deleteGroup()
        #expect(model.rooms.groups.map(\.name) == ["Living Room"])
        #expect(model.rooms.group.name == "Living Room")
        model.rooms.deleteGroup()
        #expect(model.rooms.groups.count == 1)
    }

    @Test func choosingASpeakerWithSyncOnAddsOrRemovesIt() {
        let model = PreviewData.model()
        model.rooms.choose(airPods)
        #expect(model.rooms.isSelected(airPods))
        #expect(model.rooms.activeOutputs == [speakers, klipsch, airPods])
        model.rooms.choose(airPods)
        #expect(!model.rooms.isSelected(airPods))
    }

    @Test func choosingASpeakerWithSyncOffPlaysThroughIt() {
        let model = PreviewData.model(isSyncOn: false)
        model.rooms.choose(airPods)
        #expect(model.rooms.isActive(airPods))
        #expect(!model.rooms.isActive(klipsch))
        #expect(!model.rooms.isSelected(airPods))
    }

    @Test func theLeadIsTheWirelessSpeakerElseTheBuiltInOne() {
        let model = PreviewData.model()
        #expect(model.rooms.leadSpeaker == klipsch)
        model.rooms.choose(klipsch)
        #expect(model.rooms.leadSpeaker == speakers)
    }

    @Test func measurementsTakenWithTodaysLeadLineTheGroupUp() throws {
        var settings = PreviewData.settings
        settings.activeGroup.measuredLeadUID = "klipsch"
        let model = KodoModel(previewOutputs: [speakers, klipsch], apps: [], settings: settings, isSyncOn: true, defaultOutputID: klipsch.id)
        #expect(!model.rooms.needsCalibration)
        #expect(model.rooms.measurement(for: klipsch) != nil)
        #expect(try #require(model.rooms.delay(for: klipsch)) == 0.2685 - 0.2496)
        #expect(model.rooms.delay(for: speakers) == 0)
    }

    @Test func measurementsTakenWithAnotherLeadAreIgnored() {
        let model = PreviewData.model()
        #expect(model.rooms.needsCalibration)
        #expect(model.rooms.measurement(for: klipsch) == nil)
        #expect(model.rooms.delay(for: klipsch) == 0)
    }

    @Test func aSpeakerSliderShowsItsOwnVolume() {
        let model = PreviewData.model()
        #expect(model.rooms.volume(for: klipsch) == 0.6)
        model.rooms.setVolume(0.3, for: klipsch)
        #expect(model.rooms.volume(for: klipsch) == 0.3)
    }

    @Test func aStepMovesASpeakerSliderAndStopsAtTheTop() throws {
        let model = PreviewData.model()
        model.rooms.changeVolume(of: klipsch, by: 0.05)
        #expect(try abs(#require(model.rooms.volume(for: klipsch)) - 0.65) < 0.0001)
        model.rooms.changeVolume(of: klipsch, by: 1)
        #expect(model.rooms.volume(for: klipsch) == 1)
    }

    @Test func withSyncOffOnlyTheMacsOutputHasASlider() {
        let model = PreviewData.model(isSyncOn: false)
        #expect(model.rooms.volume(for: klipsch) == 0.6)
        #expect(model.rooms.volume(for: speakers) == nil)
    }

    @Test func aSpeakerOutsideTheRoomHasNoSliderToMove() {
        let model = PreviewData.model()
        let airPods = PreviewData.airPods
        #expect(model.rooms.volume(for: airPods) == nil)
        model.rooms.changeVolume(of: airPods, by: 0.05)
        #expect(model.devices.hardwareVolumes[airPods.id] == 0.6)
    }

    @Test func aSpeakerWithoutItsOwnVolumeIsSetInKodosMix() {
        let model = PreviewData.model()
        let display = PreviewData.display
        model.devices.show(display)
        model.rooms.choose(display)
        #expect(model.rooms.volume(for: display) == 1)
        #expect(model.devices.kodoGains.isEmpty)
        var changes: [AudioChange] = []
        model.devices.changed = { changes.append($0) }
        model.rooms.setVolume(0.4, for: display)
        #expect(model.devices.kodoGains == [display.uid: 0.4])
        model.rooms.toggleMute(display)
        #expect(model.devices.kodoGains == [display.uid: 0])
        model.rooms.setVolume(0.5, for: display)
        #expect(model.devices.kodoGains == [display.uid: 0.5])
        #expect(changes == [.engines, .mix, .mix, .mix])
    }

    @Test func withSyncOffAMonitorThatIsTheMacsOutputHasKodosVolume() {
        let model = monitorModel(isSyncOn: false)
        let display = PreviewData.display
        var changes: [AudioChange] = []
        model.devices.changed = { changes.append($0) }
        #expect(model.rooms.volume(for: display) == 1)
        model.rooms.setVolume(0.4, for: display)
        model.rooms.setVolume(0.3, for: display)
        #expect(model.devices.kodoGains == [display.uid: 0.3])
        #expect(changes == [.engines, .mix])
        #expect(model.rooms.menuBarStyle == .outlined)
        model.rooms.toggleMute(display)
        #expect(model.rooms.isMuted(display))
        #expect(model.rooms.menuBarStyle == .muted)
    }

    @Test func aMonitorKeepsOneVolumeInEveryRoom() {
        let model = monitorModel(isSyncOn: true)
        let display = PreviewData.display
        model.rooms.choose(display)
        model.rooms.setVolume(0.4, for: display)
        model.rooms.addGroup(named: "Desk")
        model.rooms.choose(display)
        #expect(model.rooms.volume(for: display) == 0.4)
    }

    @Test func theVolumeKeysMoveASpeakerWithoutItsOwnVolumeWithTheRest() throws {
        let model = PreviewData.model()
        let display = PreviewData.display
        model.devices.show(display)
        model.rooms.choose(display)
        model.rooms.setVolume(0.5, for: display)
        model.devices.writeVolume(0.3, to: klipsch)
        model.rooms.followOutputLevel()
        #expect(try abs(#require(model.rooms.volume(for: display)) - 0.25) < 0.0001)
        model.devices.writeMute(true, to: klipsch)
        model.rooms.followOutputLevel()
        #expect(model.rooms.isMuted(display))
    }

    /// The preview speakers with the display shown and playing as the Mac's output.
    private func monitorModel(isSyncOn: Bool) -> KodoModel {
        var settings = PreviewData.settings
        settings.hiddenOutputs = []
        return KodoModel(
            previewOutputs: [speakers, klipsch, PreviewData.display], apps: [], settings: settings, isSyncOn: isSyncOn,
            defaultOutputID: PreviewData.display.id)
    }

    @Test func movingAMutedSpeakersSliderUnmutesIt() {
        let model = PreviewData.model()
        model.rooms.toggleMute(klipsch)
        #expect(model.rooms.isMuted(klipsch))
        model.rooms.setVolume(0.5, for: klipsch)
        #expect(!model.rooms.isMuted(klipsch))
    }

    @Test func theMenuBarIconFollowsSyncAndMute() {
        let model = PreviewData.model()
        #expect(model.rooms.menuBarStyle == .filled)
        model.rooms.toggleMute(speakers)
        model.rooms.toggleMute(klipsch)
        #expect(model.rooms.menuBarStyle == .muted)

        let off = PreviewData.model(isSyncOn: false)
        #expect(off.rooms.menuBarStyle == .outlined)
        off.rooms.toggleMute(klipsch)
        #expect(off.rooms.menuBarStyle == .muted)
    }

    @Test func eachActionTellsTheAudioWhatChanged() {
        let model = PreviewData.model()
        var changes: [AudioChange] = []
        model.rooms.changed = { changes.append($0) }

        model.rooms.choose(airPods)
        #expect(changes == [.engines])
        changes = []
        model.rooms.renameGroup(to: "Kitchen")
        #expect(changes == [.syncState])
        changes = []
        model.rooms.selectGroup(model.rooms.groups[1].id)
        #expect(changes == [.engines, .syncState])
        changes = []
        model.rooms.addGroup(named: "")
        #expect(changes == [.engines, .syncState])
        changes = []
        model.rooms.deleteGroup()
        #expect(changes == [.engines, .syncState])
        changes = []
        model.rooms.setSyncOn(false)
        #expect(changes == [.engines, .syncState])
    }

    @Test func syncThatCannotStartTurnsOffAndSaysWhy() {
        let model = PreviewData.model()
        var changes: [AudioChange] = []
        model.rooms.changed = { changes.append($0) }
        model.rooms.stopSync(because: "No engine.")
        #expect(!model.rooms.isSyncEnabled)
        #expect(model.problems.current == "No engine.")
        #expect(changes == [.syncState])
    }

    @Test func anAlignmentReplacesMeasurementsFromAnotherLead() {
        let model = model(measuredWith: "speakers")
        var changes: [AudioChange] = []
        model.rooms.changed = { changes.append($0) }
        model.rooms.addDrifts(["speakers": 0.001])
        let fresh = ["speakers": Measurement(latency: 0.27, spread: 0), "klipsch": Measurement(latency: 0.25, spread: 0)]
        model.rooms.recordCalibration(CalibrationOutcome(measurements: fresh), leadUID: "klipsch")
        #expect(model.rooms.group.measurements == fresh)
        #expect(model.rooms.group.measuredLeadUID == "klipsch")
        #expect(model.rooms.group.drifts.isEmpty)
        #expect(changes == [.mix, .mix])
    }

    @Test func anAlignmentWithTheSameLeadKeepsOtherSpeakersButDropsUnsteadyOnes() {
        let model = model(measuredWith: "klipsch")
        let klipschNow = Measurement(latency: 0.25, spread: 0)
        model.rooms.recordCalibration(CalibrationOutcome(measurements: ["klipsch": klipschNow], unsteady: ["speakers"]), leadUID: "klipsch")
        #expect(model.rooms.group.measurements == ["klipsch": klipschNow, "airpodsmax": Self.oldMeasurement])
    }

    private static let oldMeasurement = Measurement(latency: 0.3, spread: 0)

    /// The preview group, measured with `lead`, with an extra old measurement for a speaker
    /// that isn't in it any more.
    private func model(measuredWith lead: String) -> KodoModel {
        var settings = PreviewData.settings
        settings.activeGroup.measuredLeadUID = lead
        settings.activeGroup.measurements["airpodsmax"] = Self.oldMeasurement
        return KodoModel(previewOutputs: [speakers, klipsch], apps: [], settings: settings, isSyncOn: true, defaultOutputID: klipsch.id)
    }

    @Test func everyDriftKeepInSyncHearsAddsUp() {
        let model = PreviewData.model()
        model.rooms.addDrifts(["klipsch": 0.001])
        model.rooms.addDrifts(["klipsch": 0.002])
        #expect(model.rooms.delay(for: klipsch) == 0.001 + 0.002)
    }
}
