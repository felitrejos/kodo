import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MixerTests {
    private func app(_ name: String, in model: KodoModel) throws -> AudioApp {
        try #require(model.apps.first { $0.name == name })
    }

    @Test func playingAppsComeFirstThenByName() {
        let model = PreviewData.model()
        #expect(model.visibleApps.map(\.name) == ["Dia", "Discord", "Music", "Zoom"])
    }

    @Test func aHiddenAppShowsOnlyWhileAskedFor() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        model.setHidden(true, for: dia)
        #expect(!model.visibleApps.contains(dia))
        #expect(model.hiddenAppCount == 1)
        model.showsHiddenApps = true
        #expect(model.visibleApps.contains(dia))
        model.setHidden(false, for: dia)
        #expect(!model.showsHiddenApps)
    }

    @Test func hidingAnAppPutsItBackToNormal() throws {
        let model = PreviewData.model()
        let zoom = try app("Zoom", in: model)
        let discord = try app("Discord", in: model)
        model.setHidden(true, for: zoom)
        model.setHidden(true, for: discord)
        #expect(model.route(for: zoom) == nil)
        #expect(model.volume(for: discord) == 1)
        #expect(!model.isMuted(discord))
    }

    @Test func aBoostedSliderCoversTwiceTheRange() throws {
        let model = PreviewData.model()
        let music = try app("Music", in: model)
        #expect(model.sliderValue(for: music) == Double(Float(1.3)) / 2)
        model.setSliderValue(0.5, for: music)
        #expect(model.volume(for: music) == 1)
    }

    @Test func movingAMutedAppsSliderUnmutesIt() throws {
        let model = PreviewData.model()
        let discord = try app("Discord", in: model)
        #expect(model.isMuted(discord))
        model.setSliderValue(0.3, for: discord)
        #expect(!model.isMuted(discord))
        #expect(model.volume(for: discord) == 0.3)
    }

    @Test func muteToggles() throws {
        let model = PreviewData.model()
        let dia = try app("Dia", in: model)
        model.toggleMute(dia)
        #expect(model.isMuted(dia))
        model.toggleMute(dia)
        #expect(!model.isMuted(dia))
        #expect(model.volume(for: dia) == 0.45)
    }

    @Test func endingABoostBringsALoudAppBackToFull() throws {
        let model = PreviewData.model()
        let music = try app("Music", in: model)
        model.setBoosted(false, for: music)
        #expect(!model.isBoosted(music))
        #expect(model.volume(for: music) == 1)
    }

    @Test func anAppGoesOnlyToAConnectedSpeakerYouCanSee() throws {
        let model = PreviewData.model()
        let zoom = try app("Zoom", in: model)
        #expect(model.route(for: zoom) == PreviewData.airPods)
        model.setRoute(PreviewData.display, for: zoom)
        #expect(model.route(for: zoom) == nil)
        model.setRoute(PreviewData.klipsch, for: zoom)
        #expect(model.route(for: zoom) == PreviewData.klipsch)
        model.setRoute(nil, for: zoom)
        #expect(model.route(for: zoom) == nil)
    }

    @Test func resetForgetsEverythingAboutTheApp() throws {
        let model = PreviewData.model()
        let music = try app("Music", in: model)
        model.reset(music)
        #expect(model.volume(for: music) == 1)
        #expect(!model.isBoosted(music))
        #expect(!model.isMuted(music))
        #expect(model.route(for: music) == nil)
    }
}
