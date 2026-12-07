/// Your order for one kind of device, speakers or mics, best first. When a device connects
/// or leaves, the Mac switches to the highest one still connected.
///
/// The list remembers every device it has seen, connected or not, so a device keeps its
/// place while it's away. Devices are known by their UID, which stays the same across
/// reconnects and reboots.
public struct DeviceRanking: Codable, Equatable, Sendable {
    /// One device in the list.
    public struct Entry: Codable, Equatable, Sendable {
        /// The device's UID.
        public let uid: String
        /// The name the device had when it was last seen, to show while it's away.
        public var name: String
        /// Whether the Mac should never switch to this device on its own.
        public var neverUse = false
    }

    /// Whether the list chooses for you. A new list is off, and while it's off ``best(among:)``
    /// picks nothing.
    public var isOn = false
    /// Every device seen, in your order, best first.
    public private(set) var entries: [Entry] = []

    public init() {}

    /// Adds devices the list hasn't seen to the bottom, and updates the names of the ones it
    /// has. Returns whether the list changed.
    public mutating func learn(_ devices: [(uid: String, name: String)]) -> Bool {
        var changed = false
        for device in devices {
            if let index = entries.firstIndex(where: { $0.uid == device.uid }) {
                if entries[index].name != device.name {
                    entries[index].name = device.name
                    changed = true
                }
            } else {
                entries.append(Entry(uid: device.uid, name: device.name))
                changed = true
            }
        }
        return changed
    }

    /// Moves the devices at `offsets` so they sit before the one at `destination`, the way a
    /// dragged list row moves.
    public mutating func move(fromOffsets offsets: Set<Int>, toOffset destination: Int) {
        let moving = offsets.sorted().map { entries[$0] }
        let before = destination - offsets.filter { $0 < destination }.count
        entries = entries.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        entries.insert(contentsOf: moving, at: before)
    }

    /// Marks a device as one the Mac should never switch to on its own, or clears the mark.
    public mutating func setNeverUse(_ neverUse: Bool, for uid: String) {
        guard let index = entries.firstIndex(where: { $0.uid == uid }) else {
            return
        }
        entries[index].neverUse = neverUse
    }

    /// Takes a device off the list. If it connects again, it joins the bottom.
    public mutating func forget(_ uid: String) {
        entries.removeAll { $0.uid == uid }
    }

    /// The UID of the highest device in `connected` that isn't marked never-use, or nil when
    /// none is or the list is off.
    public func best(among connected: Set<String>) -> String? {
        guard isOn else {
            return nil
        }
        return entries.first { connected.contains($0.uid) && !$0.neverUse }?.uid
    }
}
