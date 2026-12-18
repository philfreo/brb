import CoreAudio
import Foundation

/// Thin wrapper over the CoreAudio HAL for output device, volume and mute.
enum SystemAudio {
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    private static func address(
        _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        _ element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    static var defaultOutputDevice: AudioDeviceID? {
        var addr = address(kAudioHardwarePropertyDefaultOutputDevice)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &id)
        return status == noErr && id != 0 ? id : nil
    }

    static func setDefaultOutputDevice(_ id: AudioDeviceID) {
        var addr = address(kAudioHardwarePropertyDefaultOutputDevice)
        var value = id
        AudioObjectSetPropertyData(system, &addr, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &value)
    }

    static func allDevices() -> [AudioDeviceID] {
        var addr = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    static func hasOutput(_ id: AudioDeviceID) -> Bool {
        var addr = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr && size > 0
    }

    static func transportType(_ id: AudioDeviceID) -> UInt32 {
        var addr = address(kAudioDevicePropertyTransportType)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value)
        return value
    }

    static func name(_ id: AudioDeviceID) -> String {
        var addr = address(kAudioObjectPropertyName)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var result = ""
        var cfName: Unmanaged<CFString>?
        let status = withUnsafeMutablePointer(to: &cfName) { ptr in
            AudioObjectGetPropertyData(id, &addr, 0, nil, &size, ptr)
        }
        if status == noErr, let cfName { result = cfName.takeRetainedValue() as String }
        return result
    }

    /// The Mac's internal speakers, if it has them.
    static func builtInSpeakers() -> AudioDeviceID? {
        let builtIn = allDevices().filter {
            transportType($0) == kAudioDeviceTransportTypeBuiltIn && hasOutput($0)
        }
        return builtIn.first(where: { name($0).localizedCaseInsensitiveContains("speaker") }) ?? builtIn.first
    }

    private static let elements: [AudioObjectPropertyElement] = [kAudioObjectPropertyElementMain, 1, 2]

    private static func isSettable(_ id: AudioDeviceID, _ addr: inout AudioObjectPropertyAddress) -> Bool {
        guard AudioObjectHasProperty(id, &addr) else { return false }
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(id, &addr, &settable) == noErr && settable.boolValue
    }

    static func volume(_ id: AudioDeviceID) -> Float32? {
        for element in elements {
            var addr = address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, element)
            guard AudioObjectHasProperty(id, &addr) else { continue }
            var value: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr { return value }
        }
        return nil
    }

    static func setVolume(_ volume: Float32, _ id: AudioDeviceID) {
        for element in elements {
            var addr = address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, element)
            guard isSettable(id, &addr) else { continue }
            var value = volume
            AudioObjectSetPropertyData(id, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
        }
    }

    static func isMuted(_ id: AudioDeviceID) -> Bool? {
        var addr = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput)
        guard AudioObjectHasProperty(id, &addr) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value != 0
    }

    static func setMuted(_ muted: Bool, _ id: AudioDeviceID) {
        for element in elements {
            var addr = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput, element)
            guard isSettable(id, &addr) else { continue }
            var value: UInt32 = muted ? 1 : 0
            AudioObjectSetPropertyData(id, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        }
    }
}

/// While running, keeps the output at full volume, unmuted, and (optionally)
/// on the built-in speakers. Restores the previous state on `stop()`.
@MainActor
final class VolumeEnforcer {
    private var timer: Timer?
    private var savedDevice: AudioDeviceID?
    private var savedVolume: Float32?
    private var savedMute: Bool?
    private var forceBuiltIn = false

    func start(forceBuiltInSpeakers: Bool) {
        guard timer == nil else { return }
        forceBuiltIn = forceBuiltInSpeakers
        savedDevice = SystemAudio.defaultOutputDevice
        let target = (forceBuiltIn ? SystemAudio.builtInSpeakers() : nil) ?? savedDevice
        if let target {
            savedVolume = SystemAudio.volume(target)
            savedMute = SystemAudio.isMuted(target)
        }
        enforce()
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.enforce() }
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func enforce() {
        if forceBuiltIn, let speakers = SystemAudio.builtInSpeakers(),
           SystemAudio.defaultOutputDevice != speakers {
            SystemAudio.setDefaultOutputDevice(speakers)
        }
        guard let device = SystemAudio.defaultOutputDevice else { return }
        SystemAudio.setMuted(false, device)
        SystemAudio.setVolume(1.0, device)
    }

    func stop() {
        guard timer != nil else { return }
        timer?.invalidate()
        timer = nil
        if let current = SystemAudio.defaultOutputDevice {
            if let savedVolume { SystemAudio.setVolume(savedVolume, current) }
            if let savedMute { SystemAudio.setMuted(savedMute, current) }
        }
        if let savedDevice, savedDevice != SystemAudio.defaultOutputDevice {
            SystemAudio.setDefaultOutputDevice(savedDevice)
        }
        savedDevice = nil; savedVolume = nil; savedMute = nil
    }
}
