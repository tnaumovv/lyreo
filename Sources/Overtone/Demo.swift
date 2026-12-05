import AVFoundation
import Foundation

enum OvertoneDemo {
    static let duration = 27.2
    static let beat = 0.68
    static let metadata = TrackMetadata(title: "Тёплый шум", artist: "Обертон · демо", album: "")
    static let track = Track(id: "demo", metadata: metadata, duration: duration)
    static let lyrics = LyricSheet.parseLRC("""
        [00:00.68]<00:00.68>Город <00:01.23>тонет <00:01.92>в <00:02.03>тишине<00:03.14>
        [00:04.08]<00:04.08>Ночь <00:04.52>дышит <00:05.36>в <00:05.53>такт<00:06.56>
        [00:07.48]<00:07.48>Тёплый <00:08.02>шум <00:08.62>над <00:08.94>нами<00:10.42>
        [00:10.88]<00:10.88>Свет <00:11.45>скользит <00:12.06>по <00:12.26>рукам<00:13.42>
        [00:14.28]<00:14.28>Пока <00:14.71>огни <00:15.55>не <00:15.88>погасли<00:17.13>
        [00:17.68]<00:17.68>Мы <00:18.10>останемся <00:19.03>здесь<00:20.20>
        [00:21.08]<00:21.08>На <00:21.51>глубине <00:22.28>этой <00:23.01>ночи<00:24.72>
        [00:25.72]
        """)

    static func frame(at position: Double) -> AudioFrame {
        let phase = position.truncatingRemainder(dividingBy: beat)
        let pulse = exp(-phase / 0.122)
        return AudioFrame(level: 0.20 + pulse * 0.30, bass: 0.11 + pulse * 0.44, pulse: pulse * 0.81)
    }

    static func makePlayer() -> AVAudioPlayer? {
        let player = try? AVAudioPlayer(data: audioData, fileTypeHint: AVFileType.wav.rawValue)
        player?.numberOfLoops = -1
        player?.volume = 0.36
        player?.prepareToPlay()
        return player
    }

    private static let audioData = makeAudioData()
    private static let chords: [[Double]] = [
        [110, 130.81, 164.81], [87.31, 110, 130.81],
        [130.81, 164.81, 196], [98, 123.47, 146.83]
    ]

    private static func makeAudioData() -> Data {
        let rate: UInt32 = 22_050
        let count = Int(Double(rate) * duration)
        let byteCount = UInt32(count * MemoryLayout<Int16>.size)
        var data = Data(capacity: 44 + Int(byteCount))
        func append<T: FixedWidthInteger>(_ value: T) {
            var littleEndian = value.littleEndian
            withUnsafeBytes(of: &littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(Data("RIFF".utf8))
        append(36 + byteCount)
        data.append(Data("WAVEfmt ".utf8))
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(rate)
        append(rate * 2)
        append(UInt16(2))
        append(UInt16(16))
        data.append(Data("data".utf8))
        append(byteCount)

        for sample in 0..<count {
            let time = Double(sample) / Double(rate)
            append(synthesizeSample(at: time))
        }
        return data
    }

    private static func synthesizeSample(at time: Double) -> Int16 {
        let beatIndex = Int(time / beat)
        let elapsed = time.truncatingRemainder(dividingBy: beat)
        let kickBend = 3.8 * (1 - exp(-elapsed / 0.025))
        let kickAttack = min(1, elapsed / 0.003)
        let kick = wave(49 * elapsed + kickBend) * exp(-elapsed / 0.065) * kickAttack

        let chord = chords[beatIndex / 4 % chords.count]
        let pitch = chord[beatIndex % chord.count] * 2
        let overtones = wave(pitch * elapsed) + 0.22 * wave(2 * pitch * elapsed)
        let pluck = overtones * exp(-elapsed / 0.24) * min(1, elapsed / 0.012)

        let fade = min(1, time / 0.12, (duration - time) / 0.28)
        return Int16((kick * 0.47 + pluck * 0.26) * fade * 24_000)
    }

    private static func wave(_ cycles: Double) -> Double { sin(2 * Double.pi * cycles) }
}
