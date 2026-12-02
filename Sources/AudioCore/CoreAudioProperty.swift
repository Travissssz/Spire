import CoreAudio
import Foundation

/// A Core Audio call that returned an error status.
public struct CoreAudioError: Error, CustomStringConvertible {
    public let status: OSStatus
    public let operation: String

    public var description: String {
        // Many Core Audio codes are four printable characters, such as 'who?'.
        let bytes = withUnsafeBytes(of: status.bigEndian) { Array($0) }
        let text = bytes.allSatisfy { (32...126).contains($0) } ? " '\(String(decoding: bytes, as: UTF8.self))'" : ""
        return "\(operation) failed with status \(status)\(text)"
    }
}

func check(_ status: OSStatus, _ operation: String) throws {
    guard status == noErr else { throw CoreAudioError(status: status, operation: operation) }
}

func address(_ selector: AudioObjectPropertySelector,
             scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
}

/// Reads a fixed-size property value.
func readProperty<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, as initial: T) throws -> T {
    var addr = address(selector)
    var value = initial
    var size = UInt32(MemoryLayout<T>.size)
    try check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &value), "Read property \(selector)")
    return value
}

/// Reads an array property, such as a list of object IDs.
func readArrayProperty<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, element: T) throws -> [T] {
    var addr = address(selector)
    var size: UInt32 = 0
    try check(AudioObjectGetPropertyDataSize(object, &addr, 0, nil, &size), "Read size of property \(selector)")
    let count = Int(size) / MemoryLayout<T>.size
    guard count > 0 else { return [] }
    var values = [T](repeating: element, count: count)
    try check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &values), "Read property \(selector)")
    return Array(values.prefix(Int(size) / MemoryLayout<T>.size))
}

/// Reads a string property. Core Audio hands back a retained CFString.
func readStringProperty(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) throws -> String? {
    var addr = address(selector)
    var value: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    try check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &value), "Read string property \(selector)")
    return value?.takeRetainedValue() as String?
}
