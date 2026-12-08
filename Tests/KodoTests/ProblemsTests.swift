import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ProblemsTests {
    @Test func aProblemShowsOnlyInTheRowItConcerns() {
        let problems = Problems()
        problems.show("Couldn't play here.", about: .speaker(uid: "airpods"))
        #expect(problems.problem(about: .speaker(uid: "airpods"))?.message == "Couldn't play here.")
        #expect(problems.problem(about: .speaker(uid: "klipsch")) == nil)
        #expect(problems.problem(about: .general) == nil)
    }
}
