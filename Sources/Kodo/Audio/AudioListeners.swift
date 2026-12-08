import CoreAudio

/// Listens to the same properties on a changing set of audio objects, and says which object
/// changed, on the main actor.
@MainActor
final class AudioListeners {
    /// Called with the object whose property changed.
    var changed: (AudioObjectID) -> Void = { _ in }
    private let addresses: [AudioObjectPropertyAddress]
    private var blocks: [AudioObjectID: AudioObjectPropertyListenerBlock] = [:]

    init(_ addresses: [AudioObjectPropertyAddress]) {
        self.addresses = addresses
    }

    /// Listens to exactly `objects` from now on. Returns the ones it wasn't listening to
    /// before, which may have changed before their listener was in place.
    @discardableResult
    func listen(to objects: Set<AudioObjectID>) -> Set<AudioObjectID> {
        for object in blocks.keys where !objects.contains(object) {
            stopListening(to: object)
        }
        let added = objects.filter { blocks[$0] == nil }
        for object in added {
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.changed(object)
                }
            }
            for var address in addresses {
                AudioObjectAddPropertyListenerBlock(object, &address, .main, block)
            }
            blocks[object] = block
        }
        return added
    }

    private func stopListening(to object: AudioObjectID) {
        guard let block = blocks.removeValue(forKey: object) else {
            return
        }
        for var address in addresses {
            AudioObjectRemovePropertyListenerBlock(object, &address, .main, block)
        }
    }
}
