import CoreAudio
import Darwin
import Foundation

@main struct FitnessPlaybackAudioProbe {
    @available(macOS 14.2, *)
    static func main() async throws {
        setbuf(stdout, nil)
        let seconds = CommandLine.arguments.dropFirst().first.flatMap(Int.init) ?? 90
        let address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var prior = Set<pid_t>()
        for _ in 0..<(seconds * 10) {
            let active = Set(try processes(address).compactMap { id -> pid_t? in
                var running: UInt32 = 0
                var pid: pid_t = 0
                guard read(kAudioProcessPropertyIsRunningOutput, id, &running) == noErr, running != 0,
                      read(kAudioProcessPropertyPID, id, &pid) == noErr else { return nil }
                return pid
            })
            if active != prior {
                print("\(Date.now.timeIntervalSince1970) active output PIDs: \(active.sorted())")
                prior = active
            }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    @available(macOS 14.2, *)
    private static func processes(_ property: AudioObjectPropertyAddress) throws -> [AudioObjectID] {
        var address = property
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        let status = AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size)
        guard status == noErr else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        let result = ids.withUnsafeMutableBytes { bytes in
            guard let data = bytes.baseAddress else { return kAudioHardwareBadPropertySizeError }
            return AudioObjectGetPropertyData(system, &address, 0, nil, &size, data)
        }
        return result == noErr ? ids : []
    }

    private static func read<Value>(_ selector: AudioObjectPropertySelector, _ id: AudioObjectID,
                                    _ value: inout Value) -> OSStatus {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        return withUnsafeMutableBytes(of: &value) { bytes in
            var size = UInt32(bytes.count)
            guard let data = bytes.baseAddress else { return kAudioHardwareBadPropertySizeError }
            return AudioObjectGetPropertyData(id, &address, 0, nil, &size, data)
        }
    }
}
