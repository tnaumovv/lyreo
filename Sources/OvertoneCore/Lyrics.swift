import Foundation
import Yams

struct LyricWord {
    let text: String
    let start: Double
    let end: Double
    var isEstimated = false

    func progress(at position: Double) -> Double {
        guard position >= start else { return 0 }
        return end <= start ? 1 : min(1, (position - start) / (end - start))
    }
}

struct LyricLine {
    let text: String
    let start: Double
    var end: Double? = nil
    var words: [LyricWord] = []
}

struct LyricSheet {
    let lines: [LyricLine]
    var hasWordTimings: Bool { lines.contains { !$0.words.isEmpty } }
    var hasEstimatedWordTimings: Bool { lines.contains { $0.words.contains(where: \.isEstimated) } }

    init?(lines: [LyricLine]) {
        guard lines.contains(where: { !$0.text.isEmpty }) else { return nil }
        self.lines = lines.enumerated().sorted {
            $0.element.start == $1.element.start ? $0.offset < $1.offset : $0.element.start < $1.element.start
        }.map(\.element)
    }

    func firstIndex(after position: Double) -> Int {
        var left = 0
        var right = lines.count
        while left < right {
            let middle = (left + right) / 2
            if lines[middle].start <= position {
                left = middle + 1
            } else {
                right = middle
            }
        }
        return left
    }

    func activeIndex(at position: Double) -> Int? {
        let left = firstIndex(after: position)
        guard left > 0 else { return nil }
        for index in (0..<left).reversed() {
            if lines[index].end.map({ position < $0 }) ?? (index == left - 1) {
                return index
            }
        }
        return nil
    }

    func estimatingWordTimings(trackDuration: Double) -> LyricSheet {
        guard trackDuration.isFinite, trackDuration > 0 else { return self }
        var result = lines
        for index in result.indices {
            let line = result[index]
            guard line.words.isEmpty, !line.text.isEmpty else { continue }
            let boundary = index + 1 < lines.count ? lines[index + 1].start : trackDuration
            let end = min(line.end ?? boundary, trackDuration, line.start + 6)
            guard end - line.start >= 0.35 else { continue }

            let tokens = Self.tokenPattern.matches(in: line.text,
                range: NSRange(line.text.startIndex..., in: line.text)).compactMap {
                    Range($0.range, in: line.text).map { String(line.text[$0]) }
                }
            guard tokens.count > 1, tokens.joined() == line.text else { continue }
            let lengths = tokens.map { max(1, $0.trimmingCharacters(in: .whitespaces).count) }
            let secondsPerCharacter = (end - line.start) / Double(lengths.reduce(0, +))
            var start = line.start
            result[index].words = tokens.enumerated().map { wordIndex, token in
                let next = wordIndex == tokens.count - 1 ? end : start + Double(lengths[wordIndex]) * secondsPerCharacter
                let word = LyricWord(text: token, start: start, end: next, isEstimated: true)
                start = next
                return word
            }
        }
        return LyricSheet(lines: result) ?? self
    }

    private static let timestampPattern = #"(\d{1,4}):([0-5]\d)(?:[.:](\d{1,3}))?"#
    private static let tokenPattern = try! NSRegularExpression(pattern: #"\S+\s*"#)
    private static let lineTime = try! NSRegularExpression(pattern: #"^\["# + timestampPattern + #"\]"#)
    private static let wordTime = try! NSRegularExpression(pattern: #"<"# + timestampPattern + #">"#)
    private static let offsetPattern = try! NSRegularExpression(pattern: #"(?i)\[offset:\s*([+-]?\d+)\s*\]"#)

    static func parseLRC(_ source: String) -> LyricSheet? {
        guard source.utf8.count <= 512_000 else { return nil }
        let offsetMatch = offsetPattern.firstMatch(in: source, range: NSRange(source.startIndex..., in: source))
        let milliseconds = offsetMatch.flatMap { Range($0.range(at: 1), in: source) }
            .flatMap { Int(source[$0]) } ?? 0
        let earlier = Double(milliseconds) / 1000
        var lines: [LyricLine] = []

        for row in source.components(separatedBy: .newlines) {
            var text = row.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "\u{FEFF}")))
            var starts: [Double] = []
            while let match = lineTime.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let range = Range(match.range, in: text) {
                starts.append(timestamp(match, in: text))
                text.removeSubrange(range)
            }
            guard let first = starts.first else { continue }
            text = text.trimmingCharacters(in: .whitespaces)
            let markers = wordTime.matches(in: text, range: NSRange(text.startIndex..., in: text))
            let visibleText = wordTime.stringByReplacingMatches(in: text,
                range: NSRange(text.startIndex..., in: text), withTemplate: "")
                .trimmingCharacters(in: .whitespaces)
            for start in starts {
                let shift = start - first - earlier
                let words = enhancedWords(text, markers: markers, shift: shift, visibleText: visibleText)
                lines.append(LyricLine(text: visibleText, start: max(0, start - earlier), words: words))
            }
        }
        return LyricSheet(lines: lines)
    }

    private static func timestamp(_ match: NSTextCheckingResult, in text: String) -> Double {
        let parts = (1...3).map { index in Range(match.range(at: index), in: text).map { String(text[$0]) } ?? "" }
        return (Double(parts[0]) ?? 0) * 60 + (Double(parts[1]) ?? 0) + (Double("0." + parts[2]) ?? 0)
    }

    private static func enhancedWords(_ text: String, markers: [NSTextCheckingResult],
                                      shift: Double, visibleText: String) -> [LyricWord] {
        let words = markers.enumerated().compactMap { index, marker -> LyricWord? in
            guard let range = Range(marker.range, in: text) else { return nil }
            let next = index + 1 < markers.count ? markers[index + 1] : nil
            let endIndex = next.flatMap { Range($0.range, in: text)?.lowerBound } ?? text.endIndex
            let word = String(text[range.upperBound..<endIndex])
            guard !word.isEmpty else { return nil }
            let start = max(0, timestamp(marker, in: text) + shift)
            let end = next.map { max(start, timestamp($0, in: text) + shift) } ?? start
            return LyricWord(text: word, start: start, end: end)
        }
        return compatible(words, with: visibleText)
    }

    static func parseLyricsfile(_ source: String) -> LyricSheet? {
        guard source.utf8.count <= 512_000,
              let document = try? YAMLDecoder().decode(Lyricsfile.self, from: source),
              document.version == "1.0",
              let segments = document.lines else { return nil }
        return LyricSheet(lines: segments.compactMap { line in
            guard line.startMS >= 0 else { return nil }
            let words = (line.words ?? []).enumerated().compactMap { index, word -> LyricWord? in
                guard word.startMS >= 0 else { return nil }
                let next = line.words.flatMap { $0.indices.contains(index + 1) ? $0[index + 1].startMS : nil }
                let end = max(word.startMS, word.endMS ?? next ?? line.endMS ?? word.startMS)
                return LyricWord(text: word.text, start: seconds(word.startMS), end: seconds(end))
            }
            let end = line.endMS.flatMap { $0 >= line.startMS ? seconds($0) : nil }
            return LyricLine(text: line.text, start: seconds(line.startMS), end: end,
                             words: compatible(words, with: line.text))
        })
    }

    private static func seconds(_ milliseconds: Int) -> Double { Double(milliseconds) / 1000 }

    private static func compatible(_ words: [LyricWord], with line: String) -> [LyricWord] {
        let text = words.map(\.text).joined().trimmingCharacters(in: .whitespaces)
        return text == line.trimmingCharacters(in: .whitespaces) ? words : []
    }
}

private struct Lyricsfile: Decodable {
    let version: String
    let lines: [Segment]?

    struct Segment: Decodable {
        let text: String
        let startMS: Int
        let endMS: Int?
        let words: [Word]?

        enum CodingKeys: String, CodingKey {
            case text, words
            case startMS = "start_ms"
            case endMS = "end_ms"
        }
    }

    struct Word: Decodable {
        let text: String
        let startMS: Int
        let endMS: Int?

        enum CodingKeys: String, CodingKey {
            case text
            case startMS = "start_ms"
            case endMS = "end_ms"
        }
    }
}
