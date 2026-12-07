/// Which output a "cycle outputs" shortcut moves to next (S-61).
public enum OutputCycle {
    /// The cycle order: connected ranked outputs in rank order, then the
    /// other connected outputs as listed, without ignored devices. The
    /// device after `current` in that order, wrapping round; nil when
    /// there's nowhere else to go.
    public static func next(
        after current: String?,
        devices: [AudioDevice],
        priorities: Priorities,
        ignored: Priorities = Priorities()
    ) -> AudioDevice? {
        let outputs = devices.filter { $0.canBeDefault(.output) && !ignored.output.contains($0.uid) }
        let ranked = priorities.output.compactMap { uid in outputs.first { $0.uid == uid } }
        let order = ranked + outputs.filter { !priorities.output.contains($0.uid) }
        guard !order.isEmpty else { return nil }
        guard let index = order.firstIndex(where: { $0.uid == current }) else { return order.first }
        let next = order[(index + 1) % order.count]
        return next.uid == current ? nil : next
    }
}
