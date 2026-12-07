/// The first-run setup (S-62): suggest a mic and an output, then turn the
/// choices into a ranking.
public enum Onboarding {
    /// The mic to keep: the Mac's own first, then a USB or other wired
    /// mic. Never a Bluetooth headset (it lowers sound quality, S-42),
    /// an iPhone or a virtual device.
    public static func suggestedMic(in devices: [AudioDevice]) -> AudioDevice? {
        let mics = devices.filter { $0.canBeDefault(.input) }
        return mics.first { $0.transport == .builtIn }
            ?? mics.first { ![.bluetooth, .bluetoothLE, .continuityCamera, .virtual, .aggregate].contains($0.transport) }
    }

    /// Where sound should go first: Bluetooth headphones if any are
    /// connected, as people usually want them when they're on. Otherwise
    /// nothing: ranking only the speakers would pull sound off headphones
    /// that connect later, so macOS keeps deciding until you rank more.
    public static func suggestedOutput(in devices: [AudioDevice]) -> AudioDevice? {
        devices.filter { $0.canBeDefault(.output) }.first { $0.transport.isBluetooth }
    }

    /// Settings after setup. The chosen output goes first and the Mac's
    /// speakers second, so sound has somewhere to go when the first one
    /// is away. The mic is ranked alone. Nil choices leave that role to
    /// macOS.
    public static func apply(mic: AudioDevice?, output: AudioDevice?, devices: [AudioDevice], to settings: Settings) -> Settings {
        var settings = settings
        if let mic {
            settings.rank(mic, for: .input)
            settings.priorities.moveToTop(mic.uid, for: .input)
        }
        if let output {
            settings.rank(output, for: .output)
            settings.priorities.moveToTop(output.uid, for: .output)
            if output.transport != .builtIn,
               let speakers = devices.first(where: { $0.transport == .builtIn && $0.supports(.output) }) {
                settings.rank(speakers, for: .output)
            }
        }
        settings.setUpDone = true
        return settings
    }
}
