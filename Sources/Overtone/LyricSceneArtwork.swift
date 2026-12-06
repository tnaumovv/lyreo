import SwiftUI

struct LyricOrnament: View {
    enum Motif { case wave, orbit, aperture, projector, stars, planes, prism, horizon }

    let motif: Motif
    let palette: GlowPalette
    let pulse: Double
    let time: Double
    let progress: Double

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            switch motif {
            case .wave: drawWave(context, size: size)
            case .orbit: drawOrbit(context, size: size)
            case .aperture: drawAperture(context, size: size)
            case .projector: drawProjector(context, size: size)
            case .stars: drawStars(context, size: size)
            case .planes: drawPlanes(context, size: size)
            case .prism: drawPrism(context, size: size)
            case .horizon: drawHorizon(context, size: size)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func drawWave(_ context: GraphicsContext, size: CGSize) {
        let accent = palette.accent
        for layer in 0..<3 {
            let y = size.height * (0.36 + Double(layer) * 0.15)
            var ribbon = Path()
            for step in 0...42 {
                let fraction = Double(step) / 42
                let point = CGPoint(x: size.width * fraction,
                    y: y + sin(fraction * 9 - time * 1.5 + Double(layer)) * (4 + pulse * 8))
                if step == 0 { ribbon.move(to: point) } else { ribbon.addLine(to: point) }
            }
            context.stroke(ribbon, with: .color(accent.opacity(0.12 + Double(layer) * 0.07)), lineWidth: 1)
        }
    }

    private func drawOrbit(_ context: GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let accent = palette.accent
        let secondary = palette.secondary
        for band in 0..<3 {
            let width = size.width * (0.66 + 0.11 * Double(band))
            let height = size.height * (0.38 + 0.16 * Double(band))
            let bounds = CGRect(x: center.x - width / 2, y: center.y - height / 2,
                                width: width, height: height)
            context.stroke(Path(ellipseIn: bounds), with: .color(secondary.opacity(0.27)), lineWidth: 1)
            let phase = 1.3 + time * 0.26 + Double(band) * 1.9
            dot(context, at: CGPoint(x: center.x + cos(phase) * width / 2,
                                     y: center.y + sin(phase) * height / 2),
                radius: 2.4, color: accent.opacity(0.78))
        }
    }

    private func drawAperture(_ context: GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let secondary = palette.secondary
        let radius = min(size.width, size.height) * (0.31 + pulse * 0.05)
        let glass = CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
        context.fill(Path(ellipseIn: glass), with: .radialGradient(
            Gradient(colors: [secondary.opacity(0.27), .clear]), center: center,
            startRadius: 8, endRadius: radius
        ))
        for blade in 0..<8 {
            let angle = Double(blade) * .pi / 4 + time * 0.04
            let start = CGPoint(x: center.x + cos(angle) * radius * 0.78,
                                y: center.y + sin(angle) * radius * 0.78)
            let end = CGPoint(x: center.x + cos(angle + 0.35) * radius * 1.37,
                              y: center.y + sin(angle + 0.35) * radius * 1.37)
            context.stroke(Path { $0.move(to: start); $0.addLine(to: end) },
                           with: .color(secondary.opacity(0.29)), lineWidth: 1)
        }
    }

    private func drawProjector(_ context: GraphicsContext, size: CGSize) {
        let accent = palette.accent
        let secondary = palette.secondary
        let side = size.width * (0.11 - 0.03 * progress)
        let top = size.height * (0.18 - 0.03 * progress)
        let bounds = CGRect(x: side, y: top, width: size.width - side * 2, height: size.height - top * 2)
        context.fill(Path(bounds), with: .linearGradient(
            Gradient(colors: [secondary.opacity(0.17), .clear]), startPoint: .zero,
            endPoint: CGPoint(x: size.width, y: size.height)
        ))
        let corners = [CGPoint(x: bounds.minX, y: bounds.minY), CGPoint(x: bounds.maxX, y: bounds.minY),
                       CGPoint(x: bounds.minX, y: bounds.maxY), CGPoint(x: bounds.maxX, y: bounds.maxY)]
        for (index, corner) in corners.enumerated() {
            let dx: Double = index.isMultiple(of: 2) ? 15 : -15
            let dy: Double = index < 2 ? 15 : -15
            let mark = Path {
                $0.move(to: corner.offset(x: dx))
                $0.addLine(to: corner)
                $0.addLine(to: corner.offset(y: dy))
            }
            context.stroke(mark, with: .color(accent.opacity(0.65)), lineWidth: 1)
        }
    }

    private func drawStars(_ context: GraphicsContext, size: CGSize) {
        let accent = palette.accent
        let secondary = palette.secondary
        let points = [CGPoint(x: 0.05, y: 0.72), CGPoint(x: 0.17, y: 0.23), CGPoint(x: 0.35, y: 0.16),
                      CGPoint(x: 0.61, y: 0.22), CGPoint(x: 0.82, y: 0.17), CGPoint(x: 0.94, y: 0.40),
                      CGPoint(x: 0.84, y: 0.78), CGPoint(x: 0.60, y: 0.85), CGPoint(x: 0.29, y: 0.80)]
        let count = max(1, Int((Double(points.count) * progress).rounded(.up)))
        var figure = Path()
        for (index, point) in points.enumerated() {
            let star = CGPoint(x: point.x * size.width, y: point.y * size.height)
            dot(context, at: star, radius: index < count ? 2 : 1.3,
                color: accent.opacity(index < count ? 0.87 : 0.26))
            if index == 0 { figure.move(to: star) }
            else if index < count { figure.addLine(to: star) }
        }
        context.stroke(figure, with: .color(secondary.opacity(0.36)), lineWidth: 1)
    }

    private func drawPlanes(_ context: GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let secondary = palette.secondary
        for index in 0..<3 {
            let depth = Double(index)
            let inset = 20 + depth * 15
            let angle = (depth - 1) * 0.065 + sin(time / 2) * 0.018
            var layer = context
            layer.translateBy(x: center.x + depth * 8, y: center.y)
            layer.rotate(by: .radians(angle))
            let pane = CGRect(x: inset - center.x, y: 36 + depth * 23 - center.y,
                              width: max(0, size.width - inset * 2 - depth * 8),
                              height: max(0, size.height - 85 - depth * 33))
            layer.stroke(Path(pane), with: .color(secondary.opacity(0.11 + depth * 0.08)), lineWidth: 1)
        }
    }

    private func drawPrism(_ context: GraphicsContext, size: CGSize) {
        let accent = palette.accent
        let secondary = palette.secondary
        let colors = [secondary, accent, .white]
        for (index, color) in colors.enumerated() {
            let edge = Double(index) * 16 + 25 * progress
            let ray = Path {
                $0.move(to: CGPoint(x: size.width * 0.25 + edge, y: size.height))
                $0.addLine(to: CGPoint(x: size.width * 0.69 + edge - pulse * 16, y: 0))
                $0.addLine(to: CGPoint(x: size.width * 0.83 + edge, y: 0))
                $0.addLine(to: CGPoint(x: size.width * 0.39 + edge, y: size.height))
                $0.closeSubpath()
            }
            context.fill(ray, with: .color(color.opacity(0.075)))
        }
    }

    private func drawHorizon(_ context: GraphicsContext, size: CGSize) {
        let accent = palette.accent
        let y = size.height * 0.40
        let horizon = Path {
            $0.move(to: CGPoint(x: 0, y: y))
            $0.addLine(to: CGPoint(x: size.width, y: y))
        }
        context.stroke(horizon, with: .linearGradient(
            Gradient(colors: [.clear, accent.opacity(0.68 + pulse * 0.25), .clear]),
            startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)
        ), lineWidth: 1)
        dot(context, at: CGPoint(x: size.width * progress, y: y), radius: 2.5, color: accent)
    }

    private func dot(_ context: GraphicsContext, at point: CGPoint, radius: Double, color: Color) {
        let rect = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: rect), with: .color(color))
    }
}

private extension CGPoint {
    func offset(x: Double = 0, y: Double = 0) -> Self { CGPoint(x: self.x + x, y: self.y + y) }
}
