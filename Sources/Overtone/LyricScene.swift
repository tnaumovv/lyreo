import SwiftUI

// The playback clock supplies every phase, so changing style, pausing, and
// seeking all land on the same frame without restarting an animation.
struct LyricScene: View {
    let frame: LyricFrame
    let style: LyricStyle
    let palette: GlowColors
    let typeface: LyricTypeface
    let pulse: Double
    let reduceMotion: Bool

    private let cream = Color(red: 0.98, green: 0.94, blue: 0.88)
    private let paper = Color(red: 0.94, green: 0.87, blue: 0.76)
    private let printerInk = Color(red: 0.18, green: 0.12, blue: 0.10)

    private var accent: Color { palette.accent }
    private var hit: Double { reduceMotion ? 0 : pulse }
    private var arrival: Double {
        guard let start = frame.active?.start, !reduceMotion else { return 0 }
        return pow(max(0, 1 - (frame.position - start) / 0.42), 3)
    }

    var body: some View {
        GeometryReader { proxy in
            let unit = min(1.25, max(0.68, min(proxy.size.width / 580, proxy.size.height / 332)))
            Group {
                if let current = frame.active {
                    composition(current, unit: unit)
                } else {
                    instrumental(unit: unit)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    @ViewBuilder
    private func composition(_ current: LyricLine, unit: Double) -> some View {
        switch style {
        case .nocturne:
            stack(current, size: 54 * unit, context: 20 * unit, alignment: .center)
                .offset(y: 8 * arrival)
                .opacity(1 - 0.12 * arrival)
        case .chorus:
            VStack(spacing: 18 * unit) {
                neighbor(frame.previous, size: 20 * unit, opacity: 0.54, alignment: .center)
                line(current, size: 47 * unit, weight: .bold, alignment: .center)
                    .scaleEffect(1 - 0.055 * arrival)
                neighbor(frame.upcoming, size: 20 * unit, opacity: 0.68, alignment: .center)
            }
            .padding(.horizontal, 14)
        case .cascade:
            VStack(spacing: 13 * unit) {
                neighbor(frame.previous, size: 20 * unit, opacity: 0.55, alignment: .leading)
                line(current, size: 46 * unit, weight: .semibold, alignment: .center)
                    .offset(x: -22 * arrival)
                neighbor(frame.upcoming, size: 22 * unit, opacity: 0.72, alignment: .trailing)
            }
        case .solo:
            VStack(spacing: 15 * unit) {
                if let word = frame.currentWord ?? current.words.last(where: { $0.start <= frame.position }) {
                    Text(word.text.trimmingCharacters(in: .whitespaces))
                        .font(typeface.font(size: 88 * unit, weight: .heavy,
                                           theme: .system(size: 88 * unit, weight: .heavy)))
                        .foregroundStyle(cream)
                        .lineLimit(1)
                        .minimumScaleFactor(0.38)
                        .scaleEffect(1 + 0.04 * hit - 0.045 * arrival)
                        .accessibilityHidden(true)
                    line(current, size: 23 * unit, alignment: .center)
                } else {
                    line(current, size: 57 * unit, weight: .heavy, alignment: .center)
                        .scaleEffect(1 - 0.065 * arrival + 0.025 * hit)
                }
            }
        case .runningOrder:
            HStack(spacing: 17 * unit) {
                Capsule().fill(accent.opacity(0.75)).frame(width: 2).padding(.vertical, 3)
                    .accessibilityHidden(true)
                stack(current, size: 40 * unit, context: 17 * unit, alignment: .leading, font: .sans)
                    .offset(y: -10 * arrival)
            }
            .fixedSize(horizontal: false, vertical: true)
        case .callAndResponse:
            VStack(spacing: 14 * unit) {
                line(current, size: 45 * unit, weight: .semibold)
                    .offset(x: -13 * arrival)
                Rectangle().fill(accent.opacity(0.46)).frame(height: 1)
                neighbor(frame.upcoming, size: 23 * unit, opacity: 0.76, alignment: .trailing)
                    .offset(x: 10 * arrival)

            }
        case .swell:
            line(current, size: 54 * unit, font: .sans, weight: .heavy, alignment: .center)
                .padding(.horizontal, 18)
                .scaleEffect(x: 1 + 0.065 * (hit + arrival), y: 1 - 0.035 * arrival)
        case .downbeat:
            VStack(alignment: .leading, spacing: 10) {
                line(current, size: 60 * unit, font: .sans, weight: .black)
                    .offset(y: 20 * arrival - 4 * hit)
                lyricRule(width: 142 * unit, height: 3)
                neighbor(frame.upcoming, size: 18 * unit, opacity: 0.69, alignment: .leading, font: .sans)
            }
        case .tide:
            VStack(spacing: 0) {
                line(current, size: 45 * unit, font: .italic, alignment: .center)
                    .offset(y: reduceMotion ? 0 : sin(frame.position * 1.65) * 7)
                ornament(.wave).frame(height: 46 * unit)
            }
        case .typewriter:
            VStack(alignment: .leading, spacing: 14) {
                line(current, size: 35 * unit, font: .mono, weight: .medium, emphasis: .type)
                    .opacity(1 - 0.18 * arrival)
                HStack(spacing: 9) {
                    Rectangle().fill(accent).frame(width: 10, height: 14).opacity(0.65 + hit * 0.35)
                    lyricRule(width: 120 * unit)
                }
                .accessibilityHidden(true)
            }
        case .fold:
            VStack(spacing: 0) {
                line(current, size: 48 * unit, alignment: .center)
                    .padding(20 * unit)
                    .background(accent.opacity(0.085))
                    .rotation3DEffect(.degrees(-28 * arrival), axis: (x: 1, y: 0, z: 0), anchor: .bottom)
                Rectangle().fill(accent.opacity(0.45)).frame(height: 1)
                neighbor(frame.upcoming, size: 18 * unit, opacity: 0.68, alignment: .center)
                    .padding(.top, 13)
            }
        case .reflection:
            VStack(spacing: 5) {
                line(current, size: 49 * unit, font: .italic, alignment: .center)
                line(current, size: 49 * unit, font: .italic, alignment: .center)
                    .scaleEffect(x: 1, y: -0.74)
                    .mask(LinearGradient(colors: [.white.opacity(0.54), .clear],
                                         startPoint: .top, endPoint: .bottom))
                    .offset(y: 4 * hit)
                    .accessibilityHidden(true)
            }
            .background(alignment: .bottom) { ornament(.wave).frame(height: 92 * unit) }
        case .orbit:
            ZStack {
                ornament(.orbit)
                VStack(spacing: 15 * unit) {
                    neighbor(frame.previous, size: 15 * unit, opacity: 0.66, alignment: .trailing)
                    line(current, size: 43 * unit, weight: .semibold, alignment: .center)
                    neighbor(frame.upcoming, size: 15 * unit, opacity: 0.72, alignment: .leading)
                }
                .padding(.horizontal, 24 * unit)
            }
        case .aperture:
            ZStack {
                ornament(.aperture)
                line(current, size: 43 * unit, weight: .semibold, alignment: .center)
                    .padding(.horizontal, 44 * unit)
            }
        case .projector:
            ZStack {
                ornament(.projector)
                line(current, size: 45 * unit, alignment: .center)
                    .padding(32 * unit)
            }
        case .constellation:
            ZStack {
                ornament(.stars)
                line(current, size: 45 * unit, alignment: .center)
                    .padding(.horizontal, 43 * unit)
            }
        case .wideAngle:
            VStack(spacing: 14 * unit) {
                neighbor(frame.previous, size: 21 * unit, opacity: 0.57, alignment: .center)
                    .rotation3DEffect(.degrees(32 + 17 * arrival), axis: (x: 1, y: 0, z: 0))
                line(current, size: 52 * unit, font: .sans, weight: .heavy, alignment: .center)
                    .scaleEffect(x: 1.03 - 0.08 * arrival, y: 1)
                neighbor(frame.upcoming, size: 21 * unit, opacity: 0.71, alignment: .center)
                    .rotation3DEffect(.degrees(-32 + 17 * arrival), axis: (x: 1, y: 0, z: 0))
            }
            .padding(.horizontal, 14)
        case .afterimage:
            ZStack(alignment: .leading) {
                if let previous = frame.previous {
                    shadowText(previous.text, size: 30 * unit, opacity: 0.22)
                        .lineLimit(1)
                        .offset(x: 13, y: -56 * unit - 12 * arrival)
                }
                shadowText(current.text, size: 49 * unit, opacity: 0.20)
                    .offset(x: 11 + 15 * arrival, y: 14 + 8 * arrival)
                line(current, size: 49 * unit)
            }
            .padding(.trailing, 15)
        case .parallax:
            ZStack(alignment: .leading) {
                ornament(.planes)
                VStack(alignment: .leading, spacing: 12 * unit) {
                    neighbor(frame.previous, size: 17 * unit, opacity: 0.58, alignment: .leading)
                        .offset(x: -18 * arrival)
                    line(current, size: 44 * unit, weight: .semibold)
                        .offset(x: 16 * arrival)
                    neighbor(frame.upcoming, size: 18 * unit, opacity: 0.75, alignment: .trailing)
                        .offset(x: 23 * arrival)
                }
                .padding(19 * unit)
            }
        case .terraces:
            VStack(alignment: .leading, spacing: 6) {
                neighbor(frame.previous, size: 16 * unit, opacity: 0.68, alignment: .leading)
                    .padding(.leading, 46 * unit)
                line(current, size: 42 * unit, font: .sans, weight: .bold)
                    .padding(13 * unit)
                    .background(accent.opacity(0.12))
                    .offset(x: 19 * arrival)
                    .padding(.leading, 22 * unit)
                neighbor(frame.upcoming, size: 19 * unit, opacity: 0.75, alignment: .leading)
                    .padding(.vertical, 8).padding(.horizontal, 13 * unit)
                    .background(Color.white.opacity(0.045))
            }
        case .refraction:
            ZStack {
                ornament(.prism)
                line(current, size: 47 * unit, font: .sans, weight: .semibold, alignment: .center)
                    .padding(.horizontal, 26 * unit)
            }
        case .horizon:
            VStack(spacing: 8) {
                Spacer(minLength: 0)
                line(current, size: 48 * unit, font: .italic, alignment: .center)
                ornament(.horizon).frame(height: 48 * unit)
                Spacer(minLength: 0)
            }
        case .letterpress:
            printPanel {
                VStack(alignment: .leading, spacing: 12 * unit) {
                    Rectangle().fill(printerInk).frame(height: 3)
                    line(current, size: 49 * unit, weight: .heavy, emphasis: .paper, ink: printerInk)
                        .scaleEffect(y: 1 - 0.10 * arrival, anchor: .bottom)
                        .opacity(1 - 0.19 * arrival)
                    Rectangle().fill(printerInk.opacity(0.58)).frame(height: 1)
                }
            }
        case .linerNotes:
            printPanel {
                VStack(alignment: .leading, spacing: 13 * unit) {
                    neighbor(frame.previous, size: 17 * unit, opacity: 0.72, alignment: .leading, ink: printerInk)
                    Rectangle().fill(printerInk.opacity(0.36)).frame(width: 52, height: 1)
                        .scaleEffect(x: 1 - 0.7 * arrival, anchor: .leading)
                    line(current, size: 37 * unit, font: .italic, emphasis: .paper, ink: printerInk)
                    neighbor(frame.upcoming, size: 17 * unit, opacity: 0.76, alignment: .leading, ink: printerInk)
                }
            }
        case .highlighter:
            printPanel {
                VStack(alignment: .leading, spacing: 9 * unit) {
                    neighbor(frame.previous, size: 17 * unit, opacity: 0.78, alignment: .leading, ink: printerInk)
                    line(current, size: 34 * unit, weight: .semibold, emphasis: .paper, ink: printerInk)
                        .padding(8 * unit)
                        .background(alignment: .leading) {
                            GeometryReader { geometry in
                                Rectangle().fill(Color(red: 0.96, green: 0.73, blue: 0.35).opacity(0.66))
                                    .frame(width: geometry.size.width * (0.25 + (reduceMotion ? 0.75 : frame.lineProgress * 0.75)))
                            }
                            .accessibilityHidden(true)
                        }
                    neighbor(frame.upcoming, size: 17 * unit, opacity: 0.78, alignment: .leading, ink: printerInk)
                }
            }
        case .broadside:
            printPanel {
                VStack(spacing: 12 * unit) {
                    line(current, size: 59 * unit, font: .sans, weight: .black,
                         alignment: .center, emphasis: .paper, ink: printerInk)
                        .scaleEffect(1 - 0.075 * arrival)
                    if let upcoming = frame.upcoming {
                        Divider().overlay(printerInk.opacity(0.35))
                        neighbor(upcoming, size: 16 * unit, opacity: 0.80, alignment: .center,
                                 font: .italic, ink: printerInk)
                    }
                }
            }
        case .telegram:
            printPanel {
                HStack(alignment: .top, spacing: 13 * unit) {
                    Image(systemName: "envelope")
                        .font(.system(size: 16 * unit, weight: .medium))
                        .foregroundStyle(printerInk)
                        .accessibilityHidden(true)
                    line(current, size: 29 * unit, font: .mono, weight: .medium,
                         emphasis: .paper, ink: printerInk)
                        .offset(x: -10 * arrival)
                        .opacity(1 - 0.22 * arrival)
                }
            }
        case .storyboard:
            HStack(spacing: 10 * unit) {
                sceneCell { neighbor(frame.previous, size: 17 * unit, opacity: 0.74, alignment: .center) }
                    .frame(maxWidth: 123 * unit)
                sceneCell {
                    line(current, size: 33 * unit, weight: .semibold, alignment: .center)
                }
                .background(accent.opacity(0.12))
                .scaleEffect(1 - 0.07 * arrival)
                sceneCell { neighbor(frame.upcoming, size: 17 * unit, opacity: 0.74, alignment: .center) }
                    .frame(maxWidth: 123 * unit)
            }
            .frame(height: 185 * unit)
        case .dialogue:
            VStack(spacing: 12 * unit) {
                if let previous = frame.previous {
                    dialogueBubble(alignment: .leading, color: .white.opacity(0.065)) {
                        Text(previous.text)
                            .font(.system(size: 16 * unit))
                            .foregroundStyle(cream.opacity(0.78))
                            .lineLimit(2)
                    }
                }
                dialogueBubble(alignment: .trailing, color: accent.opacity(0.15)) {
                    line(current, size: 33 * unit, font: .sans, weight: .semibold)
                }
                .offset(x: 12 * arrival, y: 6 * arrival)
            }
        case .marquee:
            VStack(spacing: 15 * unit) {
                Rectangle().fill(accent.opacity(0.52 + hit * 0.22)).frame(height: 1)
                line(current, size: 45 * unit, font: .mono, weight: .bold, alignment: .center)
                    .padding(.horizontal, 9)
                    .offset(x: -8 * arrival)
                Rectangle().fill(accent.opacity(0.52 + hit * 0.22)).frame(height: 1)
            }
        case .contactSheet:
            VStack(spacing: 10 * unit) {
                perforations
                line(current, size: 44 * unit, font: .italic, alignment: .center)
                    .padding(21 * unit)
                    .background(Color.black.opacity(0.54))
                    .offset(y: 13 * arrival)
                perforations
            }
            .padding(12 * unit)
            .background(Color.black.opacity(0.41))
        }
    }

    private func stack(_ current: LyricLine, size: Double, context: Double,
                       alignment: Alignment, font: Face = .serif) -> some View {
        VStack(spacing: 15) {
            neighbor(frame.previous, size: context, opacity: 0.56, alignment: alignment, font: font)
            line(current, size: size, font: font, alignment: alignment)
            neighbor(frame.upcoming, size: context, opacity: 0.69, alignment: alignment, font: font)
        }
    }

    private func instrumental(unit: Double) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "music.note")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(accent)
                .accessibilityLabel(frame.previous == nil ? "Вступление" : "Инструментальная пауза")
            neighbor(frame.upcoming, size: 29 * unit, opacity: 0.76, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line(_ lyric: LyricLine, size: Double, font: Face = .serif, weight: Font.Weight = .regular,
                      alignment: Alignment = .leading, emphasis: Emphasis = .normal, ink: Color? = nil) -> some View {
        let fixedWidth = typeface == .monospaced || (typeface == .theme && font == .mono)
        return Text(styled(lyric, emphasis: emphasis, ink: ink ?? cream))
            .font(typeface.font(size: size, weight: weight, theme: font.font(size, weight)))
            .tracking(fixedWidth ? 0 : -size * 0.019)
            .lineSpacing(3)
            .lineLimit(4)
            .minimumScaleFactor(0.43)
            .multilineTextAlignment(alignment == .center ? .center : .leading)
            .frame(maxWidth: .infinity, alignment: alignment)
            .accessibilityLabel(lyric.text)
    }

    private func neighbor(_ lyric: LyricLine?, size: Double, opacity: Double, alignment: Alignment,
                          font: Face = .serif, ink: Color? = nil) -> some View {
        Text(lyric?.text ?? "")
            .font(typeface.font(size: size, theme: font.font(size, .regular)))
            .foregroundStyle((ink ?? cream).opacity(opacity))
            .lineLimit(2)
            .minimumScaleFactor(0.67)
            .multilineTextAlignment(alignment == .center ? .center : alignment == .trailing ? .trailing : .leading)
            .frame(maxWidth: .infinity, minHeight: size, alignment: alignment)
            .accessibilityHidden(lyric == nil)
    }

    private func shadowText(_ text: String, size: Double, opacity: Double) -> some View {
        Text(text)
            .font(typeface.font(size: size, theme: .system(size: size, design: .serif)))
            .foregroundStyle(accent.opacity(opacity))
            .lineLimit(4)
            .minimumScaleFactor(0.43)
            .accessibilityHidden(true)
    }

    private func styled(_ lyric: LyricLine, emphasis: Emphasis, ink: Color) -> AttributedString {
        let paperAccent = NSColor(srgbRed: 0.52, green: 0.20, blue: 0.13, alpha: 1)
        let highlight = emphasis == .paper ? paperAccent : palette.highlight
        guard !lyric.words.isEmpty else {
            var line = AttributedString(lyric.text)
            line.foregroundColor = ink
            return line
        }

        var text = AttributedString()
        let upcoming = ink.opacity(emphasis == .type ? 0.55 : 0.73)
        let base = NSColor(srgbRed: 0.81, green: 0.75, blue: 0.70, alpha: 1)
        let white = NSColor(srgbRed: 0.98, green: 0.94, blue: 0.88, alpha: 1)
        for (index, word) in lyric.words.enumerated() {
            if index == frame.currentWordIndex && style == .nocturne && !reduceMotion {
                let sweep = Double(word.text.count) * frame.wordProgress
                for (offset, character) in word.text.enumerated() {
                    let amount = min(1, max(0, sweep - Double(offset)))
                    var glyph = AttributedString(String(character))
                    glyph.foregroundColor = Color(nsColor: base.blended(withFraction: amount, of: highlight) ?? highlight)
                    text.append(glyph)
                }
            } else if index == frame.currentWordIndex && emphasis == .type && !reduceMotion {
                let litCharacters = Int((Double(word.text.count) * frame.wordProgress).rounded(.up))
                var lit = AttributedString(String(word.text.prefix(litCharacters)))
                lit.foregroundColor = Color(nsColor: highlight)
                var resting = AttributedString(String(word.text.dropFirst(litCharacters)))
                resting.foregroundColor = upcoming
                text.append(lit)
                text.append(resting)
            } else {
                var part = AttributedString(word.text)
                if index == frame.currentWordIndex {
                    let amount = reduceMotion || emphasis == .paper ? 0 : (1 - frame.wordProgress) * 0.28
                    part.foregroundColor = Color(nsColor: highlight.blended(withFraction: amount, of: white) ?? highlight)
                } else {
                    part.foregroundColor = frame.position < word.start ? upcoming : ink
                }
                text.append(part)
            }
        }
        return text
    }

    private func lyricRule(width: Double, height: Double = 1) -> some View {
        GeometryReader { proxy in
            Rectangle().fill(accent.opacity(0.30))
            Rectangle().fill(accent)
                .frame(width: proxy.size.width * (reduceMotion ? 1 : frame.lineProgress))
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }

    private func printPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(22)
            .background(alignment: .topTrailing) {
                Rectangle().fill(paper.gradient)
                    .shadow(color: .black.opacity(0.26), radius: 14, x: 0, y: 8)
            }
    }

    private func sceneCell<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(11)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.opacity(0.18))
            .overlay { Rectangle().strokeBorder(cream.opacity(0.25), lineWidth: 1).allowsHitTesting(false) }
    }

    private func dialogueBubble<Content: View>(alignment: Alignment, color: Color,
                                              @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 15).padding(.vertical, 12)
            .background(color, in: RoundedRectangle(cornerRadius: 15))
            .frame(maxWidth: .infinity, alignment: alignment)
            .padding(alignment == .leading ? .trailing : .leading, 38)
    }

    private var perforations: some View {
        HStack(spacing: 10) {
            ForEach(0..<10) { _ in
                RoundedRectangle(cornerRadius: 2).fill(cream.opacity(0.24)).frame(height: 6)
            }
        }
        .accessibilityHidden(true)
    }

    private func ornament(_ motif: LyricOrnament.Motif) -> some View {
        LyricOrnament(motif: motif, palette: palette, pulse: hit,
                      time: reduceMotion ? 0 : frame.position, progress: reduceMotion ? 1 : frame.lineProgress)
    }

    private enum Emphasis { case normal, type, paper }

    private enum Face {
        case serif, sans, italic, mono

        func font(_ size: Double, _ weight: Font.Weight) -> Font {
            switch self {
            case .serif: .system(size: size, weight: weight, design: .serif)
            case .sans: .system(size: size, weight: weight)
            case .italic: .system(size: size, weight: weight, design: .serif).italic()
            case .mono: .system(size: size, weight: weight, design: .monospaced)
            }
        }
    }
}

extension LyricTypeface {
    func font(size: Double, weight: Font.Weight = .regular, theme: Font) -> Font {
        switch self {
        case .theme: theme
        case .serif: .system(size: size, weight: weight, design: .serif)
        case .sans: .system(size: size, weight: weight)
        case .rounded: .system(size: size, weight: weight, design: .rounded)
        case .monospaced: .system(size: size, weight: weight, design: .monospaced)
        }
    }
}
