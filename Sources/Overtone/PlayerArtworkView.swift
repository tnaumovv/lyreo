import SwiftUI

struct LaunchCover: View {
    private static let image = Bundle.main.url(forResource: "LyreoCover", withExtension: "jpg")
        .flatMap { NSImage(contentsOf: $0) }

    var body: some View {
        ZStack {
            if let cover = Self.image {
                GeometryReader { proxy in
                    Image(nsImage: cover)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                }
            } else {
                Text("Lyreo").font(.system(size: 58, weight: .medium, design: .serif))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Запуск Lyreo")
    }
}

struct AlbumStage: View {
    let cover: TrackCover?
    let isDemo: Bool
    let trackTitle: String
    var fullBleed = false

    var body: some View {
        GeometryReader { proxy in
            let side = fullBleed ? min(proxy.size.width, proxy.size.height) : max(0, min(420, proxy.size.width - 84, proxy.size.height - 37))
            ZStack {
                Color(red: 0.085, green: 0.093, blue: 0.104)
                if let cover {
                    Image(decorative: cover.image, scale: 1)
                        .resizable()
                        .scaledToFit()
                } else if isDemo {
                    DemoArtwork()
                } else {
                    ArtworkPlaceholder()
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: fullBleed ? 3 : 13))
            .shadow(color: .black.opacity(0.42), radius: 28, x: 0, y: 15)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(cover != nil || isDemo ? "Обложка трека «\(trackTitle)»" : "Обложка трека недоступна")
    }
}

struct AlbumThumbnail: View {
    let cover: TrackCover?
    let isDemo: Bool

    var body: some View {
        GeometryReader { proxy in
            if let cover {
                Image(decorative: cover.image, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
            } else if isDemo {
                DemoArtwork()
            } else {
                ArtworkPlaceholder()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

private struct ArtworkPlaceholder: View {
    var body: some View {
        ViewThatFits {
            Image(systemName: "music.note")
                .font(.system(size: 48, weight: .light))
                .padding(12)
            Image(systemName: "music.note")
                .font(.system(size: 15, weight: .medium))
        }
        .foregroundStyle(.white.opacity(0.39))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.opacity(0.04))
    }
}

// The instrumental demo has its own sleeve, independent of the launch image.
private struct DemoArtwork: View {
    var body: some View {
        Canvas { context, size in
            let teal = Color(red: 0.10, green: 0.24, blue: 0.26)
            let sky = Color(red: 0.30, green: 0.58, blue: 0.56)
            let sun = Color(red: 0.98, green: 0.70, blue: 0.40)
            let contrast = Color(red: 0.065, green: 0.087, blue: 0.10)
            let light = CGPoint(x: size.width * 0.77, y: size.height * 0.28)
            context.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .radialGradient(Gradient(colors: [sky, teal, contrast]),
                                               center: light, startRadius: 0,
                                               endRadius: size.width * 0.95))
            let sunSize = size.width * 0.31
            let circle = Path(ellipseIn: CGRect(x: light.x - sunSize / 2, y: light.y - sunSize / 2,
                                                width: sunSize, height: sunSize))
            context.fill(circle, with: .linearGradient(Gradient(colors: [sun, sun.opacity(0.32)]),
                         startPoint: CGPoint(x: light.x, y: light.y - sunSize / 2),
                         endPoint: CGPoint(x: light.x, y: light.y + sunSize / 2)))

            for line in 0..<31 {
                var ridge = Path()
                for point in 0...96 {
                    let x = Double(point) / 96
                    let wave = sin(x * 7.5 + Double(line) * 0.072) * 0.105
                    let drift = sin(x * 15.5 - Double(line) * 0.046) * 0.026
                    let y = 0.52 + Double(line) * 0.015 + wave + drift
                    let position = CGPoint(x: x * size.width, y: y * size.height)
                    if point == 0 { ridge.move(to: position) } else { ridge.addLine(to: position) }
                }
                context.stroke(ridge, with: .linearGradient(
                    Gradient(colors: [sky.opacity(0.28), sun.opacity(0.69), sky.opacity(0.27)]),
                    startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height * 0.48)),
                    lineWidth: line.isMultiple(of: 6) ? 2 : 0.65)
            }
        }
    }
}

struct PlayerAtmosphere: View {
    let color: Color
    let hasTrack: Bool

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color(red: 0.055, green: 0.060, blue: 0.069)
                if hasTrack {
                    RadialGradient(colors: [color.opacity(0.23), color.opacity(0.10), .clear],
                                   center: UnitPoint(x: 0.48, y: 0.37),
                                   startRadius: 15, endRadius: proxy.size.width * 0.53)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct WindowRim: View {
    let colors: GlowColors
    let strength: Double

    var body: some View {
        ZStack {
            LinearGradient(colors: [colors.secondary.opacity(strength * 0.51), .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: 34)
                .frame(maxWidth: .infinity, alignment: .leading)
            LinearGradient(colors: [colors.accent.opacity(strength * 0.40), .clear],
                           startPoint: .trailing, endPoint: .leading)
                .frame(width: 34)
                .frame(maxWidth: .infinity, alignment: .trailing)
            LinearGradient(colors: [colors.accent.opacity(strength * 0.25), .clear],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 27)
                .frame(maxHeight: .infinity, alignment: .top)
            LinearGradient(colors: [colors.secondary.opacity(strength * 0.23), .clear],
                           startPoint: .bottom, endPoint: .top)
                .frame(height: 27)
                .frame(maxHeight: .infinity, alignment: .bottom)
            RoundedRectangle(cornerRadius: 11)
                .strokeBorder(
                    AngularGradient(colors: [colors.accent, colors.accent, colors.secondary, colors.accent],
                                    center: .center, startAngle: .degrees(-110), endAngle: .degrees(250)),
                    lineWidth: 1.5
                )
                .opacity(strength)
        }
    }
}

struct CinemaRim: View {
    let colors: GlowColors
    let intensity: Double

    var body: some View {
        GeometryReader { geometry in
            let depth = max(20, min(geometry.size.width, geometry.size.height) * 0.055)
            let rim = AngularGradient(
                colors: [colors.accent, colors.secondary.opacity(0.3), colors.secondary,
                         colors.accent.opacity(0.23), colors.accent],
                center: .center, startAngle: .degrees(-90), endAngle: .degrees(270))
            ZStack {
                Rectangle().strokeBorder(rim, lineWidth: depth * 0.68)
                    .blur(radius: depth * 0.7)
                Rectangle().strokeBorder(rim, lineWidth: depth * 0.19)
                    .blur(radius: depth * 0.2)
                Rectangle().strokeBorder(rim, lineWidth: 2)
            }
            .opacity(min(1, intensity * 1.35))
            .clipped()
        }
    }
}
