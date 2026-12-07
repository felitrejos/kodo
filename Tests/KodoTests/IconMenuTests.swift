import AppKit
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct IconMenuTests {
    @Test func groupsAreListedWithTheCurrentOneChecked() {
        let model = PreviewData.model()
        let groups = items(of: IconMenu(model: model), under: "Groups")
        #expect(groups.prefix(model.rooms.groups.count).map(\.title) == model.rooms.groups.map(\.name))
        #expect(groups.filter { $0.state == .on }.map(\.title) == [model.rooms.group.name])
    }

    @Test func choosingAGroupSwitchesToIt() throws {
        let model = PreviewData.model()
        let iconMenu = IconMenu(model: model)
        let other = try #require(model.rooms.groups.last)
        choose(try #require(items(of: iconMenu, under: "Groups").first { $0.title == other.name }))
        #expect(model.rooms.group.id == other.id)
    }

    @Test func aGroupCanBeDeletedUntilItIsTheLastOne() throws {
        let model = PreviewData.model()
        let iconMenu = IconMenu(model: model)
        let delete = { try #require(self.items(of: iconMenu, under: "Groups").first { $0.title.hasPrefix("Delete") }) }
        #expect(iconMenu.validateMenuItem(try delete()))
        while model.rooms.groups.count > 1 {
            model.rooms.deleteGroup()
        }
        #expect(!iconMenu.validateMenuItem(try delete()))
    }

    @Test func theSyncItemTurnsSyncOffAndBackOn() throws {
        let model = PreviewData.model(isSyncOn: true)
        let iconMenu = IconMenu(model: model)
        choose(try #require(items(of: iconMenu).first { $0.title == "Turn Sync Off" }))
        #expect(!model.rooms.isSyncEnabled)
        choose(try #require(items(of: iconMenu).first { $0.title == "Turn Sync On" }))
        #expect(model.rooms.isSyncEnabled)
    }

    private func items(of iconMenu: IconMenu, under title: String? = nil) -> [NSMenuItem] {
        iconMenu.menuNeedsUpdate(iconMenu.menu)
        guard let title else {
            return iconMenu.menu.items
        }
        return iconMenu.menu.items.first { $0.title == title }?.submenu?.items ?? []
    }

    private func choose(_ item: NSMenuItem) {
        _ = (item.target as? NSObject)?.perform(item.action, with: item)
    }
}
