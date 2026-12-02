/// Works out which listeners to add and remove when the set of watched
/// objects changes. Kept separate from Core Audio so it can be unit tested.
public struct WatchSet<ID: Hashable>: Equatable {
    public var add: Set<ID>
    public var remove: Set<ID>

    public static func diff(watching current: Set<ID>, want desired: Set<ID>) -> WatchSet {
        WatchSet(add: desired.subtracting(current), remove: current.subtracting(desired))
    }
}
