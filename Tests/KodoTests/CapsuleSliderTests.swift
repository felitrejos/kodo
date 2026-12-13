import Testing

@MainActor
struct CapsuleSliderTests {
    @Test func aDragGoesWhereThePointerIs() {
        #expect(CapsuleSlider.dragValue(atX: 98, width: 120, minimumFill: 20) == 0.78)
    }

    @Test func aDragPastEitherEndStopsThere() {
        #expect(CapsuleSlider.dragValue(atX: 0, width: 120, minimumFill: 20) == 0)
        #expect(CapsuleSlider.dragValue(atX: 200, width: 120, minimumFill: 20) == 1)
    }

    @Test func aScrollStopsAtEitherEnd() {
        #expect(CapsuleSlider.nudgedValue(from: 0.95, by: 0.1) == 1)
        #expect(CapsuleSlider.nudgedValue(from: 0.05, by: -0.1) == 0)
    }

    @Test func aMoveThatArrivesAtAnEndLandsOnAStop() {
        #expect(CapsuleSlider.landsOnStop(from: 0.1, to: 0))
        #expect(CapsuleSlider.landsOnStop(from: 0.9, to: 1))
        #expect(!CapsuleSlider.landsOnStop(from: 0, to: 0), "Pushing past an end stays quiet")
        #expect(!CapsuleSlider.landsOnStop(from: 0.2, to: 0.3))
    }

    @Test func theSpeakerGainsAWaveWithEachThirdOfTheTrack() {
        #expect(CapsuleSlider.waves(at: 0.01) == 1)
        #expect(CapsuleSlider.waves(at: 0.5) == 2)
        #expect(CapsuleSlider.waves(at: 1) == 3)
    }
}
