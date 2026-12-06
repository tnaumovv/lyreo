import Foundation

struct PlaybackClock {
    let position: Double
    let duration: Double
    let rate: Double
    let receivedAt: TimeInterval

    var isPlaying: Bool { rate > 0 }

    func position(at uptime: TimeInterval) -> Double {
        min(duration, max(0, position + max(0, uptime - receivedAt) * rate))
    }

    func paused(at uptime: TimeInterval) -> PlaybackClock {
        PlaybackClock(position: position(at: uptime), duration: duration, rate: 0, receivedAt: uptime)
    }
}

struct TrackMetadata: Hashable {
    let title: String
    let artist: String
    let album: String

    static func youtube(title: String, artist: String, album: String) -> TrackMetadata {
        let cleanTitle = title
            .replacingOccurrences(of: #"(?i)\s*[-–—]\s*YouTube(?: Music)?\s*$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\s*[\[(]\s*(?:official\s+)?(?:music\s+video|lyric\s+video|video|audio|lyrics|visuali[sz]er)\s*[\])]"#,
                                  with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanArtist = artist
            .replacingOccurrences(of: #"(?i)(?:\s*[-–—]\s*Topic|VEVO)\s*$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let separators = [" - ", " – ", " — "]
        for separator in separators {
            guard let split = cleanTitle.range(of: separator) else { continue }
            let candidate = String(cleanTitle[..<split.lowerBound]).trimmingCharacters(in: .whitespaces)
            let song = String(cleanTitle[split.upperBound...]).trimmingCharacters(in: .whitespaces)
            guard !candidate.isEmpty, !song.isEmpty else { continue }
            if cleanArtist.isEmpty || artistKey(candidate) == artistKey(cleanArtist) {
                return TrackMetadata(title: song, artist: candidate, album: album)
            }
        }
        return TrackMetadata(title: cleanTitle, artist: cleanArtist, album: album)
    }

    static func normalized(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func artistKey(_ value: String) -> String {
        normalized(value).replacingOccurrences(of: " ", with: "")
    }
}

struct Track: Equatable {
    let id: String
    let metadata: TrackMetadata
    let duration: Double
    let artwork: TrackArtwork?

    init(id: String, metadata: TrackMetadata, duration: Double, artwork: TrackArtwork? = nil) {
        self.id = id
        self.metadata = metadata
        self.duration = duration
        self.artwork = artwork
    }
}

enum TrackArtwork: Equatable {
    case remote(URL)
    case music(persistentID: String)
}

struct Playback {
    let track: Track
    let clock: PlaybackClock

    func paused(at uptime: TimeInterval) -> Playback {
        Playback(track: track, clock: clock.paused(at: uptime))
    }
}
