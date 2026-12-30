/// The value made last, kept for as long as it is asked for with an equal key.
public struct Last<Key: Equatable, Value> {
    private var kept: (key: Key, value: Value)?

    public init() {}

    public mutating func value(for key: Key, make: () -> Value) -> Value {
        if let kept, kept.key == key { return kept.value }
        let value = make()
        kept = (key, value)
        return value
    }
}
