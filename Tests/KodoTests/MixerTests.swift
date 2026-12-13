import KodoCore
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MixerTests {
    private func app(_ name: String, in model: KodoModel) throws -> AudioApp {
        try #require(model.mixer.apps.first { $0.name == name })
    }

    @Test func appsKeepTheirPlaceByNameWhetherOrNotTheyPlay() {
        let apps = PreviewData.apps.map { app in
            AudioApp(id: app.id, name: app.name, bundleURL: app.bundleURL, processes: app.processes, isPlaying: app.name != "Dia")
        }
        let model = KodoModel(previewOutputs: [PreviewData.speakers], apps: apps, settings: PreviewData.settings, defaultOutputID: PreviewData.speakers.id)
        #expect(model.mixer.visibleApps.map(\.name) == ["Dia", "Discord", "Music", "Zoom"])
    }

    @Test func aHiddenAppStaysOutOfTheMenuUntilShown() throws {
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
        #expect(abs(model.mixer.volume(for: music) - 0.75) < 1e-6)
        model.mixer.changeVolume(of: music, by: 1)
        #expect(model.mixer.volume(for: music) == 1)
    }

    @Test func draggingAnAppToTheLeftEndMutesItAtTheLevelTheGestureStartedFrom() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        let start = model.mixer.sliderValue(for: dia)
        model.mixer.setSliderValue(0.01, for: dia, gestureStart: start)
        model.mixer.setSliderValue(0, for: dia, gestureStart: start)
        #expect(model.mixer.isMuted(dia))
        #expect(model.mixer.sliderValue(for: dia) == 0)
        model.mixer.toggleMute(dia)
        #expect(!model.mixer.isMuted(dia))
        #expect(abs(model.mixer.volume(for: dia) - 0.45) < 1e-6)
    }

    @Test func aStepDownToNothingMutesAndAStepUpStartsFromTheLeftEnd() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        model.mixer.changeVolume(of: dia, by: -1)
        #expect(model.mixer.isMuted(dia))
        #expect(model.mixer.volume(for: dia) == 0.45)
        model.mixer.changeVolume(of: dia, by: 0.05)
        #expect(!model.mixer.isMuted(dia))
        #expect(abs(model.mixer.volume(for: dia) - 0.05) < 1e-6)
    }

    @Test func anAppsSliderIsItsVolumeAndFullIsFullVolume() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        #expect(abs(model.mixer.sliderValue(for: dia) - 0.45) < 1e-6)
        model.mixer.setSliderValue(1, for: dia, gestureStart: model.mixer.sliderValue(for: dia))
        #expect(model.mixer.volume(for: dia) == 1)
        model.mixer.setSliderValue(0.5, for: dia, gestureStart: model.mixer.sliderValue(for: dia))
        #expect(model.mixer.volume(for: dia) == 0.5)
    }

    @Test func movingAMutedAppsSliderUnmutesIt() throws {
        let model = PreviewData.model()
        let discord = try app("Discord", in: model)
        #expect(model.mixer.isMuted(discord))
        model.mixer.setSliderValue(0.3, for: discord, gestureStart: model.mixer.sliderValue(for: discord))
        #expect(!model.mixer.isMuted(discord))
        #expect(abs(model.mixer.volume(for: discord) - 0.3) < 1e-6)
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
        #expect(model.mixer.unlistedRoute(for: zoom) == nil)
        model.mixer.setRoute(PreviewData.display, for: zoom)
        #expect(model.mixer.route(for: zoom) == nil)
        #expect(model.mixer.unlistedRoute(for: zoom) == UnlistedRoute(uid: "display", name: "LG UltraFine", isHidden: true))
        model.mixer.setRoute(PreviewData.klipsch, for: zoom)
        #expect(model.mixer.route(for: zoom) == PreviewData.klipsch)
        model.mixer.setRoute(nil, for: zoom)
        #expect(model.mixer.route(for: zoom) == nil)
        #expect(model.mixer.unlistedRoute(for: zoom) == nil)
    }

    @Test func anAppSentToASpeakerThatIsAwayKeepsItsRouteByName() throws {
        let speakers = PreviewData.speakers, klipsch = PreviewData.klipsch, airPods = PreviewData.airPods
        var settings = PreviewData.settings
        settings.ticks = ["klipsch"]
        settings.appRoutes = ["Dia": "gone"]
        let store = SettingsStore(preview: settings)
        let connected = KodoModel(previewOutputs: [speakers, klipsch, airPods], apps: PreviewData.apps, store: store, defaultOutputID: klipsch.id)
        connected.mixer.setRoute(airPods, for: try app("Zoom", in: connected))
        connected.rooms.followOutputs(arrivals: [])

        let away = KodoModel(previewOutputs: [speakers, klipsch], apps: PreviewData.apps, store: store, defaultOutputID: klipsch.id)
        let zoom = try app("Zoom", in: away)
        #expect(away.mixer.route(for: zoom) == nil)
        #expect(away.mixer.unlistedRoute(for: zoom) == UnlistedRoute(uid: "airpods", name: airPods.name, isHidden: false), "Its name is kept though it was never ticked")
        #expect(away.mixer.unlistedRoute(for: try app("Dia", in: away)) == UnlistedRoute(uid: "gone", name: nil, isHidden: false), "Saved before Kodo kept route names")
    }

    @Test func eachActionTellsTheAudioWhatChanged() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        let music = try app("Music", in: model)
        let zoom = try app("Zoom", in: model)
        var changes: [AudioChange] = []
        model.mixer.changed = { changes.append($0) }

        model.mixer.setSliderValue(0.3, for: dia, gestureStart: model.mixer.sliderValue(for: dia))
        #expect(changes == [.mix])
        changes = []
        model.mixer.setRoute(nil, for: zoom)
        model.mixer.setSliderValue(0.3, for: zoom, gestureStart: model.mixer.sliderValue(for: zoom))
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
        model.mixer.setSliderValue(1, for: dia, gestureStart: model.mixer.sliderValue(for: dia))
        #expect(changes == [.mix])
        let deadline = ContinuousClock.now + .seconds(10)
        while model.mixer.adjustedApps.contains(dia), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(!model.mixer.adjustedApps.contains(dia))
        #expect(changes == [.mix, .engines])
    }
}
