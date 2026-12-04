/// Bluetooth headphones play in full-quality stereo only while their mic
/// is off. Once a Mac uses the mic, they switch to a call profile and
/// playback drops to low-quality, often mono, audio (S-42).
public enum CallQuality {
    /// Whether the input is the mic of the headset that's playing the
    /// output, which is what lowers the sound.
    public static func headsetMicLowersPlayback(input: AudioDevice?, output: AudioDevice?) -> Bool {
        guard let input, let output, input.transport.isBluetooth, output.transport.isBluetooth else { return false }
        if let a = BluetoothBattery.address(of: input), let b = BluetoothBattery.address(of: output) {
            return a == b
        }
        // No readable address: the two halves of a headset share a name.
        return input.name == output.name
    }
}
