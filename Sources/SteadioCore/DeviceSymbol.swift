import Foundation

/// SF Symbol names that picture an output device, most specific first.
///
/// The caller uses the first one the system has: newer symbols such as
/// `airpods.gen4` don't exist on older macOS, so every list ends with a
/// symbol that always does.
public func symbolNames(forOutput device: AudioDevice?) -> [String] {
    guard let device else { return ["speaker.slash"] }
    let name = device.name.lowercased()
    func has(_ word: String) -> Bool { name.contains(word) }

    // Names first: they say what the thing is better than the transport.
    if has("airpods max") { return ["airpodsmax", "headphones"] }
    if has("airpods pro") { return ["airpodspro", "airpods", "headphones"] }
    if has("airpods") { return ["airpods.gen4", "airpods.gen3", "airpods", "headphones"] }
    if has("beats") { return ["beats.headphones", "headphones"] }
    if has("headphone") || has("headset") || has("earbud") || has("buds") {
        return ["headphones"]
    }

    switch device.transport {
    case .builtIn:
        // The Mac's own speakers, or headphones in the jack.
        return [has("headphone") ? "headphones" : "laptopcomputer", "speaker.wave.2"]
    // HDMI and DisplayPort audio is always a display; Thunderbolt only
    // when it says so (Studio Display), otherwise it's an interface.
    case .hdmi, .displayPort:
        return ["display", "speaker.wave.2"]
    case .thunderbolt where has("display") || has("monitor"):
        return ["display", "speaker.wave.2"]
    case .airPlay:
        return ["airplayaudio", "speaker.wave.2"]
    case .bluetooth, .bluetoothLE:
        return ["headphones"]
    case .usb, .thunderbolt, .pci, .fireWire:
        return ["hifispeaker", "speaker.wave.2"]
    case .virtual, .aggregate:
        return ["waveform", "speaker.wave.2"]
    case .continuityCamera, .unknown:
        return ["speaker.wave.2"]
    }
}

/// SF Symbol names that picture an input device, most specific first.
///
/// A mic that's part of something recognisable is pictured as that thing:
/// the Mac's own mic as the Mac, AirPods as AirPods, an iPhone as an
/// iPhone. Only standalone mics get a microphone.
public func symbolNames(forInput device: AudioDevice?) -> [String] {
    guard let device else { return ["mic.slash"] }
    let name = device.name.lowercased()
    if name.contains("airpods") || name.contains("beats")
        || name.contains("headphone") || name.contains("headset") || name.contains("buds") {
        // The same picture as the headset's output half.
        return symbolNames(forOutput: device)
    }
    switch device.transport {
    case .builtIn:
        return ["laptopcomputer", "mic.fill"]
    case .continuityCamera:
        return ["iphone", "mic.fill"]
    case .bluetooth, .bluetoothLE:
        return ["headphones"]
    case .hdmi, .displayPort, .thunderbolt:
        // Studio Display and similar have a mic in the display.
        return name.contains("display") || name.contains("camera") ? ["display", "mic.fill"] : ["mic.fill"]
    case .virtual, .aggregate:
        return ["waveform", "mic.fill"]
    default:
        return ["mic.fill"]
    }
}
