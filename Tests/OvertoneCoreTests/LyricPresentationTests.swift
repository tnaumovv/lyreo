import Foundation

enum LyricPresentationTests {
    static func catalogHas31DistinctStyles() throws {
        let styles = LyricStyleGroup.allCases.flatMap(\.styles)
        try equal(styles.count, 31)
        try equal(Set(styles).count, 31)
        try equal(Set(styles.map(\.title)).count, 31)
        try equal(Set(styles), Set(LyricStyle.allCases))
        try equal(LyricStyle.restore(nil), .nocturne)
        try equal(LyricStyle.restore("removed-preset"), .nocturne)
        for style in styles {
            try equal(LyricStyle.restore(style.rawValue), style)
        }
    }

    static func usesRealWordTimingAndKeepsInstrumentalGaps() throws {
        let sheet = try unwrap(LyricSheet.parseLRC("""
            [00:01.00]<00:01.00>Город <00:01.30>спит<00:02.00>
            [00:03.00]
            [00:05.00]Тихий свет
            [00:08.00]
            """))
        let intro = LyricFrame(sheet: sheet, position: 0.5)
        try isNil(intro.active)
        try equal(intro.upcoming?.text, "Город спит")

        let word = LyricFrame(sheet: sheet, position: 1.65)
        try equal(word.active?.text, "Город спит")
        try equal(word.currentWord?.text, "спит")
        try equal(word.wordProgress, 0.5, accuracy: 0.001)
        try equal(word.upcoming?.text, "Тихий свет")

        let gap = LyricFrame(sheet: sheet, position: 4)
        try isNil(gap.active)
        try isNil(gap.currentWord)
        try equal(gap.previous?.text, "Город спит")
        try equal(gap.upcoming?.text, "Тихий свет")

        let line = LyricFrame(sheet: sheet, position: 5.5)
        try equal(line.active?.text, "Тихий свет")
        try isNil(line.currentWord)
        try equal(line.lineProgress, 1.0 / 6.0, accuracy: 0.001)

        let outro = LyricFrame(sheet: sheet, position: 9)
        try isNil(outro.active)
        try isNil(outro.upcoming)
        try equal(outro.previous?.text, "Тихий свет")
        try equal(LyricFrame(sheet: sheet, position: 1.05).currentWord?.text, "Город ")
    }

    static func estimatesWordsOnlyInUntimedLines() throws {
        let original = try unwrap(LyricSheet.parseLRC("""
            [00:01.00]Тихий  город
            [00:03.00]
            [00:05.00]<00:05.00>Тёплый <00:05.50>свет<00:06.30>
            [00:07.00]Ещё одна строка
            """))
        let timed = original.estimatingWordTimings(trackDuration: 9)
        try equal(timed.hasEstimatedWordTimings, true)
        try equal(timed.lines[0].words.map(\.text).joined(), "Тихий  город")
        try equal(LyricFrame(sheet: timed, position: 2.33).currentWord?.text, "город")
        try isNil(LyricFrame(sheet: timed, position: 3.3).active)
        try equal(timed.lines[2].words.first?.end, 5.5)
        try equal(timed.lines[2].words.first?.isEstimated, false)
        try equal(timed.lines[3].words.last?.end, 9)
        try equal(original.lines[0].words.count, 0)
    }
}
