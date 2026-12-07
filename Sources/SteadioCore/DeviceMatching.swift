import Foundation

public enum DeviceMatchError: Error, Equatable, CustomStringConvertible {
    case noMatch(query: String, role: DefaultRole)
    case ambiguous(query: String, candidates: [String])

    public var description: String {
        switch self {
        case let .noMatch(query, role):
            "no \(role.direction.rawValue) device matches '\(query)'"
        case let .ambiguous(query, candidates):
            "'\(query)' matches several devices: \(candidates.joined(separator: ", ")). Be more specific or use a UID."
        }
    }
}

/// Find the device a person means, for a given role.
///
/// Tries, in order: exact UID, exact name (ignoring case), then a unique
/// part of the name. Only devices that can fill the role are considered,
/// which matters for Bluetooth headsets: their input and output halves
/// share a name, so "AirPods" as an output means the output half.
public func findDevice(
    _ query: String,
    in devices: [AudioDevice],
    for role: DefaultRole
) -> Result<AudioDevice, DeviceMatchError> {
    let query = query.trimmingCharacters(in: .whitespaces)
    let candidates = devices.filter { $0.supports(role.direction) }

    if let byUID = candidates.first(where: { $0.uid == query }) {
        return .success(byUID)
    }

    let exact = candidates.filter { $0.name.caseInsensitiveCompare(query) == .orderedSame }
    if exact.count == 1 { return .success(exact[0]) }
    if exact.count > 1 { return .failure(.ambiguous(query: query, candidates: exact.map(\.uid))) }

    let partial = candidates.filter { $0.name.localizedCaseInsensitiveContains(query) }
    switch partial.count {
    case 1: return .success(partial[0])
    case 0: return .failure(.noMatch(query: query, role: role))
    default:
        // Names tell them apart unless two are the same; then only UIDs do.
        let names = partial.map(\.name)
        let distinct = Set(names).count == names.count
        return .failure(.ambiguous(query: query, candidates: distinct ? names : partial.map(\.uid)))
    }
}
