import AppKit
import Foundation

enum PlayerSource: String, CaseIterable, Identifiable {
    case spotify, appleMusic, chrome, safari

    var id: String { rawValue }

    var title: String {
        switch self {
        case .spotify: "Spotify"
        case .appleMusic: "Apple Music"
        case .chrome: "YouTube · Chrome"
        case .safari: "YouTube · Safari"
        }
    }

    var appName: String {
        switch self {
        case .spotify: "Spotify"
        case .appleMusic: "Музыка"
        case .chrome: "Google Chrome"
        case .safari: "Safari"
        }
    }

    var bundleIdentifier: String {
        switch self {
        case .spotify: "com.spotify.client"
        case .appleMusic: "com.apple.Music"
        case .chrome: "com.google.Chrome"
        case .safari: "com.apple.Safari"
        }
    }

    var isYouTube: Bool { self == .chrome || self == .safari }

    var playbackHelp: String {
        switch self {
        case .spotify: "Запусти песню в приложении Spotify для Mac."
        case .appleMusic: "Запусти песню в приложении «Музыка» на Mac."
        case .chrome, .safari: "Запусти песню во вкладке YouTube или YouTube Music."
        }
    }

    var browserHelp: String {
        switch self {
        case .spotify, .appleMusic: ""
        case .chrome: "В Chrome открой «Вид → Разработчик» и разреши JavaScript из событий Apple."
        case .safari: "Разреши JavaScript из событий Apple в настройках разработчика Safari. Если меню «Разработка» скрыто, включи его в разделе «Дополнения»."
        }
    }
}

enum PlayerState: Equatable {
    case connecting, closed, idle, automation, browserSetting, unavailable, following
}

enum TransportAction: String {
    case back, previous, toggle, next, forward
}

enum PlaybackReader {
    struct Reading {
        let state: PlayerState
        var playback: Playback? = nil
    }

    private struct Payload: Decodable {
        let status: String
        let id: String?
        let title: String?
        let artist: String?
        let album: String?
        let artworkURL: String?
        let duration: Double?
        let position: Double?
        let rate: Double?
    }

    @MainActor
    static func read(_ source: PlayerSource) async -> Reading {
        guard NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == source.bundleIdentifier }) else {
            return Reading(state: .closed)
        }
        guard let script = Bundle.main.url(forResource: "Playback", withExtension: "js") else {
            return Reading(state: .unavailable)
        }
        return await Task.detached(priority: .utility) {
            run(script, for: source)
        }.value
    }

    static func send(_ action: TransportAction, to source: PlayerSource, track: Track) async -> Bool {
        let prefix = source.rawValue + ":"
        guard track.id.hasPrefix(prefix),
              let script = Bundle.main.url(forResource: "Playback", withExtension: "js") else { return false }
        let id = String(track.id.dropFirst(prefix.count))
        return await Task.detached(priority: .userInitiated) {
            invoke(script, arguments: [source.rawValue, action.rawValue, id])?.status == "accepted"
        }.value
    }

    private static func invoke(_ script: URL, arguments: [String]) -> Payload? {
        let runner = Process()
        runner.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        runner.arguments = ["-l", "JavaScript", script.path] + arguments

        let output = Pipe()
        runner.standardOutput = output
        runner.standardError = FileHandle.nullDevice
        do {
            try runner.run()
        } catch {
            return nil
        }

        let deadline = DispatchWorkItem {
            if runner.isRunning { runner.terminate() }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 25, execute: deadline)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        runner.waitUntilExit()
        deadline.cancel()

        guard runner.terminationStatus == 0 else { return nil }
        return try? JSONDecoder().decode(Payload.self, from: data)
    }

    private static func run(_ script: URL, for source: PlayerSource) -> Reading {
        guard let payload = invoke(script, arguments: [source.rawValue]) else {
            return Reading(state: .unavailable)
        }
        switch payload.status {
        case "closed": return Reading(state: .closed)
        case "automation": return Reading(state: .automation)
        case "browserSetting": return Reading(state: .browserSetting)
        case "unavailable": return Reading(state: .unavailable)
        default: break
        }

        guard payload.status == "track", let id = payload.id, let title = payload.title, !title.isEmpty,
              let duration = payload.duration, duration.isFinite, duration > 0,
              let position = payload.position, position.isFinite else {
            return Reading(state: .idle)
        }
        let artist = payload.artist ?? ""
        let album = payload.album ?? ""
        let metadata = source.isYouTube ? TrackMetadata.youtube(title: title, artist: artist, album: album)
            : TrackMetadata(title: title, artist: artist, album: album)
        let artwork = artworkReference(payload.artworkURL, trackID: id, source: source)
        let track = Track(id: source.rawValue + ":" + id, metadata: metadata, duration: duration, artwork: artwork)
        let clock = PlaybackClock(position: position, duration: duration, rate: min(4, max(0, payload.rate ?? 0)),
                                  receivedAt: ProcessInfo.processInfo.systemUptime)
        return Reading(state: .following, playback: Playback(track: track, clock: clock))
    }

    private static func artworkReference(_ address: String?, trackID: String, source: PlayerSource) -> TrackArtwork? {
        if source == .appleMusic, !trackID.isEmpty, trackID.allSatisfy(\.isHexDigit),
           trackID.contains(where: { $0 != "0" }) {
            return .music(persistentID: trackID)
        }
        guard let address, let url = URL(string: address), url.scheme == "https",
              url.user == nil, url.password == nil, let host = url.host?.lowercased() else {
            return nil
        }
        if source == .spotify, host.hasSuffix(".scdn.co") || host.hasSuffix(".spotifycdn.com") {
            return .remote(url)
        }
        if source.isYouTube, host.hasSuffix(".ytimg.com") || host.hasSuffix(".googleusercontent.com")
            || host.hasSuffix(".ggpht.com") {
            return .remote(url)
        }
        return nil
    }
}
