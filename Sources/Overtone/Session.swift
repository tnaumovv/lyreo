import AppKit
import AVFoundation
import OSLog
import SwiftUI
import UniformTypeIdentifiers

enum ListeningState: Equatable {
    case off, connecting, on, failed(String)
}

@MainActor
final class OvertoneSession: ObservableObject {
    @Published private(set) var source: PlayerSource?
    @Published private(set) var playerState: PlayerState = .idle
    @Published private(set) var playback: Playback?
    @Published private(set) var lyrics: LyricsState = .empty
    @Published private(set) var listeningState: ListeningState = .off
    @Published private(set) var hasHeardAudio = false
    @Published private(set) var isDemo = false
    @Published private(set) var isFollowingDemo = true
    @Published private(set) var isLaunching = true
    @Published private(set) var showsLyrics = false
    @Published private var sourceCover: TrackCover?
    @Published var importIssue: String?
    @Published var offset: Double = 0
    @Published var lyricStyle: LyricStyle = .nocturne {
        didSet { UserDefaults.standard.set(lyricStyle.rawValue, forKey: "lyricStyle") }
    }
    @Published var lyricTypeface: LyricTypeface = .theme {
        didSet { UserDefaults.standard.set(lyricTypeface.rawValue, forKey: "lyricTypeface") }
    }
    @Published var brightness: Double = 0.72 {
        didSet { UserDefaults.standard.set(brightness, forKey: "brightness") }
    }
    @Published var sensitivity: Double = 0.55 {
        didSet { UserDefaults.standard.set(sensitivity, forKey: "sensitivity") }
    }
    @Published var palette: GlowPalette = .artwork {
        didSet { UserDefaults.standard.set(palette.rawValue, forKey: "palette") }
    }
    @Published var isPinned = false {
        didSet { pinWindow?(isPinned) }
    }

    @Published var isFullScreen = false
    @Published private(set) var transportBusy = false
    @Published var transportIssue: String?
    var toggleFullScreen: (() -> Void)?
    var pinWindow: ((Bool) -> Void)?

    private let glow = EdgeGlow()
    private let audioLog = Logger(subsystem: "app.overtone.local", category: "Audio")
    private let catalog = LyricCatalog()
    private var capture: SystemAudioTap?
    private var captureRequest: UUID?
    private var renderTimer: Timer?
    private var playerTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var artworkReference: TrackArtwork?
    private var manualLyrics: [String: LyricSheet] = [:]
    private var pendingImport: LyricSheet?
    private var lastResult: (track: Track, state: LyricsState)?
    private var demonstration: AVAudioPlayer?
    private var demoAnchor: PlaybackClock?
    private var demoPausedPosition: Double = 0

    init() {
        let defaults = UserDefaults.standard
        lyricStyle = LyricStyle.restore(defaults.string(forKey: "lyricStyle"))
        if let value = defaults.string(forKey: "lyricTypeface"), let typeface = LyricTypeface(rawValue: value) {
            lyricTypeface = typeface
        }
        if let level = defaults.object(forKey: "brightness") as? Double, level.isFinite {
            brightness = min(1, max(0.08, level))
        }
        if let response = defaults.object(forKey: "sensitivity") as? Double, response.isFinite {
            sensitivity = min(1, max(0, response))
        }
        if let value = defaults.string(forKey: "palette"), let stored = GlowPalette(rawValue: value) {
            palette = stored
        }
    }

    var currentTrack: Track? { isDemo ? OvertoneDemo.track : playback?.track }
    var trackCover: TrackCover? { isDemo ? nil : sourceCover }

    var glowColors: GlowColors { palette == .artwork ? artworkColors : palette.colors }

    var artworkColors: GlowColors {
        if isDemo {
            return GlowColors(base: NSColor(srgbRed: 0.43, green: 0.72, blue: 0.71, alpha: 1),
                              highlight: NSColor(srgbRed: 0.96, green: 0.71, blue: 0.39, alpha: 1))
        }
        return sourceCover?.colors ?? GlowPalette.ember.colors
    }

    var displayedLyrics: LyricsState {
        if isDemo, let sheet = OvertoneDemo.lyrics { return .timed(sheet, .demo) }
        return lyrics
    }

    var hasPlaybackMotion: Bool {
        isDemo ? isFollowingDemo : playback?.clock.isPlaying == true
    }

    var hasLitEdges: Bool {
        if case .on = listeningState { return true }
        return isDemo
    }

    func finishLaunch() { isLaunching = false }

    func restoreSource() {
        if let name = UserDefaults.standard.string(forKey: "playerSource"), let source = PlayerSource(rawValue: name) {
            select(source)
        }
    }

    func setLyricsShown(_ isShown: Bool) {
        guard showsLyrics != isShown else { return }
        showsLyrics = isShown
        if isShown, let track = playback?.track, case .empty = lyrics {
            loadLyrics(for: track)
        } else if !isShown, case .loading = lyrics {
            lyricsTask?.cancel()
            lyrics = .empty
        }
    }

    func position(at uptime: TimeInterval) -> Double {
        if isDemo {
            if let demonstration { return demonstration.currentTime }
            guard let demoAnchor else { return demoPausedPosition }
            let elapsed = (demoAnchor.position + max(0, uptime - demoAnchor.receivedAt) * demoAnchor.rate)
            return elapsed.truncatingRemainder(dividingBy: OvertoneDemo.duration)
        }
        return playback?.clock.position(at: uptime) ?? 0
    }

    func frame(at uptime: TimeInterval) -> AudioFrame {
        if isDemo, isFollowingDemo { return OvertoneDemo.frame(at: position(at: uptime)) }
        return capture?.sample(at: uptime) ?? .silent
    }

    func toggleListening() {
        if listeningState == .on || listeningState == .connecting {
            captureRequest = nil
            capture = nil
            hasHeardAudio = false
            listeningState = .off
            updateRenderTimer()
            return
        }
        let token = UUID()
        captureRequest = token
        listeningState = .connecting
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result { try SystemAudioTap.open() }
            }.value
            guard let self, self.captureRequest == token else { return }
            self.captureRequest = nil
            switch result {
            case .success(let tap):
                self.capture = tap
                self.listeningState = .on
            case .failure(let error):
                self.listeningState = .failed(error.localizedDescription)
            }
            self.updateRenderTimer()
        }
    }

    func select(_ newSource: PlayerSource?) {
        if isDemo { stopDemo() }
        playerTask?.cancel()
        lyricsTask?.cancel()
        showCover(for: nil)
        source = newSource
        UserDefaults.standard.set(newSource?.rawValue, forKey: "playerSource")
        playback = nil
        lyrics = .empty
        offset = 0
        playerState = .idle
        if let newSource { follow(newSource) }
    }

    func reconnect() {
        guard let source else { return }
        playerTask?.cancel()
        follow(source)
    }

    private func follow(_ source: PlayerSource) {
        playerState = .connecting
        playerTask = Task { [weak self] in
            while !Task.isCancelled {
                let reading = await PlaybackReader.read(source)
                guard !Task.isCancelled, let self, self.source == source else { return }
                self.receive(reading)
                if reading.state == .automation || reading.state == .browserSetting { return }
                let delay: UInt64 = reading.playback?.clock.isPlaying == true ? 850_000_000 : 1_450_000_000
                try? await Task.sleep(nanoseconds: delay)
            }
        }
    }

    private func receive(_ reading: PlaybackReader.Reading) {
        if playerState != reading.state { playerState = reading.state }
        guard let next = reading.playback else {
            if reading.state == .unavailable, let playback, playback.clock.isPlaying {
                self.playback = playback.paused(at: ProcessInfo.processInfo.systemUptime)
            } else if reading.state != .unavailable, playback != nil {
                lyricsTask?.cancel()
                playback = nil
                lyrics = .empty
                showCover(for: nil)
            }
            return
        }

        let previous = playback?.track
        playback = next
        showCover(for: next.track.artwork)
        if previous?.id != next.track.id {
            offset = 0
            if let pendingImport {
                rememberImport(pendingImport, for: next.track)
                self.pendingImport = nil
            }
        }
        let changedMetadata = previous?.metadata != next.track.metadata
            || abs((previous?.duration ?? 0) - next.track.duration) > 1
        if previous?.id != next.track.id || changedMetadata {
            lyricsTask?.cancel()
            lyrics = .empty
            if showsLyrics {
                loadLyrics(for: next.track, bypassCache: changedMetadata && previous?.id == next.track.id)
            }
        }
    }

    private func showCover(for reference: TrackArtwork?) {
        guard artworkReference != reference else { return }
        artworkReference = reference
        artworkTask?.cancel()
        sourceCover = nil
        guard let reference else { return }
        artworkTask = Task { [weak self] in
            let image = await TrackCover.read(reference)
            guard !Task.isCancelled, let self, self.artworkReference == reference else { return }
            self.sourceCover = image
        }
    }

    private func loadLyrics(for track: Track, bypassCache: Bool = false) {
        lyricsTask?.cancel()
        if let imported = manualLyrics[track.id] {
            lyrics = .timed(imported.estimatingWordTimings(trackDuration: track.duration), .file)
            return
        }
        if !bypassCache, let lastResult, lastResult.track.id == track.id,
           lastResult.track.metadata == track.metadata, abs(lastResult.track.duration - track.duration) <= 1 {
            lyrics = lastResult.state
            return
        }
        lyrics = .loading
        lyricsTask = Task { [weak self, catalog] in
            var result = await catalog.find(track)
            guard !Task.isCancelled, let self, self.playback?.track.id == track.id else { return }
            if case .timed(let sheet, let origin) = result {
                result = .timed(sheet.estimatingWordTimings(trackDuration: track.duration), origin)
            }
            self.lyrics = result
            switch result {
            case .unavailable, .missing: break
            default: self.lastResult = (track, result)
            }
        }
    }

    func reloadLyrics() {
        if let track = playback?.track { loadLyrics(for: track, bypassCache: true) }
    }

    func importLyrics() {
        let dialog = NSOpenPanel()
        dialog.title = "Открыть синхронизированный текст"
        dialog.allowedContentTypes = [UTType(filenameExtension: "lrc") ?? .plainText]
        dialog.allowsMultipleSelection = false
        dialog.canChooseDirectories = false
        guard dialog.runModal() == .OK, let url = dialog.url else { return }

        let limit = 512_000
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= limit, let content = try? Data(contentsOf: url), content.count <= limit,
              let text = String(data: content, encoding: .utf8),
              let sheet = LyricSheet.parseLRC(text) else {
            importIssue = "Открой файл .lrc с таймингами в кодировке UTF-8."
            return
        }

        if let track = playback?.track, !isDemo {
            lyricsTask?.cancel()
            rememberImport(sheet, for: track)
            lyrics = .timed(sheet.estimatingWordTimings(trackDuration: track.duration), .file)
            offset = 0
        } else {
            pendingImport = sheet
            importIssue = "Файл загружен. Он откроется с первым треком из выбранного источника."
        }
    }

    private func rememberImport(_ sheet: LyricSheet, for track: Track) {
        manualLyrics[track.id] = sheet
    }

    func toggleDemo() {
        if isDemo {
            stopDemo()
        } else {
            startDemo()
        }
    }

    func startDemo(silentPreview: Bool = false) {
        guard !isDemo else { return }
        isDemo = true
        let start: Double = silentPreview ? 5.47 : 0
        isFollowingDemo = !silentPreview
        demoPausedPosition = start
        if !silentPreview {
            demonstration = OvertoneDemo.makePlayer()
            if demonstration?.play() != true { demonstration = nil }
        }
        demoAnchor = silentPreview ? nil : PlaybackClock(position: start, duration: OvertoneDemo.duration,
                                                        rate: 1, receivedAt: ProcessInfo.processInfo.systemUptime)
        updateRenderTimer()
    }

    func toggleDemoPlayback() {
        guard isDemo else { return }
        let uptime = ProcessInfo.processInfo.systemUptime
        if isFollowingDemo {
            demoPausedPosition = position(at: uptime)
            demonstration?.pause()
            demoAnchor = nil
        } else if let demonstration {
            demonstration.play()
        } else {
            demoAnchor = PlaybackClock(position: demoPausedPosition, duration: OvertoneDemo.duration, rate: 1, receivedAt: uptime)
        }
        isFollowingDemo.toggle()
        updateRenderTimer()
    }

    func transport(_ action: TransportAction) {
        if isDemo {
            switch action {
            case .toggle: toggleDemoPlayback()
            case .back, .forward:
                let now = ProcessInfo.processInfo.systemUptime
                let target = min(OvertoneDemo.duration - 0.01, max(0, position(at: now) + (action == .forward ? 15 : -15)))
                objectWillChange.send()
                demonstration?.currentTime = target
                demoPausedPosition = target
                demoAnchor = isFollowingDemo ? PlaybackClock(position: target, duration: OvertoneDemo.duration,
                                                            rate: 1, receivedAt: now) : nil
            case .previous, .next: break
            }
            return
        }
        guard !transportBusy, let source, let track = playback?.track else { return }
        transportBusy = true
        Task {
            let accepted = await PlaybackReader.send(action, to: source, track: track)
            transportBusy = false
            guard self.source == source, !isDemo else { return }
            if !accepted, playback?.track.id == track.id {
                transportIssue = "Плеер не выполнил команду. Проверь очередь и доступ к источнику."
            }
            reconnect()
        }
    }

    func stopDemo() {
        demonstration?.stop()
        demonstration = nil
        demoAnchor = nil
        isDemo = false
        updateRenderTimer()
    }

    private func updateRenderTimer() {
        let shouldRender = capture != nil || (isDemo && isFollowingDemo)
        if shouldRender, renderTimer == nil {
            let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.render() }
            }
            timer.tolerance = 0.006
            RunLoop.main.add(timer, forMode: .common)
            renderTimer = timer
        } else if !shouldRender {
            renderTimer?.invalidate()
            renderTimer = nil
            glow.hide()
        }
    }

    private func render() {
        let uptime = ProcessInfo.processInfo.systemUptime
        let live = capture?.sample(at: uptime) ?? .silent
        if !hasHeardAudio, live.level > 0.025 {
            hasHeardAudio = true
            audioLog.notice("Received a system audio signal from Core Audio")
        }
        let raw = isDemo && isFollowingDemo ? OvertoneDemo.frame(at: position(at: uptime)) : live
        let response = 0.42 + sensitivity * 1.27
        let level = AudioFrame(level: raw.level * response, bass: raw.bass * response, pulse: raw.pulse * response)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        glow.render(frame: level, uptime: uptime, intensity: brightness, colors: glowColors, reduceMotion: reduceMotion)
    }

    func openPlayer() {
        guard let source else { return }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: source.bundleIdentifier) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        } else if source == .spotify, let url = URL(string: "https://www.spotify.com/download/mac/") {
            NSWorkspace.shared.open(url)
        }
    }

    func openPrivacySettings(audio: Bool = false) {
        let pane = audio ? "Privacy_ScreenCapture" : "Privacy_Automation"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + pane) {
            NSWorkspace.shared.open(url)
        }
    }

    func tearDown() {
        playerTask?.cancel()
        lyricsTask?.cancel()
        artworkTask?.cancel()
        captureRequest = nil
        capture = nil
        stopDemo()
    }
}
