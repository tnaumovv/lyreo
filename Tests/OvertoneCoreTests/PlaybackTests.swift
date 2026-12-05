enum PlaybackTests {
    static func testLRCOrdersRepeatedLinesAppliesOffsetAndPreservesInstrumentalBreak() throws {
        let sheet = try unwrap(LyricSheet.parseLRC("""
            [ar:Test]
            [offset:+250]
            [00:09.00][00:01.20] Свет включён
            [00:06.00]
            [00:04.01] Ночь
            """))
        try equal(sheet.lines.map(\.text), ["Свет включён", "Ночь", "", "Свет включён"])
        try equal(sheet.lines[0].start, 0.95, accuracy: 0.001)
        try isNil(sheet.activeIndex(at: 0.80))
        try equal(sheet.activeIndex(at: 5.00), 1)
        try equal(sheet.activeIndex(at: 6), 2)
        try isNil(LyricSheet.parseLRC("No timestamps"))
    }

    static func testEnhancedLRCActivatesPreciselyAtWordTimes() throws {
        let sheet = try unwrap(LyricSheet.parseLRC("""
            [00:01.000] <00:01.000>Ночь <00:01.500>сияет<00:02.200>
            [00:04.000] Пустая улица
            """))
        let line = try unwrap(sheet.lines.first)
        try equal(line.text, "Ночь сияет")
        try equal(line.words.map(\.text), ["Ночь ", "сияет"])
        try equal(line.words[1].start, 1.5, accuracy: 0.0001)
        try equal(line.words[1].end, 2.2, accuracy: 0.0001)
        try equal(line.words[1].progress(at: 1.85), 0.5, accuracy: 0.0001)
        try check(sheet.hasWordTimings)
    }

    static func testPositionFollowsSpeedPauseAndSeek() throws {
        let clock = PlaybackClock(position: 30, duration: 180, rate: 1.5, receivedAt: 200)
        try equal(clock.position(at: 202), 33, accuracy: 0.001)
        let paused = PlaybackClock(position: 32.5, duration: 180, rate: 0, receivedAt: 204)
        try equal(paused.position(at: 210), 32.5, accuracy: 0.001)
        let seek = PlaybackClock(position: 175, duration: 180, rate: 1, receivedAt: 210)
        try equal(seek.position(at: 230), 180, accuracy: 0.001)
    }

    static func testYouTubeTitlesRemoveVideoLabelsButKeepVersionNames() throws {
        let song = TrackMetadata.youtube(title: "ARTIST — Track (Official Music Video) - YouTube",
                                         artist: "ARTISTVEVO", album: "")
        try equal(song.title, "Track")
        try equal(song.artist, "ARTIST")
        let live = TrackMetadata.youtube(title: "Track (Live at Home)", artist: "ARTIST - Topic", album: "")
        try equal(live.title, "Track (Live at Home)")
        try equal(live.artist, "ARTIST")
    }

    static func testLyricsfileUsesWordTimesAndRespectsGaps() throws {
        let sheet = try unwrap(LyricSheet.parseLyricsfile("""
            version: '1.0'
            metadata:
              title: 'Демо'
              artist: 'Обертон'
            lines:
              - text: 'Тёплый свет'
                start_ms: 1200
                end_ms: 3000
                words:
                  - text: 'Тёплый '
                    start_ms: 1200
                  - text: 'свет'
                    start_ms: 2200
                    end_ms: 3000
              - text: 'Дальше'
                start_ms: 5000
            """))
        try equal(sheet.activeIndex(at: 1.9), 0)
        try isNil(sheet.activeIndex(at: 3.4))
        try equal(sheet.activeIndex(at: 5.4), 1)
        try equal(sheet.lines[0].words.map(\.text), ["Тёплый ", "свет"])
        try equal(sheet.lines[0].words[0].end, 2.2, accuracy: 0.001)
    }
}
