import Foundation

@main
struct CoreChecks {
    static func main() {
        let checks: [(String, () throws -> Void)] = [
            ("LRC offsets, duplicate times and breaks", PlaybackTests.testLRCOrdersRepeatedLinesAppliesOffsetAndPreservesInstrumentalBreak),
            ("Lyricsfile timing, inferred ends and gaps", PlaybackTests.testLyricsfileUsesWordTimesAndRespectsGaps),
            ("Enhanced LRC word timing", PlaybackTests.testEnhancedLRCActivatesPreciselyAtWordTimes),
            ("31 unique lyric styles and saved selection", LyricPresentationTests.catalogHas31DistinctStyles),
            ("Lyric scene timing, instrumental gaps and seeks", LyricPresentationTests.usesRealWordTimingAndKeepsInstrumentalGaps),
            ("Estimated word timing preserves exact words and breaks", LyricPresentationTests.estimatesWordsOnlyInUntimedLines),
            ("Playback rate, pause and seek", PlaybackTests.testPositionFollowsSpeedPauseAndSeek),
            ("YouTube titles preserve version metadata", PlaybackTests.testYouTubeTitlesRemoveVideoLabelsButKeepVersionNames),
            ("Bass pulses and fades after silence", AudioAnalysisTests.testBassOnsetRegistersAndSilenceFadesToBlack),
            ("High frequencies avoid false bass pulses", AudioAnalysisTests.testTrebleAloneDoesNotTriggerBassPulse)
        ]
        var failures = 0
        for (name, test) in checks {
            do {
                try test()
                print("PASS  \(name)")
            } catch {
                failures += 1
                print("FAIL  \(name) — \(error)")
            }
        }
        print("\(checks.count - failures)/\(checks.count) checks passed")
        if failures > 0 { exit(1) }
    }
}

private struct Failure: Error, CustomStringConvertible {
    let description: String
}

func check(_ condition: @autoclosure () -> Bool, _ context: String = "unexpected value", line: UInt = #line) throws {
    if !condition() { throw Failure(description: "\(context), line \(line)") }
}

func unwrap<T>(_ value: T?, line: UInt = #line) throws -> T {
    guard let value else { throw Failure(description: "missing value, line \(line)") }
    return value
}

func equal<T: Equatable>(_ actual: T, _ expected: T, line: UInt = #line) throws {
    try check(actual == expected, "expected \(expected), got \(actual)", line: line)
}

func equal(_ actual: Double, _ expected: Double, accuracy: Double, line: UInt = #line) throws {
    try check(abs(actual - expected) <= accuracy, "expected \(expected), got \(actual)", line: line)
}

func isNil<T>(_ actual: T?, line: UInt = #line) throws {
    try check(actual == nil, "expected no value", line: line)
}

func greaterThan<T: Comparable>(_ actual: T, _ lowerBound: T, line: UInt = #line) throws {
    try check(actual > lowerBound, "\(actual) must be above \(lowerBound)", line: line)
}

func lessThan<T: Comparable>(_ actual: T, _ upperBound: T, line: UInt = #line) throws {
    try check(actual < upperBound, "\(actual) must be below \(upperBound)", line: line)
}
