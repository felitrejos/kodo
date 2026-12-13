import AppKit
import Testing

struct ScrollGestureTests {
    @Test func aSwipeThatStartsOverTheSliderAdjustsItThroughItsMomentum() {
        let gesture = ScrollGesture()

        #expect(gesture.adjusts(phase: .began, momentumPhase: []))
        #expect(gesture.adjusts(phase: .changed, momentumPhase: []))
        #expect(gesture.adjusts(phase: [], momentumPhase: .changed))
    }

    @Test func aSwipeThatReachesTheSliderMidwayKeepsScrollingTheList() {
        let gesture = ScrollGesture()

        #expect(!gesture.adjusts(phase: .changed, momentumPhase: []))
        #expect(!gesture.adjusts(phase: [], momentumPhase: .changed))
        #expect(gesture.adjusts(phase: .began, momentumPhase: []))
    }

    @Test func aMouseWheelAdjustsTheSlider() {
        let gesture = ScrollGesture()

        #expect(gesture.adjusts(phase: [], momentumPhase: []))
    }

    @Test func aSwipeStartsAtItsFirstMovementAndEachWheelClickStartsAfresh() {
        let gesture = ScrollGesture()

        #expect(gesture.adjusts(phase: .began, momentumPhase: []))
        #expect(gesture.takesStart(phase: .changed, momentumPhase: []))
        #expect(!gesture.takesStart(phase: .changed, momentumPhase: []))
        #expect(!gesture.takesStart(phase: [], momentumPhase: .changed))
        #expect(gesture.takesStart(phase: [], momentumPhase: []))
    }
}
