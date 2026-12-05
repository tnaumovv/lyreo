import SwiftUI

private let ink = Color(red: 0.065, green: 0.059, blue: 0.071)
private let panelTone = Color(red: 0.093, green: 0.082, blue: 0.097)
private let foreground = Color(red: 0.975, green: 0.935, blue: 0.910)
private let muted = Color(red: 0.70, green: 0.64, blue: 0.66)
private let rule = Color.white.opacity(0.095)

struct PlayerView: View {
    @ObservedObject var session: OvertoneSession
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Rectangle().fill(rule).frame(height: 1)
            HStack(spacing: 0) {
                sidebar
                    .frame(width: 246)
                    .background(panelTone)
                Rectangle().fill(rule).frame(width: 1)
                LyricStage(session: session)
            }
        }
        .background(ink)
        .foregroundStyle(foreground)
        .preferredColorScheme(.dark)
        .alert("Файл с текстом", isPresented: Binding(
            get: { session.importIssue != nil }, set: { if !$0 { session.importIssue = nil } }
        )) {
            Button("OK") { session.importIssue = nil }
        } message: {
            Text(session.importIssue ?? "")
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Image(systemName: "waveform.path")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(session.palette.accent)
                .accessibilityHidden(true)
            Text("Обертон")
                .font(.system(size: 16, weight: .semibold))
            Spacer(minLength: 10)

            Menu {
                ForEach(PlayerSource.allCases) { source in
                    Button { session.select(source) } label: {
                        Label(source.title, systemImage: session.source == source ? "checkmark" : "music.note")
                    }
                }
                if session.source != nil {
                    Divider()
                    Button("Отключить источник") { session.select(nil) }
                }
            } label: {
                Label(session.source?.title ?? "Источник", systemImage: "music.note")
                    .font(.system(size: 12, weight: .medium))
                    .fixedSize()
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.visible)
            .fixedSize()
            .accessibilityLabel("Источник текста")
            .help("Выбрать Spotify, Apple Music или YouTube")

            Button {
                session.toggleDemo()
            } label: {
                Label(session.isDemo ? "Выйти из демо" : "Демо",
                      systemImage: session.isDemo ? "stop.fill" : "play.fill")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(QuietButtonStyle(accent: session.isDemo ? session.palette.accent : foreground))
            .help(session.isDemo ? "Вернуться к выбранному источнику" : "Посмотреть анимацию на демотреке")

            Button {
                session.isPinned.toggle()
            } label: {
                Image(systemName: session.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 13, weight: .medium))
                    .padding(.vertical, 2)
            }
            .buttonStyle(QuietButtonStyle(accent: session.isPinned ? session.palette.accent : foreground))
            .accessibilityLabel(session.isPinned ? "Открепить окно" : "Закрепить окно поверх других")
            .help(session.isPinned ? "Открепить окно" : "Поверх других окон")

            Button {
                showSettings.toggle()
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 15, weight: .medium))
            }
            .buttonStyle(QuietButtonStyle(accent: foreground))
            .accessibilityLabel("Настройки")
            .help("Настроить подсветку и синхронизацию")
            .popover(isPresented: $showSettings, arrowEdge: .bottom) {
                settings
            }
        }
        .padding(.leading, 82)
        .padding(.trailing, 18)
        .padding(.top, 5)
        .frame(height: 56)
        .background(ink)
    }

    private var sidebar: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !session.hasPlaybackMotion && !session.hasLitEdges)) { _ in
            let now = ProcessInfo.processInfo.systemUptime
            let audio = session.frame(at: now)
            let position = session.position(at: now)
            let track = session.currentTrack
            VStack(alignment: .leading, spacing: 0) {
                DiscArtwork(palette: session.palette, energy: audio.level, active: track != nil)
                    .frame(width: 188, height: 188)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 25)
                    .accessibilityHidden(true)

                Text(track?.metadata.title ?? "Нет трека")
                    .font(.system(size: 25, weight: .medium))
                    .tracking(-0.7)
                    .lineLimit(2)
                    .minimumScaleFactor(0.78)
                    .padding(.bottom, 6)
                Text(track.map { $0.metadata.artist.isEmpty ? (session.source?.title ?? "") : $0.metadata.artist }
                    ?? (session.source?.title ?? "Spotify, Apple Music или YouTube"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(muted)
                    .lineLimit(2)
                    .padding(.bottom, 19)

                if let track {
                    trackPosition(position, duration: track.duration)
                } else {
                    Capsule().fill(rule).frame(height: 3)
                }

                if session.isDemo {
                    Button {
                        session.toggleDemoPlayback()
                    } label: {
                        Label(session.isFollowingDemo ? "Пауза" : "Продолжить",
                              systemImage: session.isFollowingDemo ? "pause.fill" : "play.fill")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(QuietButtonStyle(accent: foreground))
                    .padding(.top, 12)
                }

                Spacer(minLength: 20)

                VStack(alignment: .leading, spacing: 10) {
                    Rectangle().fill(rule).frame(height: 1).padding(.bottom, 4)
                    HStack(spacing: 7) {
                        Circle()
                            .fill(session.hasLitEdges ? session.palette.accent : muted.opacity(0.6))
                            .frame(width: 6, height: 6)
                        Text(listeningLabel)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(muted)
                    }

                    Button { session.toggleListening() } label: {
                        Label(listeningAction, systemImage: session.listeningState == .on ? "speaker.slash" : "waveform")
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .buttonStyle(FillButtonStyle(accent: session.palette.accent, filled: session.listeningState != .on))

                    if case .failed(let error) = session.listeningState {
                        Button("Настройки доступа") { session.openPrivacySettings(audio: true) }
                            .buttonStyle(.link)
                            .font(.system(size: 11))
                            .help(error)
                    }
                }
            }
            .padding(22)
            .padding(.top, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var listeningLabel: String {
        switch session.listeningState {
        case .off: session.isDemo ? "Подсветка в демо" : "Системный звук выключен"
        case .connecting: "Подключение к системному звуку"
        case .on: session.hasHeardAudio ? "Системный звук подключён" : "Ожидание системного звука"
        case .failed: "Проверь доступ к системному звуку"
        }
    }

    private var listeningAction: String {
        switch session.listeningState {
        case .off: "Включить подсветку"
        case .connecting: "Отменить подключение"
        case .on: "Выключить подсветку"
        case .failed: "Повторить"
        }
    }

    private func trackPosition(_ position: Double, duration: Double) -> some View {
        VStack(spacing: 8) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.10))
                    Capsule().fill(session.palette.accent)
                        .frame(width: proxy.size.width * min(1, max(0, position / duration)))
                }
            }
            .frame(height: 3)
            HStack {
                Text(timeString(position))
                Spacer()
                Text(timeString(duration))
            }
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(muted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Позиция воспроизведения")
        .accessibilityValue("\(timeString(position)) из \(timeString(duration))")
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 17) {
            Text("Подсветка")
                .font(.headline)
            HStack(spacing: 11) {
                ForEach(GlowPalette.allCases) { choice in
                    Button {
                        session.palette = choice
                    } label: {
                        HStack(spacing: 5) {
                            Circle().fill(choice.accent).frame(width: 10, height: 10)
                            Text(choice.title)
                        }
                        .font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(QuietButtonStyle(accent: session.palette == choice ? choice.accent : foreground))
                    .accessibilityAddTraits(session.palette == choice ? .isSelected : [])
                }
            }
            Slider(value: $session.brightness, in: 0.08...1) { Text("Яркость") }
                .tint(session.palette.accent)
            Slider(value: $session.sensitivity, in: 0...1) { Text("Чувствительность") }
                .tint(session.palette.accent)
            Divider()
            HStack {
                Slider(value: $session.offset, in: -8...8, step: 0.1) { Text("Сдвиг текста") }
                    .tint(session.palette.accent)
                Button {
                    session.offset = 0
                } label: {
                    Text(String(format: "%+.1f с", session.offset))
                        .font(.system(size: 11, design: .monospaced))
                }
                .buttonStyle(QuietButtonStyle(accent: foreground))
                .help("Сбросить сдвиг")
            }
            Text("Увеличь сдвиг, если текст запаздывает.")
                .font(.caption)
                .foregroundStyle(muted)
        }
        .padding(19)
        .frame(width: 320)
        .background(panelTone)
    }
}

private struct LyricStage: View {
    @ObservedObject var session: OvertoneSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !session.hasPlaybackMotion && !session.hasLitEdges)) { _ in
            let now = ProcessInfo.processInfo.systemUptime
            let audio = session.frame(at: now)
            let position = max(0, session.position(at: now) + session.offset)
            let state = session.displayedLyrics

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Текст песни")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(foreground)
                    Spacer()
                    if let label = state.modeLabel {
                        HStack(spacing: 6) {
                            Circle().fill(session.palette.accent).frame(width: 5, height: 5)
                            Text(label)
                        }
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(muted)
                    }
                }
                .padding(.top, 28)
                Spacer(minLength: 16)

                if session.source != nil && !session.isDemo && session.playerState == .automation {
                    message("Разреши доступ к плееру", icon: "lock", detail: "В разделе «Автоматизация» разреши Обертону читать \(session.source?.appName ?? "плеер").") {
                        action("Настройки доступа") { session.openPrivacySettings() }
                        action("Проверить снова") { session.reconnect() }
                    }
                } else if session.source != nil && !session.isDemo && session.playerState == .browserSetting {
                    message("Подключи вкладку YouTube", icon: "play.rectangle",
                            detail: session.source?.browserHelp ?? "") {
                        action("Проверить снова") { session.reconnect() }
                    }
                } else if session.source != nil && !session.isDemo && session.playerState == .closed {
                    message("Открой \(session.source?.appName ?? "плеер")", icon: "play.circle",
                            detail: session.source?.playbackHelp ?? "") {
                        action("Открыть \(session.source?.appName ?? "плеер")") { session.openPlayer() }
                    }
                } else {
                    content(state, position: position)
                }
                Spacer(minLength: 16)

                HStack(spacing: 12) {
                    Button {
                        session.importLyrics()
                    } label: {
                        Label("Открыть .lrc", systemImage: "folder")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(QuietButtonStyle(accent: muted))
                    Spacer()
                    switch state {
                    case .timed(_, .catalog), .plain:
                        Link("Текст из LRCLIB", destination: URL(string: "https://lrclib.net")!)
                            .font(.system(size: 11))
                            .foregroundStyle(muted)
                    case .timed(_, .file):
                        Text("Локальный файл")
                            .font(.system(size: 11))
                            .foregroundStyle(muted)
                    default:
                        EmptyView()
                    }
                }
                .padding(.bottom, 23)
            }
            .padding(.horizontal, 40)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(alignment: .bottomTrailing) {
                StageLight(palette: session.palette, energy: reduceMotion ? 0 : audio.pulse)
            }
        }
    }

    @ViewBuilder
    private func content(_ state: LyricsState, position: Double) -> some View {
        switch state {
        case .timed(let sheet, _):
            LyricLines(sheet: sheet, position: position, accent: session.palette.colors.1, reduceMotion: reduceMotion)
        case .plain(let text):
            ScrollView {
                Text(text)
                    .font(.custom("Georgia", size: 24))
                    .foregroundStyle(foreground)
                    .lineSpacing(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: 310)
        case .loading:
            HStack(spacing: 11) {
                ProgressView().controlSize(.small)
                Text("Ищем текст для этого трека")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(muted)
            }
        case .missing:
            message("Текст не нашёлся", icon: "text.alignleft",
                    detail: "Можно открыть свой файл .lrc с таймингами для этой версии песни.") {}
        case .instrumental:
            message("Инструментальный трек", icon: "music.note",
                    detail: "Подсветка продолжает реагировать на звук.") {}
        case .unavailable:
            message("LRCLIB не ответил", icon: "network.slash",
                    detail: "Повтори поиск или открой локальный файл с текстом.") {
                action("Повторить поиск") { session.reloadLyrics() }
            }
        case .empty:
            if session.playerState == .connecting, session.source != nil {
                HStack(spacing: 11) {
                    ProgressView().controlSize(.small)
                    Text("Подключаем \(session.source?.title ?? "источник")")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(muted)
                }
            } else if session.playerState == .unavailable, session.source != nil {
                message("Источник не ответил", icon: "wifi.slash",
                        detail: "Проверь, открыт ли плеер, и подключись снова.") {
                    action("Подключить снова") { session.reconnect() }
                }
            } else {
                message(session.source == nil ? "Включи\nлюбимую песню" : "Включи музыку",
                        icon: "waveform",
                        detail: session.source == nil
                            ? "Выбери Spotify, Apple Music или YouTube в меню «Источник», чтобы увидеть текст в такт."
                            : (session.source?.playbackHelp ?? "")) {}
            }
        }
    }

    private func message<Actions: View>(_ title: String, icon: String, detail: String,
                                        @ViewBuilder actions: () -> Actions) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(session.palette.accent)
                .accessibilityHidden(true)
            Text(title)
                .font(.custom("Georgia", size: 42, relativeTo: .largeTitle))
                .tracking(-1.45)
                .foregroundStyle(foreground)
                .lineLimit(3)
                .minimumScaleFactor(0.75)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(.system(size: 13))
                .foregroundStyle(muted)
                .lineSpacing(4)
                .frame(maxWidth: 380, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8, content: actions)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func action(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(QuietButtonStyle(accent: session.palette.accent))
    }
}

private struct LyricLines: View {
    let sheet: LyricSheet
    let position: Double
    let accent: NSColor
    let reduceMotion: Bool

    var body: some View {
        let index = sheet.activeIndex(at: position)
        let next = sheet.lines.indices.first { !sheet.lines[$0].text.isEmpty && sheet.lines[$0].start > position }
        let active = index.flatMap { sheet.lines[$0].text.isEmpty ? nil : $0 }
        let centered = active ?? next
        let previous = centered.flatMap { current in
            sheet.lines.indices.last { $0 < current && !sheet.lines[$0].text.isEmpty }
        }
        let following = centered.flatMap { current in
            sheet.lines.indices.first { $0 > current && !sheet.lines[$0].text.isEmpty }
        }

        VStack(alignment: .leading, spacing: 22) {
            neighbor(previous, lower: false)
            ZStack(alignment: .leading) {
                if let centered {
                    let line = sheet.lines[centered]
                    Text(active == nil ? AttributedString(line.text) : highlighted(line))
                        .font(.custom("Georgia", size: 48, relativeTo: .largeTitle))
                        .tracking(-1.55)
                        .foregroundStyle(active == nil ? muted.opacity(0.83) : foreground)
                        .lineSpacing(4)
                        .minimumScaleFactor(0.65)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel(line.text)
                        .id(centered)
                        .transition(reduceMotion ? .identity : .asymmetric(
                            insertion: .opacity.combined(with: .offset(y: 11)),
                            removal: .opacity.combined(with: .offset(y: -7))
                        ))
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(muted)
                        .accessibilityLabel("Инструментальная пауза")
                }
            }
            .frame(minHeight: 72)
            neighbor(following, lower: true)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: centered)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func neighbor(_ index: Int?, lower: Bool) -> some View {
        Text(index.map { sheet.lines[$0].text } ?? "")
            .font(.custom("Georgia", size: lower ? 22 : 19))
            .foregroundStyle(muted.opacity(lower ? 0.81 : 0.63))
            .lineLimit(2)
            .frame(minHeight: 24, alignment: .leading)
            .accessibilityHidden(index == nil)
    }

    private func highlighted(_ line: LyricLine) -> AttributedString {
        guard !line.words.isEmpty else { return AttributedString(line.text) }
        let neutral = NSColor(srgbRed: 0.81, green: 0.75, blue: 0.77, alpha: 1)
        let played = NSColor(srgbRed: 1, green: 0.92, blue: 0.83, alpha: 1)
        let activeColor = accent.blended(withFraction: 0.20, of: played) ?? accent
        var result = AttributedString()
        for word in line.words {
            let progress = word.progress(at: position)
            if progress == 0 || position >= word.end {
                var segment = AttributedString(word.text)
                segment.foregroundColor = Color(nsColor: progress == 0 ? neutral : played)
                result.append(segment)
                continue
            }
            let sweep = Double(word.text.count) * progress
            for (index, character) in word.text.enumerated() {
                let amount = min(1, max(0, sweep - Double(index)))
                var glyph = AttributedString(String(character))
                glyph.foregroundColor = Color(nsColor: neutral.blended(withFraction: amount, of: activeColor) ?? activeColor)
                result.append(glyph)
            }
        }
        return result
    }
}

private struct StageLight: View {
    let palette: GlowPalette
    let energy: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color(red: 0.079, green: 0.065, blue: 0.085)
                RadialGradient(colors: [palette.secondary.opacity(0.16 + energy * 0.08), .clear],
                               center: UnitPoint(x: 0.86, y: 0.78),
                               startRadius: 12, endRadius: geometry.size.width * 0.93)
                RadialGradient(colors: [palette.accent.opacity(0.13), .clear],
                               center: UnitPoint(x: 0.12, y: 1.03),
                               startRadius: 6, endRadius: geometry.size.width * 0.68)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct DiscArtwork: View {
    let palette: GlowPalette
    let energy: Double
    let active: Bool

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) / 2 - 2
            let scale = active ? 1.0 : 0.64
            let disk = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                               width: radius * 2, height: radius * 2))
            context.fill(disk, with: .linearGradient(
                Gradient(colors: [palette.secondary.opacity(0.13 * scale), ink, ink]),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            for index in 0..<23 {
                let ring = radius - Double(index) * 3.1
                let outline = Path(ellipseIn: CGRect(x: center.x - ring, y: center.y - ring,
                                                       width: ring * 2, height: ring * 2))
                let opacity = index.isMultiple(of: 5) ? 0.24 + energy * 0.14 : 0.07
                context.stroke(outline, with: .color(palette.secondary.opacity(opacity * scale)), lineWidth: 0.75)
            }

            let label = Path(ellipseIn: CGRect(x: center.x - 25, y: center.y - 25, width: 50, height: 50))
            context.fill(label, with: .linearGradient(Gradient(colors: [palette.secondary, palette.accent]),
                startPoint: CGPoint(x: center.x - 28, y: center.y - 24),
                endPoint: CGPoint(x: center.x + 28, y: center.y + 24)))
            let hole = Path(ellipseIn: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6))
            context.fill(hole, with: .color(ink))

            var arc = Path()
            arc.addArc(center: center, radius: radius - 10, startAngle: .degrees(206), endAngle: .degrees(285), clockwise: false)
            context.stroke(arc, with: .color(palette.accent.opacity((0.56 + energy * 0.33) * scale)),
                           style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        }
    }
}

private struct QuietButtonStyle: ButtonStyle {
    let accent: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(accent)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Color.white.opacity(configuration.isPressed ? 0.12 : 0.048),
                        in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
    }
}

private struct FillButtonStyle: ButtonStyle {
    let accent: Color
    let filled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(filled ? ink : foreground)
            .padding(.vertical, 10)
            .padding(.horizontal, 13)
            .background(filled ? accent.opacity(configuration.isPressed ? 0.79 : 1) :
                            Color.white.opacity(configuration.isPressed ? 0.13 : 0.073),
                        in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
    }
}

private func timeString(_ value: Double) -> String {
    let seconds = Int(min(360_000, max(0, value)))
    return "\(seconds / 60):" + String(format: "%02d", seconds % 60)
}
