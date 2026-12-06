import AppKit
import QuartzCore
import SwiftUI

struct GlowColors {
    let base: NSColor
    let highlight: NSColor

    var accent: Color { Color(nsColor: highlight) }
    var secondary: Color { Color(nsColor: base) }
}

enum GlowPalette: String, CaseIterable, Identifiable {
    case artwork, ember, orchid, lagoon

    var id: String { rawValue }

    var title: String {
        switch self {
        case .artwork: "Из обложки"
        case .ember: "Закат"
        case .orchid: "Орхидея"
        case .lagoon: "Лагуна"
        }
    }

    var colors: GlowColors {
        switch self {
        case .artwork, .ember:
            GlowColors(base: NSColor(srgbRed: 0.99, green: 0.40, blue: 0.57, alpha: 1),
                       highlight: NSColor(srgbRed: 0.99, green: 0.70, blue: 0.40, alpha: 1))
        case .orchid:
            GlowColors(base: NSColor(srgbRed: 0.63, green: 0.47, blue: 0.99, alpha: 1),
                       highlight: NSColor(srgbRed: 0.92, green: 0.57, blue: 1, alpha: 1))
        case .lagoon:
            GlowColors(base: NSColor(srgbRed: 0.21, green: 0.61, blue: 0.97, alpha: 1),
                       highlight: NSColor(srgbRed: 0.47, green: 0.97, blue: 0.80, alpha: 1))
        }
    }
}

@MainActor
final class EdgeGlow {
    private var panel: NSPanel?
    private var edges: [CAGradientLayer] = []
    private var previousFrame: CGRect = .zero

    func render(frame: AudioFrame, uptime: TimeInterval, intensity: Double, colors: GlowColors, reduceMotion: Bool) {
        let power = min(1, frame.level * 0.93 + frame.bass * 0.22 + frame.pulse * 0.78) * intensity
        guard let display = NSScreen.screens.first, power > 0.013 else {
            panel?.orderOut(nil)
            return
        }

        if panel == nil { makePanel() }
        guard let panel else { return }
        if previousFrame != display.frame {
            panel.setFrame(display.frame, display: true)
            previousFrame = display.frame
        }
        if !panel.isVisible { panel.orderFrontRegardless() }

        let width = display.frame.width
        let height = display.frame.height
        let depth = min(96, max(38, min(width, height) * 0.075)) * (0.70 + power * 0.30)
        let phase = reduceMotion ? 0.35 : 0.5 + sin(uptime * 0.85) * 0.25
        let first = colors.base
        let second = colors.highlight

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, edge) in edges.enumerated() {
            let ratio = index.isMultiple(of: 2) ? phase * 0.8 : 1 - phase * 0.8
            let tint = first.blended(withFraction: ratio, of: second) ?? first
            let alpha = min(0.92, power * (index < 2 ? 0.88 : 0.69))
            edge.colors = [
                tint.withAlphaComponent(alpha).cgColor,
                tint.withAlphaComponent(alpha * 0.54).cgColor,
                tint.withAlphaComponent(alpha * 0.11).cgColor,
                tint.withAlphaComponent(0).cgColor
            ]
            switch index {
            case 0: edge.frame = CGRect(x: 0, y: 0, width: depth, height: height)
            case 1: edge.frame = CGRect(x: width - depth, y: 0, width: depth, height: height)
            case 2: edge.frame = CGRect(x: 0, y: 0, width: width, height: depth)
            default: edge.frame = CGRect(x: 0, y: height - depth, width: width, height: depth)
            }
        }
        CATransaction.commit()
    }

    func hide() { panel?.orderOut(nil) }

    private func makePanel() {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.sharingType = .none
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = NSView()
        view.wantsLayer = true
        panel.contentView = view
        let directions: [(CGPoint, CGPoint)] = [
            (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5)),
            (CGPoint(x: 1, y: 0.5), CGPoint(x: 0, y: 0.5)),
            (CGPoint(x: 0.5, y: 0), CGPoint(x: 0.5, y: 1)),
            (CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0))
        ]
        edges = directions.map { start, end in
            let edge = CAGradientLayer()
            edge.startPoint = start
            edge.endPoint = end
            edge.locations = [0, 0.10, 0.46, 1]
            view.layer?.addSublayer(edge)
            return edge
        }
        self.panel = panel
    }
}
