import Foundation

enum AudioAnalysisTests {
    static func testBassOnsetRegistersAndSilenceFadesToBlack() throws {
        let sampleRate = 48_000.0
        var analyzer = AudioAnalyzer(sampleRate: sampleRate)
        let quiet = [Float](repeating: 0, count: 480)
        for _ in 0..<28 {
            _ = quiet.withUnsafeBufferPointer { analyzer.ingest($0) }
        }
        let chunk: [Float] = (0..<480).map { Float(0.23 * sin(2 * Double.pi * 80 * Double($0) / sampleRate)) }
        let beat = chunk.withUnsafeBufferPointer { analyzer.ingest($0) }
        try greaterThan(beat.pulse, 0.5)
        try greaterThan(beat.level, 0.04)

        var faded = beat
        for _ in 0..<180 {
            faded = quiet.withUnsafeBufferPointer { analyzer.ingest($0) }
        }
        try lessThan(faded.level, 0.01)
        try lessThan(faded.pulse, 0.01)
    }

    static func testTrebleAloneDoesNotTriggerBassPulse() throws {
        let sampleRate = 48_000.0
        var analyzer = AudioAnalyzer(sampleRate: sampleRate)
        let chunk: [Float] = (0..<480).map { Float(0.2 * sin(2 * Double.pi * 5_000 * Double($0) / sampleRate)) }
        let frame = chunk.withUnsafeBufferPointer { analyzer.ingest($0) }
        try greaterThan(frame.level, 0.04)
        try lessThan(frame.pulse, 0.1)
    }
}
