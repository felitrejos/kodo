import CoreAudio
import Testing

@Suite(.timeLimit(.minutes(1)))
struct VolumeBalanceTests {
    private func volumes(_ levels: [VolumeBalance.Level]) -> [AudioObjectID: Float] {
        Dictionary(uniqueKeysWithValues: levels.map { ($0.id, $0.volume) })
    }

    @Test func theKeysMoveEverySpeakerByTheSameProportion() {
        var balance = VolumeBalance()
        balance.remember(level: 0.5, volumes: [(1, 0.5), (2, 0.25)])
        let followed = balance.follow(from: 0.5, to: 1, volumes: [(1, 0.5), (2, 0.25)])
        #expect(volumes(followed) == [1: 1, 2: 0.5])
    }

    @Test func aSpeakerStopsAtFullButKeepsItsShare() {
        var balance = VolumeBalance()
        balance.remember(level: 0.5, volumes: [(1, 0.8)])
        #expect(volumes(balance.follow(from: 0.5, to: 1, volumes: [(1, 0.8)])) == [1: 1])
        #expect(volumes(balance.follow(from: 1, to: 0.5, volumes: [(1, 1)])) == [1: 0.8])
    }

    @Test func aSpeakerThatJoinedTakesItsShareFromNow() {
        var balance = VolumeBalance()
        #expect(volumes(balance.follow(from: 0.5, to: 0.25, volumes: [(3, 0.4)])) == [3: 0.2])
    }

    @Test func aSilentOutputKeepsTheBalanceItHad() {
        var balance = VolumeBalance()
        balance.remember(level: 0.5, volumes: [(1, 0.25)])
        balance.remember(level: 0, volumes: [(1, 0)])
        #expect(volumes(balance.follow(from: 0, to: 1, volumes: [(1, 0)])) == [1: 0.5])
    }
}
