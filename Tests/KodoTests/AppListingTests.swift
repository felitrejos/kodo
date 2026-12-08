import Foundation
import Testing

@Suite(.timeLimit(.minutes(1)))
struct AppListingTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    private func music(playing: Bool) -> AudioApp {
        AudioApp(id: "music", name: "Music", bundleURL: nil, processes: [], isPlaying: playing)
    }

    @Test func aChimeShorterThanAMomentGetsNoRow() {
        var listing = AppListing()
        listing.update([music(playing: true)], at: start)
        listing.update([music(playing: true)], at: start + 1)
        listing.update([music(playing: false)], at: start + 1.5)
        #expect(listing.listed.isEmpty)
    }

    @Test func playingForAMomentEarnsARow() {
        var listing = AppListing()
        listing.update([music(playing: true)], at: start)
        listing.update([music(playing: true)], at: start + AppListing.playingToBeListed)
        #expect(listing.listed == ["music"])
    }

    @Test func stoppingAfterPlayingForAMomentEarnsARow() {
        var listing = AppListing()
        listing.update([music(playing: true)], at: start)
        listing.update([music(playing: false)], at: start + AppListing.playingToBeListed + 1)
        #expect(listing.listed == ["music"])
    }

    @Test func anAppOnItsWayToARowSaysWhen() {
        var listing = AppListing()
        listing.update([music(playing: true)], at: start)
        #expect(listing.nextListing == start + AppListing.playingToBeListed)
        listing.update([music(playing: true)], at: start + AppListing.playingToBeListed)
        #expect(listing.nextListing == nil)
    }

    @Test func anAppPlayingLongerThanAPauseLastsKeepsItsRow() {
        var listing = AppListing()
        listing.update([music(playing: true)], at: start)
        listing.update([music(playing: true)], at: start + AppListing.playingToBeListed)
        listing.update([music(playing: true)], at: start + AppListing.pausedAppLinger * 2)
        #expect(listing.listed == ["music"])
    }

    @Test func anAppThatQuitsStartsAgainWhenItComesBack() {
        var listing = AppListing()
        listing.update([music(playing: true)], at: start)
        listing.update([], at: start + 1)
        listing.update([music(playing: true)], at: start + 1.5)
        listing.update([music(playing: true)], at: start + 3)
        #expect(listing.listed.isEmpty)
    }

    @Test func aPausedAppKeepsItsRowForAWhile() {
        var listing = AppListing(listing: ["music"], at: start)
        listing.update([music(playing: false)], at: start + AppListing.pausedAppLinger - 1)
        #expect(listing.listed == ["music"])
        listing.update([music(playing: false)], at: start + AppListing.pausedAppLinger)
        #expect(listing.listed.isEmpty)
    }
}
