import SwiftUI

private let ink = Color(red: 0.055, green: 0.060, blue: 0.069)
private let foreground = Color(red: 0.975, green: 0.946, blue: 0.917)
private let muted = Color(red: 0.76, green: 0.73, blue: 0.74)
private let rule = Color.white.opacity(0.09)

struct PlayerView: View {
    @ObservedObject var session: OvertoneSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showSettings = false

    private var accent: Color { session.glowColors.accent }

    var body: some View {
        ZStack {
            ink
            if session.isLaunching {
                LaunchCover()
                    .transition(.opacity)
            } else if session.isFullScreen {
                fullScreenPlayer
            } else {
                player
                    .transition(.opacity)
            }
        }
        .foregroundStyle(foreground)
        .preferredColorScheme(.dark)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: session.isLaunching)
        .alert("Файл с текстом", isPresented: Binding(
            get: { session.importIssue != nil }, set: { if !$0 { session.importIssue = nil } }
        )) {
            Button("OK") { session.importIssue = nil }
        } message: {
            Text(session.importIssue ?? "")
        }
    }

    private var fullScreenPlayer: some View {
        GeometryReader { screen in
            let side = min(screen.size.width * 0.75, max(120, screen.size.height - 254), screen.size.height * 0.69)
            ZStack {
                Color(red: 0.018, green: 0.018, blue: 0.023)
                if session.currentTrack != nil {
                    RadialGradient(colors: [session.artworkColors.secondary.opacity(0.17), .clear],
                                   center: UnitPoint(x: 0.5, y: 0.4), startRadius: 0,
                                   endRadius: screen.size.height * 0.68)
                    TimelineView(.animation(minimumInterval: 1.0 / 24,
                                            paused: reduceMotion || !(session.hasLitEdges && session.hasPlaybackMotion))) { _ in
                        let pulse = reduceMotion ? 0 : session.frame(at: ProcessInfo.processInfo.systemUptime).pulse
                        CinemaRim(colors: session.glowColors, intensity: session.brightness * (0.75 + pulse * 0.25))
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }

                VStack(spacing: 0) {
                    Spacer(minLength: 10)
                    if session.showsLyrics {
                        lyricStage.frame(maxWidth: 1050)
                    } else if let track = session.currentTrack {
                        AlbumStage(cover: session.trackCover, isDemo: session.isDemo,
                                   trackTitle: track.metadata.title, fullBleed: true)
                            .frame(width: side, height: side)
                    } else {
                        sourceStatus
                    }

                    if let track = session.currentTrack {
                        VStack(spacing: 5) {
                            Text(track.metadata.title)
                                .font(.system(size: 23, weight: .semibold))
                            Text(track.metadata.artist.isEmpty ? session.source?.title ?? "" : track.metadata.artist)
                                .font(.system(size: 14)).foregroundStyle(.white.opacity(0.65))
                        }
                        .multilineTextAlignment(.center)
                        .lineLimit(1).truncationMode(.tail)
                        .frame(maxWidth: max(side, 350))
                        .padding(.top, 16)
                        .accessibilityElement(children: .combine)

                        HStack(spacing: 12) {
                            transportButton(.back, "gobackward.15", "Назад на 15 секунд")
                            transportButton(.previous, "backward.end.fill", "Предыдущий трек")
                            transportButton(.toggle, session.hasPlaybackMotion ? "pause.fill" : "play.fill",
                                            session.hasPlaybackMotion ? "Пауза" : "Воспроизвести")
                                .keyboardShortcut(.space, modifiers: [])
                            transportButton(.next, "forward.end.fill", "Следующий трек")
                            transportButton(.forward, "goforward.15", "Вперёд на 15 секунд")
                        }
                        .padding(.top, 18)
                    }
                    HStack(spacing: 10) {
                        sourceMenu
                        Button { session.setLyricsShown(!session.showsLyrics) } label: {
                            Label(session.showsLyrics ? "Обложка" : "Текст", systemImage: session.showsLyrics ? "square.stack" : "text.quote")
                        }
                        Button { showSettings.toggle() } label: { Image(systemName: "slider.horizontal.3") }
                            .accessibilityLabel("Настройки подсветки").help("Настройки подсветки")
                            .popover(isPresented: $showSettings, arrowEdge: .top) { settings }
                        Button { session.toggleListening() } label: { Image(systemName: session.listeningState == .on ? "sun.max.fill" : "sun.max") }
                            .accessibilityLabel(listeningAction).help(listeningAction)
                        if session.currentTrack == nil || session.isDemo {
                            Button(session.isDemo ? "Выйти из демо" : "Демо") { session.toggleDemo() }
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .buttonStyle(.borderless)
                    .foregroundStyle(.white.opacity(0.72))
                    .padding(.top, 17)
                    Spacer(minLength: 20)
                }
                .padding(.horizontal, 30)
                .padding(.top, 23)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .overlay(alignment: .topTrailing) { fullScreenButton.padding(22) }
        }
        .alert("Управление плеером", isPresented: Binding(get: { session.transportIssue != nil },
                set: { if !$0 { session.transportIssue = nil } })) {
            Button("OK") { session.transportIssue = nil }
        } message: { Text(session.transportIssue ?? "") }
    }

    private func transportButton(_ action: TransportAction, _ icon: String, _ title: String) -> some View {
        let primary = action == .toggle
        let unavailable = session.isDemo && (action == .previous || action == .next)
        return Button { session.transport(action) } label: {
            Image(systemName: icon)
                .font(.system(size: primary ? 21 : 15, weight: .semibold))
                .frame(width: primary ? 57 : 43, height: primary ? 57 : 43)
                .contentShape(Circle())
        }
        .buttonStyle(TransportButtonStyle(primary: primary))
        .disabled(unavailable || session.transportBusy)
        .opacity(unavailable ? 0.35 : 1)
        .accessibilityLabel(title)
        .help(unavailable ? "В демо один трек" : title)
    }

    private var fullScreenButton: some View {
        let title = session.isFullScreen ? "Выйти из полноэкранного режима" : "На весь экран"
        return Button { session.toggleFullScreen?() } label: {
            Image(systemName: session.isFullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
        }
        .buttonStyle(QuietButtonStyle(accent: foreground))
        .accessibilityLabel(title)
        .help(title)
    }

    private var player: some View {
        VStack(spacing: 0) {
            toolbar
            stage
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
        .background {
            PlayerAtmosphere(color: session.artworkColors.secondary, hasTrack: session.currentTrack != nil)
        }
        .overlay {
            if session.currentTrack != nil || session.hasLitEdges {
                let reactsToAudio = session.listeningState == .on || (session.isDemo && session.isFollowingDemo)
                TimelineView(.animation(minimumInterval: 1.0 / 24.0,
                                        paused: reduceMotion || !reactsToAudio)) { _ in
                    let audio = session.frame(at: ProcessInfo.processInfo.systemUptime)
                    WindowRim(colors: session.glowColors,
                              strength: session.brightness * (0.39 + (reduceMotion ? 0 : audio.pulse * 0.53)))
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Text("Lyreo")
                .font(.system(size: 16, weight: .semibold, design: .serif))
            Spacer(minLength: 12)
            sourceMenu
            fullScreenButton

            Button {
                session.toggleDemo()
            } label: {
                Label(session.isDemo ? "Выйти из демо" : "Демо",
                      systemImage: session.isDemo ? "stop.fill" : "play.fill")
            }
            .buttonStyle(QuietButtonStyle(accent: session.isDemo ? accent : foreground))
            .help(session.isDemo ? "Вернуться к выбранному источнику" : "Посмотреть Lyreo на демотреке")

            Button {
                session.toggleListening()
            } label: {
                Image(systemName: session.listeningState == .on ? "sun.max.fill" : "sun.max")
            }
            .buttonStyle(QuietButtonStyle(accent: session.hasLitEdges ? accent : foreground))
            .accessibilityLabel(listeningAction)
            .help(listeningAction)

            Button {
                session.isPinned.toggle()
            } label: {
                Image(systemName: session.isPinned ? "pin.fill" : "pin")
            }
            .buttonStyle(QuietButtonStyle(accent: session.isPinned ? accent : foreground))
            .accessibilityLabel(session.isPinned ? "Открепить окно" : "Закрепить окно поверх других")
            .help(session.isPinned ? "Открепить окно" : "Поверх других окон")

            Button {
                showSettings.toggle()
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .buttonStyle(QuietButtonStyle(accent: foreground))
            .accessibilityLabel("Настройки")
            .help("Настроить подсветку и синхронизацию")
            .popover(isPresented: $showSettings, arrowEdge: .bottom) {
                settings
            }
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.leading, 82)
        .padding(.trailing, 22)
        .padding(.top, 5)
        .frame(height: 49)
    }

    private var sourceMenu: some View {
        Menu {
            ForEach(PlayerSource.allCases) { source in
                Button { session.select(source) } label: {
                    if session.source == source {
                        Label(source.title, systemImage: "checkmark")
                    } else {
                        Text(source.title)
                    }
                }
            }
            if session.source != nil {
                Divider()
                Button("Отключить источник") { session.select(nil) }
            }
        } label: {
            Label(session.source?.title ?? "Источник", systemImage: "music.note")
                .fixedSize()
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .fixedSize()
        .accessibilityLabel("Источник")
        .accessibilityValue(session.source?.title ?? "Источник не выбран")
        .help("Выбрать Spotify, Apple Music или YouTube")
    }

    @ViewBuilder
    private var stage: some View {
        if session.showsLyrics {
            lyricStage
        } else if let track = session.currentTrack {
            AlbumStage(cover: session.trackCover, isDemo: session.isDemo, trackTitle: track.metadata.title)
        } else {
            sourceStatus
        }
    }

    @ViewBuilder
    private var sourceStatus: some View {
        if let source = session.source {
            switch session.playerState {
            case .automation:
                notice("Разреши доступ к плееру",
                       detail: "В разделе «Автоматизация» разреши Lyreo читать \(source.appName).") {
                    action("Настройки доступа") { session.openPrivacySettings() }
                    action("Проверить снова") { session.reconnect() }
                }
            case .browserSetting:
                notice("Подключи вкладку YouTube", detail: source.browserHelp) {
                    action("Проверить снова") { session.reconnect() }
                }
            case .closed:
                notice("Открой \(source.appName)", detail: source.playbackHelp) {
                    action("Открыть \(source.appName)") { session.openPlayer() }
                }
            case .connecting:
                loading("Подключаем \(source.title)")
            case .unavailable:
                notice("Источник не ответил", detail: "Проверь, открыт ли плеер, и подключись снова.") {
                    action("Подключить снова") { session.reconnect() }
                }
            default:
                notice("Включи музыку", detail: source.playbackHelp) {}
            }
        } else {
            notice("Включи музыку", detail: "Выбери плеер в меню «Источник» или открой демо.") {}
        }
    }

    private var footer: some View {
        HStack(spacing: 17) {
            if let track = session.currentTrack {
                trackIdentity(track)
                    .frame(idealWidth: 210, maxWidth: 246, alignment: .leading)
                    .layoutPriority(1)
                trackProgress(track)
                if session.isDemo {
                    Button {
                        session.toggleDemoPlayback()
                    } label: {
                        Image(systemName: session.isFollowingDemo ? "pause.fill" : "play.fill")
                    }
                    .buttonStyle(QuietButtonStyle(accent: foreground))
                    .accessibilityLabel(session.isFollowingDemo ? "Пауза демотрека" : "Воспроизвести демотрек")
                    .help(session.isFollowingDemo ? "Пауза демотрека" : "Воспроизвести демотрек")
                }
            } else {
                Spacer(minLength: 0)
            }

            Picker("Вид плеера", selection: Binding(get: { session.showsLyrics }, set: session.setLyricsShown)) {
                Text("Обложка").tag(false)
                Text("Текст").tag(true)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 151)
            .accessibilityLabel("Вид плеера")
            .help("Переключить обложку и текст песни")
        }
        .padding(.horizontal, 25)
        .padding(.vertical, 12)
        .frame(minHeight: 66)
        .background {
            Rectangle().fill(.black.opacity(0.18))
                .overlay(alignment: .top) { Rectangle().fill(rule).frame(height: 1) }
        }
    }

    private func trackIdentity(_ track: Track) -> some View {
        HStack(spacing: 10) {
            if session.showsLyrics {
                AlbumThumbnail(cover: session.trackCover, isDemo: session.isDemo)
                    .frame(width: 38, height: 38)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(track.metadata.title)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .help(track.metadata.title)
                let credit = track.metadata.artist.isEmpty ? session.source?.title : track.metadata.artist
                if let credit {
                    Text(credit)
                        .font(.system(size: 12))
                        .foregroundStyle(muted)
                        .lineLimit(1)
                        .help(credit)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func trackProgress(_ track: Track) -> some View {
        TimelineView(.animation(minimumInterval: 0.08, paused: !session.hasPlaybackMotion)) { _ in
            let position = session.position(at: ProcessInfo.processInfo.systemUptime)
            let elapsed = timeString(position)
            let duration = timeString(track.duration)
            HStack(spacing: 9) {
                Text(elapsed)
                GeometryReader { proxy in
                    Capsule().fill(Color.white.opacity(0.14))
                        .overlay(alignment: .leading) {
                            Capsule().fill(accent)
                                .frame(width: proxy.size.width * min(1, max(0, position / track.duration)))
                        }
                }
                .frame(height: 3)
                Text(duration)
            }
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(muted)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Позиция воспроизведения")
            .accessibilityValue("\(elapsed) из \(duration)")
        }
    }

    private var lyricStage: some View {
        let state = session.displayedLyrics
        return VStack(spacing: 5) {
            HStack {
                if let label = state.modeLabel {
                    Text(label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(muted)
                }
                Spacer()
                themeMenu
            }
            .padding(.top, 8)

            lyricContent(state)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 12) {
                Button {
                    session.importLyrics()
                } label: {
                    Label("Открыть .lrc", systemImage: "folder")
                }
                .buttonStyle(QuietButtonStyle(accent: foreground))
                Spacer()
                switch state {
                case .timed(_, .catalog), .plain:
                    Link("Текст из LRCLIB", destination: URL(string: "https://lrclib.net")!)
                        .foregroundStyle(muted)
                case .timed(_, .file):
                    Text("Локальный файл").foregroundStyle(muted)
                default:
                    EmptyView()
                }
            }
            .font(.system(size: 11))
            .padding(.bottom, 11)
        }
        .padding(.horizontal, 34)
    }

    private var themeMenu: some View {
        Menu {
            ForEach(LyricStyleGroup.allCases) { group in
                Menu(group.title) {
                    ForEach(group.styles) { style in
                        Button {
                            session.lyricStyle = style
                        } label: {
                            if session.lyricStyle == style {
                                Label(style.title, systemImage: "checkmark")
                            } else {
                                Text(style.title)
                            }
                        }
                    }
                }
            }
            Divider()
            Menu("Шрифт") {
                ForEach(LyricTypeface.allCases) { typeface in
                    Button {
                        session.lyricTypeface = typeface
                    } label: {
                        if session.lyricTypeface == typeface {
                            Label(typeface.title, systemImage: "checkmark")
                        } else {
                            Text(typeface.title)
                        }
                    }
                }
            }
        } label: {
            Label(session.lyricStyle.title, systemImage: "textformat")
                .font(.system(size: 12, weight: .semibold))
                .fixedSize()
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .fixedSize()
        .accessibilityLabel("Тема текста")
        .accessibilityValue(session.lyricStyle.title)
        .help("Выбрать тему или шрифт текста")
    }

    @ViewBuilder
    private func lyricContent(_ state: LyricsState) -> some View {
        switch state {
        case .timed(let sheet, _):
            TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !session.hasPlaybackMotion)) { _ in
                let now = ProcessInfo.processInfo.systemUptime
                let position = max(0, session.position(at: now) + session.offset)
                let pulse = session.hasPlaybackMotion ? session.frame(at: now).pulse : 0
                LyricScene(frame: LyricFrame(sheet: sheet, position: position), style: session.lyricStyle,
                           palette: session.glowColors, typeface: session.lyricTypeface,
                           pulse: pulse, reduceMotion: reduceMotion)
            }
            .frame(maxWidth: 900)
        case .plain(let text):
            ScrollView {
                Text(text)
                    .font(session.lyricTypeface.font(size: 26, theme: .system(size: 26, design: .serif)))
                    .lineSpacing(7)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: 680)
        case .loading:
            loading("Ищем текст для этого трека")
        case .missing:
            notice("Текст не нашёлся", detail: "Открой свой файл .lrc для этой версии песни.") {}
        case .instrumental:
            notice("Инструментальный трек", detail: nil) {}
        case .unavailable:
            notice("LRCLIB не ответил", detail: "Повтори поиск или открой локальный файл с текстом.") {
                action("Повторить поиск") { session.reloadLyrics() }
            }
        case .empty:
            sourceStatus
        }
    }

    private var listeningAction: String {
        switch session.listeningState {
        case .off: "Включить подсветку экрана"
        case .connecting: "Отменить подключение к системному звуку"
        case .on: "Выключить подсветку экрана"
        case .failed: "Повторить подключение к системному звуку"
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Подсветка").font(.headline)
            Picker("Цвет", selection: $session.palette) {
                ForEach(GlowPalette.allCases) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            Slider(value: $session.brightness, in: 0.08...1) { Text("Яркость") }
                .tint(accent)
            Slider(value: $session.sensitivity, in: 0...1) { Text("Чувствительность") }
                .tint(accent)
            if case .failed(let error) = session.listeningState {
                Button("Настройки доступа к звуку") { session.openPrivacySettings(audio: true) }
                    .buttonStyle(.link)
                    .help(error)
            }
            Divider()
            HStack {
                Slider(value: $session.offset, in: -8...8, step: 0.1) { Text("Сдвиг текста") }
                    .tint(accent)
                    .help("Увеличь сдвиг, если текст запаздывает.")
                Button {
                    session.offset = 0
                } label: {
                    Text(String(format: "%+.1f с", session.offset)).monospacedDigit()
                }
                .buttonStyle(QuietButtonStyle(accent: foreground))
                .accessibilityLabel("Сбросить сдвиг")
            }
        }
        .padding(19)
        .frame(width: 310)
    }

    private func loading(_ title: String) -> some View {
        HStack(spacing: 9) {
            ProgressView().controlSize(.small)
            Text(title).font(.system(size: 13)).foregroundStyle(muted)
        }
    }

    private func notice<Actions: View>(_ title: String, detail: String?,
                                       @ViewBuilder actions: () -> Actions) -> some View {
        VStack(spacing: 12) {
            Text(title)
                .font(.system(size: 35, weight: .medium, design: .serif))
                .tracking(-0.6)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(muted)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8, content: actions)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 440)
        .padding(.horizontal, 24)
    }

    private func action(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(QuietButtonStyle(accent: accent))
    }
}

private struct QuietButtonStyle: ButtonStyle {
    let accent: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(accent)
            .padding(.horizontal, 9)
            .frame(minHeight: 29)
            .background(Color.white.opacity(configuration.isPressed ? 0.14 : 0.055),
                        in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
    }
}

private func timeString(_ value: Double) -> String {
    let seconds = Int(min(360_000, max(0, value)))
    return "\(seconds / 60):" + String(format: "%02d", seconds % 60)
}

private struct TransportButtonStyle: ButtonStyle {
    let primary: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white.opacity(primary ? 1 : 0.86))
            .background(.white.opacity(configuration.isPressed ? 0.26 : primary ? 0.16 : 0.095), in: Circle())
            .overlay { Circle().strokeBorder(.white.opacity(0.075), lineWidth: 1) }
    }
}
