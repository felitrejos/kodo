import AppIntents
import Foundation

/// A saved scene, as Shortcuts and Spotlight list it.
struct SceneEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Scene"
    static let defaultQuery = SceneQuery()

    let id: UUID
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    init(_ scene: SavedScene) {
        id = scene.id
        name = scene.name
    }
}

struct SceneQuery: EntityQuery {
    @Dependency private var model: KodoModel

    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [SceneEntity] {
        model.scenes.scenes.filter { identifiers.contains($0.id) }.map(SceneEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [SceneEntity] {
        model.scenes.scenes.map(SceneEntity.init)
    }
}

/// Switches Kodo to a saved scene.
struct ApplySceneIntent: AppIntent {
    static let title: LocalizedStringResource = "Apply Scene"
    static let description = IntentDescription("Switches Kodo to a scene you saved: its group of speakers, Speaker Sync, app volumes and mic.")

    @Parameter(title: "Scene")
    var scene: SceneEntity

    @Dependency private var model: KodoModel

    static var parameterSummary: some ParameterSummary {
        Summary("Apply \(\.$scene)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        model.scenes.apply(scene.id)
        return .result()
    }
}

/// Puts Apply Scene in Spotlight and Siri, once for each saved scene.
struct KodoShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ApplySceneIntent(),
            phrases: ["Apply \(\.$scene) in \(.applicationName)", "Switch \(.applicationName) to \(\.$scene)"],
            shortTitle: "Apply Scene",
            systemImageName: "theatermasks")
    }
}
