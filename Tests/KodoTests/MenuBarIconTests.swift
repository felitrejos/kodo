import AppKit
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MenuBarIconTests {
    @Test func mutedShowsTheSlashedBarrel() throws {
        let images = try [false, true].map { muted in
            let button = NSStatusBarButton()
            MenuBarIcon.show(muted: muted, on: button)
            let image = try #require(button.image)
            #expect(image.isTemplate)
            return image.tiffRepresentation
        }
        #expect(images[0] != images[1])
    }
}
