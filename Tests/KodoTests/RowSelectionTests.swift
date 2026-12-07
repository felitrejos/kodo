import Testing

@Suite struct RowSelectionTests {
    private let rows = ["speaker a", "speaker b", "app c"]

    @Test func theFirstDownPicksTheFirstRowAndTheFirstUpTheLast() {
        #expect(RowSelection.next(after: nil, in: rows, down: true) == "speaker a")
        #expect(RowSelection.next(after: nil, in: rows, down: false) == "app c")
    }

    @Test func eachPressMovesOneRowAndStopsAtTheEnds() {
        #expect(RowSelection.next(after: "speaker a", in: rows, down: true) == "speaker b")
        #expect(RowSelection.next(after: "speaker b", in: rows, down: false) == "speaker a")
        #expect(RowSelection.next(after: "app c", in: rows, down: true) == "app c")
        #expect(RowSelection.next(after: "speaker a", in: rows, down: false) == "speaker a")
    }

    @Test func aRowThatWentAwayStartsFromAnEnd() {
        #expect(RowSelection.next(after: "app gone", in: rows, down: true) == "speaker a")
        #expect(RowSelection.next(after: "app gone", in: rows, down: false) == "app c")
    }

    @Test func anEmptyPanelSelectsNothing() {
        #expect(RowSelection.next(after: nil, in: [], down: true) == nil)
    }
}
