import Foundation

struct AudioFrame: Equatable {
    var level: Double
    var bass: Double
    var pulse: Double

    static let silent = AudioFrame(level: 0, bass: 0, pulse: 0)

    func fading(after gap: Double) -> AudioFrame {
        let elapsed = max(0, gap - 0.05)
        return AudioFrame(
            level: level * exp(-elapsed / 0.20),
            bass: bass * exp(-elapsed / 0.16),
            pulse: pulse * exp(-elapsed / 0.14)
        )
    }
}

struct AudioAnalyzer {
    private let sampleRate: Double
    private let lowCoefficient: Double
    private let dcCoefficient: Double
    private var low: Double = 0
    private var dc: Double = 0
    private var previousBass: Double = 0
    private var bassFloor: Double = 0.014
    private var sinceHit: Double = 1
    private var frame = AudioFrame.silent

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        lowCoefficient = 1 - exp(-2 * .pi * 145 / sampleRate)
        dcCoefficient = 1 - exp(-2 * .pi * 38 / sampleRate)
    }

    mutating func ingest(_ samples: UnsafeBufferPointer<Float>, channels: Int = 1) -> AudioFrame {
        let frames = samples.count / channels
        guard frames > 0 else { return frame }

        var power: Double = 0
        var bassPower: Double = 0
        for index in stride(from: 0, to: frames * channels, by: channels) {
            var mix: Double = 0
            for channel in 0..<channels {
                let sample = Double(samples[index + channel])
                if sample.isFinite {
                    power += sample * sample
                    mix += sample
                }
            }
            mix /= Double(channels)
            dc += dcCoefficient * (mix - dc)
            low += lowCoefficient * (mix - dc - low)
            bassPower += low * low
        }

        let elapsed = Double(frames) / sampleRate
        let rms = (power / Double(frames * channels)).squareRoot()
        let bass = (bassPower / Double(frames)).squareRoot()
        sinceHit += elapsed
        frame.pulse *= exp(-elapsed / 0.14)
        if bass > max(0.016, bassFloor * 1.48),
           bass > previousBass * 1.12 + 0.003, sinceHit >= 0.13 {
            frame.pulse = min(1, 0.55 + bass * 4)
            sinceHit = 0
        }

        bassFloor += (1 - exp(-elapsed / 0.50)) * (bass - bassFloor)
        previousBass = bass
        let level = min(1, max(0, rms - 0.002) * 4.5)
        frame.level += (1 - exp(-elapsed / (level > frame.level ? 0.013 : 0.18))) * (level - frame.level)
        frame.bass += (1 - exp(-elapsed / 0.075)) * (min(1, bass * 5) - frame.bass)
        return frame
    }
}
