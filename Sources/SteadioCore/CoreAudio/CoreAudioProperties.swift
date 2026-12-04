import CoreAudio

// Thin, typed wrappers around CoreAudio's C property API
// (AudioObjectGetPropertyData and friends), so the rest of the code never
// deals with raw pointers and byte sizes.

let systemObject = AudioObjectID(kAudioObjectSystemObject)

func propertyAddress(
    _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
}

func check(_ status: OSStatus, _ operation: String) throws {
    guard status == noErr else { throw AudioSystemError.coreAudio(operation: operation, status: status) }
}

/// Read a fixed-size value, such as a UInt32 or an AudioObjectID.
func readValue<T: BitwiseCopyable>(
    _ object: AudioObjectID,
    _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
    initial: T,
    operation: String
) throws -> T {
    var address = propertyAddress(selector, scope: scope)
    var value = initial
    var size = UInt32(MemoryLayout<T>.size)
    try check(AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value), operation)
    return value
}

/// Read a CFString property such as a name or UID.
func readString(
    _ object: AudioObjectID,
    _ selector: AudioObjectPropertySelector,
    operation: String
) throws -> String {
    var address = propertyAddress(selector)
    var value: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    try check(AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value), operation)
    // CoreAudio hands back a +1 reference that the caller owns.
    guard let string = value?.takeRetainedValue() else {
        throw AudioSystemError.coreAudio(operation: operation, status: kAudioHardwareUnspecifiedError)
    }
    return string as String
}

/// Read a variable-length array of object IDs, such as the device list.
func readObjectIDs(
    _ object: AudioObjectID,
    _ selector: AudioObjectPropertySelector,
    operation: String
) throws -> [AudioObjectID] {
    var address = propertyAddress(selector)
    var size: UInt32 = 0
    try check(AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size), operation)
    var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.stride)
    try check(AudioObjectGetPropertyData(object, &address, 0, nil, &size, &ids), operation)
    // The list can shrink between the two calls if a device disconnects.
    return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.stride))
}

/// Total channels a device has in one direction, from its stream configuration.
/// Returns 0 when the device has none, or can't be read.
func channelCount(_ device: AudioObjectID, scope: AudioObjectPropertyScope) -> Int {
    var address = propertyAddress(kAudioDevicePropertyStreamConfiguration, scope: scope)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size > 0 else { return 0 }

    let raw = UnsafeMutableRawPointer.allocate(
        byteCount: Int(size),
        alignment: MemoryLayout<AudioBufferList>.alignment
    )
    defer { raw.deallocate() }
    guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, raw) == noErr else { return 0 }

    let buffers = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
    return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
}
