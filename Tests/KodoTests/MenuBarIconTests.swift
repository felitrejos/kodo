import AppKit
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MenuBarIconTests {
    @Test func onlyMutedShowsTheSlashAndOnlyDimmedLooksOff() throws {
        let images = try [MenuBarIcon.Style.solid, .dimmed, .muted].map { style in
            let button = NSStatusBarButton()
            MenuBarIcon.show(style, on: button)
            #expect(button.appearsDisabled == (style == .dimmed))
            let image = try #require(button.image)
            #expect(image.isTemplate)
            return image.tiffRepresentation
        }
        #expect(images[0] == images[1])
        #expect(images[0] != images[2])
    }
}
