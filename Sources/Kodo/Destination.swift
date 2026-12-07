/// Where an app's sound goes: wherever Kodo plays, or one speaker of your choosing.
enum Destination: Hashable {
    case kodo
    case device(uid: String)
}
