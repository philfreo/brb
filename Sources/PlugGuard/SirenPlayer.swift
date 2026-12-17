import AVFoundation

/// Plays a loud, synthesized two-tone sweeping siren on a loop.
@MainActor
final class SirenPlayer {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
    private lazy var buffer: AVAudioPCMBuffer = Self.makeSiren(format: format)
    private var configObserver: NSObjectProtocol?
    private(set) var isPlaying = false

    init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        // If the output device changes (headphones pulled, we switch to the
        // built-in speakers, wake from sleep), the engine stops: restart it.
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isPlaying else { return }
                self.isPlaying = false
                self.start()
            }
        }
    }

    func start() {
        guard !isPlaying else { return }
        isPlaying = true
        engine.mainMixerNode.outputVolume = 1.0
        do {
            if !engine.isRunning { try engine.start() }
        } catch {
            NSLog("PlugGuard: audio engine failed to start: \(error)")
        }
        player.stop()
        player.scheduleBuffer(buffer, at: nil, options: .loops)
        player.play()
    }

    /// Restart after wake, in case the engine was torn down while asleep.
    func restartIfNeeded() {
        guard isPlaying else { return }
        if !engine.isRunning || !player.isPlaying {
            isPlaying = false
            start()
        }
    }

    func stop() {
        isPlaying = false
        player.stop()
        engine.stop()
    }

    /// One second of a siren sweeping 650 Hz -> 1550 Hz -> 650 Hz, soft-clipped
    /// toward a square wave so it is as loud and harsh as possible.
    private static func makeSiren(format: AVAudioFormat) -> AVAudioPCMBuffer {
        let sampleRate = format.sampleRate
        let frames = AVAudioFrameCount(sampleRate) // 1 s, loops seamlessly
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        let left = buffer.floatChannelData![0]
        let right = buffer.floatChannelData![1]
        var phase = 0.0
        for i in 0..<Int(frames) {
            let t = Double(i) / sampleRate               // 0..<1
            let tri = t < 0.5 ? t * 2 : (1 - t) * 2       // 0 -> 1 -> 0
            let freq = 650 + 900 * tri
            phase += 2 * .pi * freq / sampleRate
            if phase > 2 * .pi { phase -= 2 * .pi }
            let sample = Float(tanh(4 * sin(phase)) * 0.95)
            left[i] = sample
            right[i] = sample
        }
        return buffer
    }
}
