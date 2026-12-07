import KodoCore
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MixerTests {
    private func app(_ name: String, in model: KodoModel) throws -> AudioApp {
        try #require(model.mixer.apps.first { $0.name == name })
    }

    @Test func playingAppsComeFirstThenByName() {
        let model = PreviewData.model()
        #expect(model.mixer.visibleApps.map(\.name) == ["Dia", "Discord", "Music", "Zoom"])
    }

    @Test func aHiddenAppWaitsInSettingsUntilShown() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        model.mixer.hide(dia)
        #expect(!model.mixer.visibleApps.contains(dia))
        #expect(model.mixer.hiddenApps.map(\.name) == ["Dia"])
        model.mixer.show(appID: dia.id)
        #expect(model.mixer.visibleApps.contains(dia))
        #expect(model.mixer.hiddenApps.isEmpty)
    }

    @Test func hiddenAppsAreListedByNameWhileRunningOrInstalled() {
        let model = PreviewData.model(hiddenApps: ["com.apple.Music", "com.example.gone", "Dia"])
        #expect(model.mixer.hiddenApps.map(\.name) == ["Dia", "Music"])
    }

    @Test func hidingAnAppPutsItBackToNormal() throws {
        let model = PreviewData.model()
        let zoom = try app("Zoom", in: model)
        let discord = try app("Discord", in: model)
        model.mixer.hide(zoom)
        model.mixer.hide(discord)
        #expect(model.mixer.route(for: zoom) == nil)
        #expect(model.mixer.volume(for: discord) == 1)
        #expect(!model.mixer.isMuted(discord))
        #expect(!model.mixer.adjustedApps.contains(discord))
    }

    @Test func aStepMovesAnAppSliderAndStopsAtTheEnds() throws {
        let model = PreviewData.model()
        let music = try app("Music", in: model)
        model.mixer.changeVolume(of: music, by: 0.05)
        #expect(abs(model.mixer.volume(for: music) - 1.35) < 1e-6)
        model.mixer.changeVolume(of: music, by: 1)
        #expect(model.mixer.volume(for: music) == VolumeScale.maximum)
        let dia = try app("Dia", in: model)
        model.mixer.changeVolume(of: dia, by: -1)
        #expect(model.mixer.volume(for: dia) == 0)
    }

    @Test func theSliderGoesPastFullVolumeAboveItsNotch() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        model.mixer.setSliderValue(1, for: dia)
        #expect(model.mixer.volume(for: dia) == VolumeScale.maximum)
        model.mixer.setSliderValue(VolumeScale.fullPosition, for: dia)
        #expect(model.mixer.volume(for: dia) == 1)
        let music = try app("Music", in: model)
        #expect(abs(model.mixer.sliderValue(for: music) - 0.825) < 1e-6)
    }

    @Test func aStepThatWouldCrossFullVolumeStopsOnIt() throws {
        let model = PreviewData.model()
        let music = try app("Music", in: model)
        model.mixer.changeVolume(of: music, by: -0.5)
        #expect(model.mixer.volume(for: music) == 1)
        model.mixer.changeVolume(of: music, by: -0.5)
        #expect(model.mixer.volume(for: music) == 0.5)
    }

    @Test func movingAMutedAppsSliderUnmutesIt() throws {
        let model = PreviewData.model()
        let discord = try app("Discord", in: model)
        #expect(model.mixer.isMuted(discord))
        model.mixer.setSliderValue(0.3, for: discord)
        #expect(!model.mixer.isMuted(discord))
        #expect(abs(model.mixer.volume(for: discord) - 0.4) < 1e-6)
    }

    @Test func muteToggles() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        model.mixer.toggleMute(dia)
        #expect(model.mixer.isMuted(dia))
        model.mixer.toggleMute(dia)
        #expect(!model.mixer.isMuted(dia))
        #expect(model.mixer.volume(for: dia) == 0.45)
    }

    @Test func anAppGoesOnlyToAConnectedSpeakerYouCanSee() throws {
        let model = PreviewData.model()
        let zoom = try app("Zoom", in: model)
        #expect(model.mixer.route(for: zoom) == PreviewData.airPods)
        model.mixer.setRoute(PreviewData.display, for: zoom)
        #expect(model.mixer.route(for: zoom) == nil)
        model.mixer.setRoute(PreviewData.klipsch, for: zoom)
        #expect(model.mixer.route(for: zoom) == PreviewData.klipsch)
        model.mixer.setRoute(nil, for: zoom)
        #expect(model.mixer.route(for: zoom) == nil)
    }

    @Test func eachActionTellsTheAudioWhatChanged() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        let music = try app("Music", in: model)
        let zoom = try app("Zoom", in: model)
        var changes: [AudioChange] = []
        model.mixer.changed = { changes.append($0) }

        model.mixer.setSliderValue(0.3, for: dia)
        #expect(changes == [.mix])
        changes = []
        model.mixer.setRoute(nil, for: zoom)
        model.mixer.setSliderValue(0.3, for: zoom)
        #expect(changes == [.engines, .engines])
        changes = []
        model.mixer.setRoute(PreviewData.klipsch, for: music)
        #expect(changes == [.engines])
        changes = []
        model.mixer.toggleMute(music)
        #expect(changes == [.engines])
        changes = []
        model.mixer.hide(zoom)
        #expect(changes == [.engines])
    }

    @Test func anAppStartingOrStoppingLeavesTheEnginesAlone() {
        let model = PreviewData.model()
        var changes: [AudioChange] = []
        model.mixer.changed = { changes.append($0) }
        model.mixer.update(model.mixer.apps.map { app in
            var app = app
            app.isPlaying.toggle()
            app.isRecording.toggle()
            return app
        })
        #expect(changes.isEmpty)
    }

    @Test func processesComingOrGoingRebuildTheEngines() {
        let model = PreviewData.model()
        var changes: [AudioChange] = []
        model.mixer.changed = { changes.append($0) }
        let helper = AudioApp(id: "Dia", name: "Dia", bundleURL: nil, processes: [102, 103, 7], isPlaying: true)
        model.mixer.update(model.mixer.apps.map { $0.id == "Dia" ? helper : $0 })
        #expect(changes == [.engines])
        model.mixer.update(PreviewData.apps)
        #expect(changes == [.engines, .engines])
    }

    @Test func appsUsingTheMicAreListedHiddenOrNot() {
        let model = PreviewData.model(hiddenApps: ["Discord"])
        model.mixer.update(PreviewData.apps.map { app in
            var app = app
            app.isRecording = app.id == "Zoom" || app.id == "Discord"
            return app
        })
        #expect(model.mixer.recordingApps.map(\.id) == ["Discord", "Zoom"])
        model.mixer.setActivity(playing: false, recording: false, for: "Zoom")
        #expect(model.mixer.recordingApps.map(\.id) == ["Discord"])
    }

    @Test func anAppThatStartsPlayingGetsItsRowAMomentLater() async throws {
        let model = PreviewData.model()
        let radio = AudioApp(id: "Radio", name: "Radio", bundleURL: nil, processes: [8], isPlaying: false)
        model.mixer.update(PreviewData.apps + [radio])
        model.mixer.setActivity(playing: true, recording: false, for: "Radio")
        #expect(!model.mixer.visibleApps.contains { $0.id == "Radio" })
        let deadline = ContinuousClock.now + .seconds(10)
        while !model.mixer.visibleApps.contains(where: { $0.id == "Radio" }), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(model.mixer.visibleApps.contains { $0.id == "Radio" })
    }

    @Test func anAppLeftAtFullVolumeIsHandedBackToMacOS() async throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        var changes: [AudioChange] = []
        model.mixer.changed = { changes.append($0) }
        model.mixer.setSliderValue(VolumeScale.fullPosition, for: dia)
        #expect(changes == [.mix])
        let deadline = ContinuousClock.now + .seconds(10)
        while model.mixer.adjustedApps.contains(dia), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(!model.mixer.adjustedApps.contains(dia))
        #expect(changes == [.mix, .engines])
    }
}
