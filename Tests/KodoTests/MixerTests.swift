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

    @Test func aHiddenAppShowsOnlyWhileAskedFor() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        model.mixer.setHidden(true, for: dia)
        #expect(!model.mixer.visibleApps.contains(dia))
        #expect(model.mixer.hiddenAppCount == 1)
        model.mixer.showsHiddenApps = true
        #expect(model.mixer.visibleApps.contains(dia))
        model.mixer.setHidden(false, for: dia)
        #expect(!model.mixer.showsHiddenApps)
    }

    @Test func hidingAnAppPutsItBackToNormal() throws {
        let model = PreviewData.model()
        let zoom = try app("Zoom", in: model)
        model.mixer.setHidden(true, for: zoom)
        #expect(model.mixer.route(for: zoom) == nil)
    }

    @Test func aStepMovesAnAppSliderAndStopsAtTheEnds() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        model.mixer.changeVolume(of: dia, by: -1)
        #expect(model.mixer.volume(for: dia) == 0)
        let music = try app("Music", in: model)
        model.mixer.changeVolume(of: music, by: 1)
        #expect(model.mixer.volume(for: music) == 2)
    }

    @Test func aBoostedSliderCoversTwiceTheRange() throws {
        let model = PreviewData.model()
        let music = try app("Music", in: model)
        #expect(model.mixer.sliderValue(for: music) == Double(Float(1.3)) / 2)
        model.mixer.setSliderValue(0.5, for: music)
        #expect(model.mixer.volume(for: music) == 1)
    }

    @Test func movingAMutedAppsSliderUnmutesIt() throws {
        let model = PreviewData.model()
        let discord = try app("Discord", in: model)
        #expect(model.mixer.isMuted(discord))
        model.mixer.setSliderValue(0.3, for: discord)
        #expect(!model.mixer.isMuted(discord))
        #expect(model.mixer.volume(for: discord) == 0.3)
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

    @Test func resetForgetsEverythingAboutTheApp() throws {
        let model = PreviewData.model()
        let music = try app("Music", in: model)
        model.mixer.reset(music)
        #expect(model.mixer.volume(for: music) == 1)
        #expect(!model.mixer.isBoosted(music))
        #expect(!model.mixer.isMuted(music))
        #expect(model.mixer.route(for: music) == nil)
    }

    @Test func endingABoostBringsALoudAppBackToFull() throws {
        let model = PreviewData.model()
        let music = try app("Music", in: model)
        model.mixer.setBoosted(false, for: music)
        #expect(!model.mixer.isBoosted(music))
        #expect(model.mixer.volume(for: music) == 1)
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
        model.mixer.reset(dia)
        #expect(changes == [.engines])
        changes = []
        model.mixer.setSliderValue(0.5, for: dia)
        #expect(changes == [.engines])
        changes = []
        model.mixer.setBoosted(false, for: music)
        #expect(changes == [.mix])
        changes = []
        model.mixer.setRoute(PreviewData.klipsch, for: music)
        #expect(changes == [.engines])
        changes = []
        model.mixer.toggleMute(music)
        #expect(changes == [.engines])
        changes = []
        model.mixer.setHidden(true, for: zoom)
        #expect(changes == [.engines])
    }

    @Test func anAppStartingOrStoppingLeavesTheEnginesAlone() {
        let model = PreviewData.model()
        var changes: [AudioChange] = []
        model.mixer.changed = { changes.append($0) }
        model.mixer.update(model.mixer.apps.map { app in
            var app = app
            app.isPlaying.toggle()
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

    @Test func anAppThatStartsPlayingGetsItsRowAMomentLater() async throws {
        let model = PreviewData.model()
        let radio = AudioApp(id: "Radio", name: "Radio", bundleURL: nil, processes: [8], isPlaying: false)
        model.mixer.update(PreviewData.apps + [radio])
        model.mixer.setPlaying(true, for: "Radio")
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
        model.mixer.setSliderValue(1, for: dia)
        #expect(changes == [.mix])
        let deadline = ContinuousClock.now + .seconds(10)
        while model.mixer.adjustedApps.contains(dia), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(!model.mixer.adjustedApps.contains(dia))
        #expect(changes == [.mix, .engines])
    }
}
