import Testing

struct CapsuleSliderTests {
    @Test func aDragNearTheMarkerLandsOnIt() {
        #expect(CapsuleSlider.dragValue(atX: 96, width: 120, minimumFill: 20, marker: 0.75) == 0.75)
        #expect(CapsuleSlider.dragValue(atX: 94, width: 120, minimumFill: 20, marker: 0.75) == 0.75)
    }

    @Test func aDragFartherAwayGoesWhereThePointerIs() {
        #expect(CapsuleSlider.dragValue(atX: 98, width: 120, minimumFill: 20, marker: 0.75) == 0.78)
    }

    @Test func aDragPastEitherEndStopsThere() {
        #expect(CapsuleSlider.dragValue(atX: 0, width: 120, minimumFill: 20, marker: nil) == 0)
        #expect(CapsuleSlider.dragValue(atX: 200, width: 120, minimumFill: 20, marker: nil) == 1)
    }

    @Test func aScrollThatWouldCrossTheMarkerStopsOnIt() {
        #expect(CapsuleSlider.nudgedValue(from: 0.7, by: 0.1, marker: 0.75) == 0.75)
        #expect(CapsuleSlider.nudgedValue(from: 0.75, by: 0.1, marker: 0.75) == 0.85)
        #expect(CapsuleSlider.nudgedValue(from: 0.8, by: -0.1, marker: 0.75) == 0.75)
        #expect(CapsuleSlider.nudgedValue(from: 0.95, by: 0.1, marker: 0.75) == 1)
    }
}
