import Foundation

enum LyricOrigin {
    case catalog, file, demo
}

enum LyricsState {
    case empty, loading
    case timed(LyricSheet, LyricOrigin)
    case plain(String)
    case missing, instrumental, unavailable

    var modeLabel: String? {
        switch self {
        case .timed(let sheet, _):
            sheet.hasEstimatedWordTimings ? "Тайминг по строкам" : (sheet.hasWordTimings ? "По словам" : "По строкам")
        case .plain: "Без тайминга"
        default: nil
        }
    }
}

actor LyricCatalog {
    private let session: URLSession
    private var retryAt: Date = .distantPast

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 12
        configuration.httpAdditionalHeaders = ["User-Agent": "Overtone/0.1 (macOS lyrics utility; LRCLIB)"]
        session = URLSession(configuration: configuration)
    }

    func find(_ track: Track) async -> LyricsState {
        let metadata = track.metadata
        guard !metadata.title.isEmpty, !metadata.artist.isEmpty,
              track.duration >= 1, track.duration <= 3600 else { return .missing }
        guard Date.now >= retryAt else { return .unavailable }

        let signature = [
            URLQueryItem(name: "track_name", value: metadata.title),
            URLQueryItem(name: "artist_name", value: metadata.artist)
        ]
        let album = metadata.album.isEmpty ? [] : [URLQueryItem(name: "album_name", value: metadata.album)]
        do {
            let exact = try await request(Record.self, path: "/api/get", query: signature + album +
                [URLQueryItem(name: "duration", value: String(Int(track.duration.rounded())))])
            if let exact, exact.matches(track) {
                let result = exact.lyrics
                switch result {
                case .timed, .instrumental: return result
                default: break
                }
            }
            try Task.checkCancellation()
            let candidates = try await request([Record].self, path: "/api/search", query: signature) ?? []
            let matches = candidates.filter { $0.matches(track) }
                .sorted { $0.preference(for: track) > $1.preference(for: track) }
            for record in matches {
                if case .missing = record.lyrics { continue }
                return record.lyrics
            }
            return exact.flatMap { $0.matches(track) ? $0.lyrics : nil } ?? .missing
        } catch {
            return .unavailable
        }
    }

    private func request<Response: Decodable>(_ type: Response.Type, path: String,
                                              query: [URLQueryItem]) async throws -> Response? {
        var url = URLComponents()
        url.scheme = "https"
        url.host = "lrclib.net"
        url.path = path
        url.queryItems = query
        guard let endpoint = url.url else { throw URLError(.badURL) }
        let (data, response) = try await session.data(from: endpoint)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 404 { return nil }
        if http.statusCode == 429 || http.statusCode == 503 {
            retryAt = .now.addingTimeInterval(Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 15)
        }
        guard http.statusCode == 200, data.count <= 2_000_000 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(type, from: data)
    }

    private struct Record: Decodable {
        let trackName: String
        let artistName: String
        let albumName: String?
        let duration: Double
        let instrumental: Bool
        let hasWordSync: Bool?
        let plainLyrics: String?
        let syncedLyrics: String?
        let lyricsfile: String?

        func matches(_ track: Track) -> Bool {
            let normalize = TrackMetadata.normalized
            return abs(duration - track.duration) <= 3
                && normalize(trackName) == normalize(track.metadata.title)
                && normalize(artistName) == normalize(track.metadata.artist)
        }

        func preference(for track: Track) -> Double {
            let albumMatches = !track.metadata.album.isEmpty &&
                TrackMetadata.normalized(albumName ?? "") == TrackMetadata.normalized(track.metadata.album)
            let hasTiming = hasWordSync == true || syncedLyrics?.isEmpty == false
            return (albumMatches ? 8 : 0) + (hasTiming ? 5 : 0) + (hasWordSync == true ? 2 : 0)
                - abs(duration - track.duration)
        }

        var lyrics: LyricsState {
            if instrumental { return .instrumental }
            if hasWordSync == true, let lyricsfile, let sheet = LyricSheet.parseLyricsfile(lyricsfile) {
                return .timed(sheet, .catalog)
            }
            if let syncedLyrics, let sheet = LyricSheet.parseLRC(syncedLyrics) {
                return .timed(sheet, .catalog)
            }
            if let plainLyrics, !plainLyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return .plain(plainLyrics)
            }
            return .missing
        }
    }
}
