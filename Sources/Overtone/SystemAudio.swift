import AudioToolbox
import CoreAudio
import Foundation
import os

private struct AudioReading {
    var frame = AudioFrame.silent
    var time: TimeInterval = 0
}

private final class AudioMeter {
    private var analyzer: AudioAnalyzer
    private let channels: Int
    private let reading = OSAllocatedUnfairLock(initialState: AudioReading())

    init(format: AudioStreamBasicDescription) {
        analyzer = AudioAnalyzer(sampleRate: format.mSampleRate)
        channels = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0
            ? max(1, Int(format.mChannelsPerFrame)) : 1
    }

    func receive(_ buffers: UnsafePointer<AudioBufferList>) {
        let buffer = buffers.pointee.mBuffers
        guard let bytes = buffer.mData, buffer.mDataByteSize > 0 else { return }
        let samples = UnsafeBufferPointer(start: bytes.assumingMemoryBound(to: Float.self),
                                          count: Int(buffer.mDataByteSize) / MemoryLayout<Float>.stride)
        let frame = analyzer.ingest(samples, channels: channels)
        let now = ProcessInfo.processInfo.systemUptime
        _ = reading.withLockIfAvailable { $0 = AudioReading(frame: frame, time: now) }
    }

    func sample(at uptime: TimeInterval) -> AudioFrame {
        let latest = reading.withLock { $0 }
        return latest.frame.fading(after: uptime - latest.time)
    }
}

final class SystemAudioTap: @unchecked Sendable {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var procedure: AudioDeviceIOProcID?
    private var meter: AudioMeter?
    private var isRunning = false

    static func open() throws -> SystemAudioTap {
        let capture = SystemAudioTap()
        try capture.start()
        return capture
    }

    func sample(at uptime: TimeInterval) -> AudioFrame {
        meter?.sample(at: uptime) ?? .silent
    }

    deinit { stop() }

    private func start() throws {
        let excluded = Self.currentProcessObject().map { [$0] } ?? []
        let description = CATapDescription(monoGlobalTapButExcludeProcesses: excluded)
        description.name = "Overtone"
        description.isPrivate = true
        description.muteBehavior = .unmuted
        try require(AudioHardwareCreateProcessTap(description, &tap), operation: "tap")

        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        try require(AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format), operation: "format")
        guard format.mFormatID == kAudioFormatLinearPCM, format.mBitsPerChannel == 32,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mSampleRate > 0 else {
            throw TapError(operation: "format", code: kAudioDeviceUnsupportedFormatError)
        }

        let properties: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Overtone · System Audio",
            kAudioAggregateDeviceUIDKey: "app.overtone.capture." + UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapListKey: [
                [kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]
            ]
        ]
        try require(AudioHardwareCreateAggregateDevice(properties as CFDictionary, &device), operation: "device")

        let meter = AudioMeter(format: format)
        self.meter = meter
        try require(AudioDeviceCreateIOProcIDWithBlock(&procedure, device, nil) { _, input, _, _, _ in
            meter.receive(input)
        }, operation: "callback")
        guard let procedure else { throw TapError(operation: "callback", code: kAudioHardwareUnspecifiedError) }
        try require(AudioDeviceStart(device, procedure), operation: "start")
        isRunning = true
    }

    private func stop() {
        if let procedure {
            if isRunning { AudioDeviceStop(device, procedure) }
            AudioDeviceDestroyIOProcID(device, procedure)
        }
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
    }

    private func require(_ code: OSStatus, operation: String) throws {
        if code != noErr { throw TapError(operation: operation, code: code) }
    }

    private static func currentProcessObject() -> AudioObjectID? {
        var pid = ProcessInfo.processInfo.processIdentifier
        var result = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        let code = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
            UInt32(MemoryLayout<pid_t>.size), &pid, &size, &result)
        return code == noErr && result != kAudioObjectUnknown ? result : nil
    }

    struct TapError: LocalizedError {
        let operation: String
        let code: OSStatus
        var errorDescription: String? { "Core Audio · \(operation) · \(code)" }
    }
}
