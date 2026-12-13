import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct RoomsTests {
    private let speakers = PreviewData.speakers
    private let klipsch = PreviewData.klipsch
    private let airPods = PreviewData.airPods

    @Test func clickingASpeakerTicksItAndTwoTicksPlayTogether() {
        let model = PreviewData.model(ticks: ["speakers"])
        #expect(!model.rooms.playsTogether)
        model.rooms.toggle(klipsch)
        #expect(model.rooms.playsTogether)
        #expect(model.devices.defaultOutputID == klipsch.id, "Without Kodo in the Sound menu, the Mac plays through the lead")
        model.rooms.toggle(speakers)
        model.rooms.toggle(airPods)
        #expect(model.rooms.activeOutputs == [klipsch, airPods])
        model.rooms.toggle(klipsch)
        #expect(!model.rooms.playsTogether)
        #expect(model.rooms.activeOutputs == [airPods])
        #expect(model.devices.defaultOutputID == airPods.id)
    }

    @Test func theLastTickCannotComeOff() {
        let model = PreviewData.model(ticks: ["klipsch"])
        model.rooms.toggle(klipsch)
        #expect(model.rooms.isTicked(klipsch))
    }

    @Test func aTickOnASpeakerThatIsAwayOrHiddenDoesNotKeepTheLastOneOn() {
        for other in ["gone", PreviewData.display.uid] {
            let model = PreviewData.model(ticks: ["klipsch", other])
            model.rooms.toggle(klipsch)
            #expect(model.rooms.activeOutputs == [klipsch])
        }
    }

    @Test func playOnlyHereLeavesJustThatSpeaker() {
        let model = PreviewData.model()
        model.rooms.playOnly(airPods)
        #expect(model.rooms.activeOutputs == [airPods])
        #expect(!model.rooms.playsTogether)
        #expect(model.devices.defaultOutputID == airPods.id)
    }

    @Test func aHiddenSpeakersTickWaitsUntilYouShowIt() {
        let model = PreviewData.model(kodoOutputStatus: .installed)
        var changes: [AudioChange] = []
        model.rooms.changed = { changes.append($0) }
        model.rooms.hide(klipsch)
        #expect(!model.rooms.playsTogether)
        #expect(model.devices.defaultOutputID == speakers.id)
        model.rooms.show(klipsch)
        #expect(model.rooms.playsTogether)
        #expect(model.devices.defaultOutputID == PreviewData.kodoOutput.id)
        #expect(changes == [.engines, .engines])
    }

    @Test func theLastSetPlayedTogetherLeavesOutAHiddenSpeaker() throws {
        let model = PreviewData.model(ticks: ["speakers"], kodoOutputStatus: .installed)
        model.rooms.toggle(klipsch)
        model.rooms.toggle(airPods)
        model.rooms.hide(klipsch)
        model.rooms.toggle(airPods)
        try macOSMoves(model, OutputMove(to: PreviewData.kodoOutput))
        #expect(model.rooms.activeOutputs == [speakers, airPods])
        #expect(model.devices.defaultOutputID == PreviewData.kodoOutput.id)
    }

    @Test func hidingTheOnlyTickedSpeakerPlaysTheMacsOwn() {
        let model = PreviewData.model(ticks: ["klipsch"])
        model.rooms.hide(klipsch)
        #expect(model.devices.defaultOutputID == speakers.id)
        #expect(model.rooms.volume(for: speakers) != nil)
    }

    @Test func aTickKodoNeverSawWaitsUntilItConnects() {
        var settings = PreviewData.settings
        settings.ticks = ["speakers", "airpods"]
        settings.speakerNames = [:]
        let store = SettingsStore(preview: settings)
        let model = KodoModel(previewOutputs: [speakers, klipsch], apps: [], store: store, defaultOutputID: nil, kodoOutputStatus: .installed)
        model.rooms.startUp()
        #expect(!model.rooms.playsTogether)
        #expect(model.devices.defaultOutputID == speakers.id)

        let connected = KodoModel(previewOutputs: [speakers, klipsch, airPods], apps: [], store: store, defaultOutputID: speakers.id, kodoOutputStatus: .installed)
        connected.rooms.followOutputs(arrivals: [airPods])
        #expect(connected.rooms.playsTogether)
        #expect(connected.devices.defaultOutputID == PreviewData.kodoOutput.id)
    }

    // MARK: - Following macOS

    /// macOS moving the Mac's output by itself, or for a pick in the Sound menu.
    private func macOSMoves(_ model: KodoModel, _ move: OutputMove) throws {
        try model.devices.makeDefault(move.to)
        model.rooms.defaultOutputMoved(move)
    }

    @Test func aSpeakersProblemGoesOnceItPlays() throws {
        let model = PreviewData.model(ticks: ["klipsch"])
        try model.devices.makeDefault(speakers)
        model.problems.show("Couldn't play here.", about: .speaker(uid: klipsch.uid))
        model.rooms.followOutputs(arrivals: [klipsch])
        #expect(model.devices.defaultOutputID == klipsch.id)
        #expect(model.problems.current == nil)

        model.problems.show("Couldn't play here.", about: .speaker(uid: airPods.uid))
        try macOSMoves(model, OutputMove(to: klipsch, departed: true))
        #expect(model.problems.problem(about: .speaker(uid: airPods.uid)) != nil, "Another speaker playing doesn't fix it")

        let arriving = PreviewData.model(ticks: ["airpods"])
        try arriving.devices.makeDefault(speakers)
        arriving.problems.show("Couldn't play here.", about: .speaker(uid: airPods.uid))
        try macOSMoves(arriving, OutputMove(to: airPods, arrived: true))
        #expect(arriving.problems.current == nil)
    }

    @Test func pickingASpeakerInTheSoundMenuLeavesJustThatOneTicked() throws {
        let model = PreviewData.model()
        try macOSMoves(model, OutputMove(to: airPods))
        #expect(model.rooms.activeOutputs == [airPods])
        #expect(model.devices.defaultOutputID == airPods.id)
    }

    @Test func pickingKodoInTheSoundMenuBringsBackTheLastSet() throws {
        let model = PreviewData.model(ticks: ["airpods"], kodoOutputStatus: .installed)
        try macOSMoves(model, OutputMove(to: PreviewData.kodoOutput))
        #expect(model.rooms.activeOutputs == [speakers, klipsch])
        #expect(model.devices.defaultOutputID == PreviewData.kodoOutput.id)
    }

    @Test func aDefaultThatDisappearsLeavesTheTicksAlone() throws {
        var settings = PreviewData.settings
        settings.ticks = ["airpods"]
        let model = KodoModel(previewOutputs: [speakers, klipsch], apps: [], settings: settings, defaultOutputID: nil)
        try macOSMoves(model, OutputMove(to: klipsch, departed: true))
        #expect(model.rooms.isTicked(airPods))
        #expect(!model.rooms.isTicked(klipsch))
        #expect(model.devices.defaultOutputID == klipsch.id, "With every tick away, the Mac stays where macOS went")
    }

    @Test func whenTheLeadLeavesWithoutTheDriverTheMacPlaysThroughTheNextLead() throws {
        let model = KodoModel(previewOutputs: [speakers, airPods], apps: [], settings: PreviewData.settings, defaultOutputID: nil)
        try macOSMoves(model, OutputMove(to: airPods, departed: true))
        #expect(model.rooms.isTicked(klipsch))
        #expect(!model.rooms.isTicked(airPods))
        #expect(model.devices.defaultOutputID == speakers.id)
    }

    @Test func aTickedSpeakerReconnectingDoesNotBreakTheSet() throws {
        let model = PreviewData.model(ticks: ["speakers", "klipsch", "airpods"], kodoOutputStatus: .installed)
        try macOSMoves(model, OutputMove(to: airPods, arrived: true))
        #expect(model.rooms.activeOutputs == [speakers, klipsch, airPods])
        #expect(model.devices.defaultOutputID == PreviewData.kodoOutput.id)
    }

    @Test func launchTakesASpeakerPickedWhileKodoWasClosed() {
        let model = KodoModel(previewOutputs: [speakers, klipsch, airPods], apps: [], settings: PreviewData.settings, defaultOutputID: airPods.id)
        model.rooms.startUp()
        #expect(model.rooms.activeOutputs == [airPods])
    }

    @Test func launchKeepsTheTicksWhenTheMacFellBackToItsSpeakers() {
        var settings = PreviewData.settings
        settings.ticks = ["klipsch", "airpods"]
        let model = KodoModel(previewOutputs: [speakers, airPods], apps: [], settings: settings, defaultOutputID: speakers.id)
        model.rooms.startUp()
        #expect(model.rooms.isTicked(klipsch))
        #expect(model.rooms.activeOutputs == [airPods])
    }

    @Test func theFirstLaunchTicksTheMacsOutput() {
        var settings = PreviewData.settings
        settings.ticks = []
        let model = KodoModel(previewOutputs: [speakers, klipsch], apps: [], settings: settings, defaultOutputID: speakers.id)
        model.rooms.startUp()
        #expect(model.rooms.activeOutputs == [speakers])
    }

    @Test func launchBringsBackTheSpeakersKodoQuitWith() {
        let model = KodoModel(
            previewOutputs: [speakers, klipsch], apps: [], settings: PreviewData.settings, defaultOutputID: klipsch.id, kodoOutputStatus: .installed)
        model.rooms.startUp()
        #expect(model.rooms.activeOutputs == [speakers, klipsch])
        #expect(model.devices.defaultOutputID == PreviewData.kodoOutput.id)
    }

    // MARK: - Speakers that are away

    @Test func aTickedSpeakerThatIsAwayIsListedAsNotConnected() {
        let store = SettingsStore(preview: PreviewData.settings)
        let before = KodoModel(previewOutputs: [speakers, klipsch, airPods, PreviewData.display], apps: [], store: store, defaultOutputID: klipsch.id)
        before.rooms.toggle(airPods)
        store.settings.ticks.insert(PreviewData.display.uid)
        store.settings.speakerNames[PreviewData.display.uid] = PreviewData.display.name
        let after = KodoModel(previewOutputs: [speakers, klipsch], apps: [], store: store, defaultOutputID: klipsch.id)
        #expect(after.rooms.awaySpeakers == [AwaySpeaker(uid: "airpods", name: "AirPods Pro")])
        #expect(after.rooms.activeOutputs == [speakers, klipsch])
    }

    @Test func anAwaySpeakersTickCanComeOff() {
        let store = SettingsStore(preview: PreviewData.settings)
        KodoModel(previewOutputs: [speakers, klipsch, airPods], apps: [], store: store, defaultOutputID: klipsch.id).rooms.toggle(airPods)
        let model = KodoModel(previewOutputs: [speakers, klipsch], apps: [], store: store, defaultOutputID: klipsch.id)
        let airPodsAway = AwaySpeaker(uid: "airpods", name: "AirPods Pro")
        model.rooms.untick(airPodsAway.uid)
        #expect(model.rooms.awaySpeakers.isEmpty)
        #expect(model.rooms.activeOutputs == [speakers, klipsch])

        var alone = PreviewData.settings
        alone.ticks = ["airpods"]
        alone.speakerNames = ["airpods": "AirPods Pro"]
        let last = KodoModel(previewOutputs: [speakers], apps: [], settings: alone, defaultOutputID: speakers.id)
        last.rooms.untick(airPodsAway.uid)
        #expect(last.rooms.awaySpeakers == [airPodsAway])
    }

    @Test func pickingKodoWhileEveryTickIsAwayLeavesItForTheMacsSpeakers() throws {
        for ticks: Set<String> in [["airpods"], ["klipsch", "airpodsmax"]] {
            var settings = PreviewData.settings
            settings.ticks = ticks
            settings.lastTogether = ["klipsch", "airpodsmax"]
            let model = KodoModel(previewOutputs: [speakers, airPods], apps: [], settings: settings, defaultOutputID: nil, kodoOutputStatus: .installed)
            try macOSMoves(model, OutputMove(to: PreviewData.kodoOutput))
            #expect(model.rooms.activeOutputs.isEmpty)
            #expect(model.devices.defaultOutputID == speakers.id)
        }
    }

    @Test func launchLeavesTheMacWhereMacOSWentWhileEveryTickIsAway() {
        var settings = PreviewData.settings
        settings.ticks = ["klipsch", "airpodsmax"]
        let model = KodoModel(previewOutputs: [speakers, airPods], apps: [], settings: settings, defaultOutputID: airPods.id)
        model.rooms.startUp()
        #expect(model.rooms.isTicked(klipsch))
        #expect(model.devices.defaultOutputID == airPods.id)
    }

    @Test func theOutputYouHearWhileEveryTickIsAwayHasASlider() {
        var settings = PreviewData.settings
        settings.ticks = ["airpods"]
        let model = KodoModel(previewOutputs: [speakers, klipsch], apps: [], settings: settings, defaultOutputID: klipsch.id)
        #expect(model.rooms.volume(for: klipsch) != nil)
        #expect(model.rooms.volume(for: speakers) == nil)
    }

    @Test func aTickedSpeakerThatComesBackPlaysAgain() {
        var settings = PreviewData.settings
        settings.ticks = ["klipsch"]
        let model = KodoModel(previewOutputs: [speakers, klipsch, airPods], apps: [], settings: settings, defaultOutputID: speakers.id)
        model.rooms.followOutputs(arrivals: [airPods])
        #expect(model.devices.defaultOutputID == speakers.id)
        model.rooms.followOutputs(arrivals: [klipsch])
        #expect(model.devices.defaultOutputID == klipsch.id)
    }

    @Test func clickingAPresentSpeakerWhileEveryTickIsAwayPlaysOnlyThere() {
        var settings = PreviewData.settings
        settings.ticks = ["klipsch", "airpodsmax"]
        let model = KodoModel(previewOutputs: [speakers, airPods], apps: [], settings: settings, defaultOutputID: speakers.id)
        model.rooms.toggle(airPods)
        #expect(model.rooms.activeOutputs == [airPods])
        #expect(!model.rooms.playsTogether)
    }

    @Test func theLeadIsTheWirelessSpeakerElseTheBuiltInOne() {
        let model = PreviewData.model()
        #expect(model.rooms.leadSpeaker == klipsch)
        model.rooms.toggle(klipsch)
        #expect(model.rooms.leadSpeaker == speakers)
    }

    @Test func measurementsTakenWithTodaysLeadLineTheSpeakersUp() throws {
        var settings = PreviewData.settings
        settings.alignments[0].measuredLeadUID = "klipsch"
        let model = KodoModel(previewOutputs: [speakers, klipsch], apps: [], settings: settings, defaultOutputID: klipsch.id)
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

    @Test func draggingASpeakerToTheLeftEndMutesItAtTheLevelTheGestureStartedFrom() {
        let model = PreviewData.model()
        model.rooms.setVolume(0.02, for: klipsch, gestureStart: 0.6)
        model.rooms.setVolume(0, for: klipsch, gestureStart: 0.6)
        #expect(model.rooms.isMuted(klipsch))
        #expect(model.rooms.volume(for: klipsch) == 0)
        model.rooms.toggleMute(klipsch)
        #expect(!model.rooms.isMuted(klipsch))
        #expect(model.rooms.volume(for: klipsch) == 0.6)
    }

    @Test func aSpeakerTurnedDownToNothingElsewhereIsMutedAndUnmutingBringsItBack() {
        let model = PreviewData.model()
        model.devices.writeVolume(0, to: klipsch)
        #expect(model.rooms.isMuted(klipsch))
        model.rooms.toggleMute(klipsch)
        #expect(!model.rooms.isMuted(klipsch))
        #expect(model.rooms.volume(for: klipsch) == Rooms.unmutedFromSilence)
    }

    @Test func aStepUpFromMutedStartsAtTheLeftEnd() throws {
        let model = PreviewData.model()
        model.rooms.toggleMute(klipsch)
        model.rooms.changeVolume(of: klipsch, by: 0.05)
        #expect(!model.rooms.isMuted(klipsch))
        #expect(try abs(#require(model.rooms.volume(for: klipsch)) - 0.05) < 0.0001)
        model.rooms.changeVolume(of: klipsch, by: -0.05)
        #expect(model.rooms.isMuted(klipsch))
    }

    @Test func aSpeakerTickedAloneHasTheOnlySlider() {
        let model = PreviewData.model(ticks: ["klipsch"])
        #expect(model.rooms.volume(for: klipsch) == 0.6)
        #expect(model.rooms.volume(for: speakers) == nil)
    }

    @Test func aSpeakerNotTickedHasNoSliderToMove() {
        let model = PreviewData.model()
        let airPods = PreviewData.airPods
        #expect(model.rooms.volume(for: airPods) == nil)
        model.rooms.changeVolume(of: airPods, by: 0.05)
        #expect(model.devices.hardwareVolumes[airPods.id] == 0.6)
    }

    @Test func aSpeakerWithoutItsOwnVolumeIsSetInKodosMix() {
        let model = PreviewData.model()
        let display = PreviewData.display
        model.rooms.show(display)
        model.rooms.toggle(display)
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

    @Test func aMonitorPlayingAloneHasKodosVolume() {
        let model = monitorModel(ticks: ["display"])
        let display = PreviewData.display
        var changes: [AudioChange] = []
        model.devices.changed = { changes.append($0) }
        #expect(model.rooms.volume(for: display) == 1)
        model.rooms.setVolume(0.4, for: display)
        model.rooms.setVolume(0.3, for: display)
        #expect(model.devices.kodoGains == [display.uid: 0.3])
        #expect(changes == [.engines, .mix])
        #expect(!model.rooms.isSoundMuted)
        model.rooms.toggleMute(display)
        #expect(model.rooms.isMuted(display))
        #expect(model.rooms.isSoundMuted)
    }

    @Test func aMonitorKeepsItsVolumeWhenItsTickComesOffAndBack() {
        let model = monitorModel(ticks: ["speakers", "klipsch"])
        let display = PreviewData.display
        model.rooms.toggle(display)
        model.rooms.setVolume(0.4, for: display)
        model.rooms.toggle(display)
        model.rooms.toggle(display)
        #expect(model.rooms.volume(for: display) == 0.4)
    }

    @Test func theVolumeKeysMoveASpeakerWithoutItsOwnVolumeWithTheRest() throws {
        let model = PreviewData.model()
        let display = PreviewData.display
        model.rooms.show(display)
        model.rooms.toggle(display)
        model.rooms.setVolume(0.5, for: display)
        model.devices.writeVolume(0.3, to: klipsch)
        model.rooms.followOutputLevel()
        #expect(try abs(#require(model.rooms.volume(for: display)) - 0.25) < 0.0001)
        model.devices.writeMute(true, to: klipsch)
        model.rooms.followOutputLevel()
        #expect(model.rooms.isMuted(display))
    }

    /// The preview speakers with the display shown and `ticks` playing.
    private func monitorModel(ticks: Set<String>) -> KodoModel {
        var settings = PreviewData.settings
        settings.hiddenOutputs = []
        settings.ticks = ticks
        return KodoModel(
            previewOutputs: [speakers, klipsch, PreviewData.display], apps: [], settings: settings,
            defaultOutputID: ticks.count == 1 ? PreviewData.display.id : klipsch.id)
    }

    @Test func movingAMutedSpeakersSliderUnmutesIt() {
        let model = PreviewData.model()
        model.rooms.toggleMute(klipsch)
        #expect(model.rooms.isMuted(klipsch))
        model.rooms.setVolume(0.5, for: klipsch)
        #expect(!model.rooms.isMuted(klipsch))
    }

    @Test func soundIsMutedOnlyWhenEverythingYouHearIs() {
        let model = PreviewData.model()
        model.rooms.toggleMute(speakers)
        #expect(!model.rooms.isSoundMuted)
        model.rooms.toggleMute(klipsch)
        #expect(model.rooms.isSoundMuted)

        let alone = PreviewData.model(ticks: ["klipsch"])
        #expect(!alone.rooms.isSoundMuted)
        alone.rooms.toggleMute(klipsch)
        #expect(alone.rooms.isSoundMuted)
    }

    @Test func eachActionTellsTheAudioWhatChanged() {
        let model = PreviewData.model()
        var changes: [AudioChange] = []
        model.rooms.changed = { changes.append($0) }

        model.rooms.toggle(airPods)
        #expect(changes == [.engines])
        changes = []
        model.rooms.playOnly(airPods)
        #expect(changes == [.engines])
    }

    @Test func aSetThatCannotStartPlaysThroughItsLeadAndSaysWhy() {
        let model = PreviewData.model(ticks: ["speakers", "klipsch", "airpods"], kodoOutputStatus: .installed)
        model.rooms.holdToLead(because: "No engine.")
        #expect(model.rooms.isTicked(speakers) && model.rooms.isTicked(klipsch) && model.rooms.isTicked(airPods))
        #expect(model.rooms.outputsInSync == nil)
        #expect(model.devices.defaultOutputID == klipsch.id)
        #expect(model.rooms.holdReason(for: klipsch) == "No engine.")
        #expect(model.rooms.holdReason(for: speakers) == nil)
        #expect(!model.rooms.isWaiting(klipsch))
        #expect(model.rooms.isWaiting(speakers))
        #expect(model.rooms.isWaiting(airPods))
        #expect(!model.rooms.isWaiting(PreviewData.airPodsMax), "Not ticked, so not waiting to play")
        #expect(model.rooms.volume(for: klipsch) != nil)
        #expect(model.rooms.volume(for: speakers) == nil, "Only the lead plays, so only it has a slider")

        model.rooms.hide(airPods)
        #expect(!model.rooms.isWaiting(speakers))
        #expect(model.rooms.outputsInSync == [speakers, klipsch], "Other speakers try again")
        #expect(model.devices.defaultOutputID == PreviewData.kodoOutput.id)
        #expect(model.rooms.holdReason(for: klipsch) == nil)
        model.rooms.show(airPods)
        #expect(model.rooms.outputsInSync == [speakers, klipsch, airPods], "The hold doesn't come back with the speaker")

        model.rooms.holdToLead(because: "No engine.")
        model.rooms.toggle(airPods)
        model.rooms.toggle(airPods)
        #expect(model.rooms.outputsInSync == [speakers, klipsch, airPods], "Ticking tries again")
    }

    @Test func speakersHeldToTheirLeadPlayTogetherAgainWhenOneLeaves() {
        let model = PreviewData.model(ticks: ["speakers", "klipsch", "airpods"], kodoOutputStatus: .installed)
        model.rooms.holdToLead(because: "No engine.")
        model.devices.hide(airPods)
        model.rooms.followOutputs(arrivals: [])
        #expect(model.rooms.outputsInSync == [speakers, klipsch])
        #expect(model.devices.defaultOutputID == PreviewData.kodoOutput.id)
    }

    @Test func anAlignmentReplacesMeasurementsFromAnotherLead() {
        let model = model(measuredWith: "speakers")
        var changes: [AudioChange] = []
        model.rooms.changed = { changes.append($0) }
        model.rooms.addDrifts(["speakers": 0.001])
        let fresh = ["speakers": Measurement(latency: 0.27, spread: 0), "klipsch": Measurement(latency: 0.25, spread: 0)]
        model.rooms.recordCalibration(CalibrationOutcome(measurements: fresh), leadUID: "klipsch")
        #expect(model.rooms.alignment?.measurements == fresh)
        #expect(model.rooms.alignment?.measuredLeadUID == "klipsch")
        #expect(model.rooms.alignment?.drifts.isEmpty == true)
        #expect(changes == [.mix, .mix])
    }

    @Test func anAlignmentWithTheSameLeadKeepsOtherSpeakersButDropsUnsteadyOnes() throws {
        let model = model(measuredWith: "klipsch")
        let speakersBefore = try #require(model.rooms.measurement(for: speakers))
        let klipschNow = Measurement(latency: 0.25, spread: 0)
        model.rooms.recordCalibration(CalibrationOutcome(measurements: ["klipsch": klipschNow]), leadUID: "klipsch")
        #expect(model.rooms.alignment?.measurements == ["klipsch": klipschNow, "speakers": speakersBefore])
        model.rooms.recordCalibration(CalibrationOutcome(measurements: ["klipsch": klipschNow], unsteady: ["speakers"]), leadUID: "klipsch")
        #expect(model.rooms.alignment?.measurements == ["klipsch": klipschNow])
    }

    /// The sample speakers playing together, measured with `lead`.
    private func model(measuredWith lead: String) -> KodoModel {
        var settings = PreviewData.settings
        settings.alignments[0].measuredLeadUID = lead
        return KodoModel(previewOutputs: [speakers, klipsch], apps: [], settings: settings, defaultOutputID: klipsch.id)
    }

    @Test func anAlignmentBelongsToTheExactSetOfSpeakersPlaying() throws {
        let model = PreviewData.model()
        let pair = ["speakers": Measurement(latency: 0.27, spread: 0), "klipsch": Measurement(latency: 0.25, spread: 0)]
        model.rooms.recordCalibration(CalibrationOutcome(measurements: pair), leadUID: "klipsch")
        model.rooms.toggle(airPods)
        let trio = ["speakers": Measurement(latency: 0.28, spread: 0), "klipsch": Measurement(latency: 0.26, spread: 0), "airpods": Measurement(latency: 0.31, spread: 0)]
        model.rooms.recordCalibration(CalibrationOutcome(measurements: trio), leadUID: try #require(model.rooms.leadSpeaker).uid)
        #expect(model.rooms.measurement(for: klipsch) == trio["klipsch"])
        model.rooms.toggle(airPods)
        #expect(model.rooms.measurement(for: klipsch) == pair["klipsch"])
    }

    @Test func everyDriftKeepInSyncHearsAddsUp() {
        let model = PreviewData.model()
        model.rooms.addDrifts(["klipsch": 0.001])
        model.rooms.addDrifts(["klipsch": 0.002])
        #expect(model.rooms.delay(for: klipsch) == 0.001 + 0.002)
    }
}
