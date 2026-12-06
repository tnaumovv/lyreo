import AppKit
import SwiftUI

@main
struct OvertoneApplication {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let session = OvertoneSession()
    private var window: NSWindow?
    private var statusItem: NSStatusItem?
    private var glowItem: NSMenuItem?
    private var pinItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        installStatusMenu()
        session.toggleFullScreen = { [weak self] in self?.window?.toggleFullScreen(nil) }
        session.pinWindow = { [weak self] pinned in self?.window?.level = pinned ? .floating : .normal }
        if CommandLine.arguments.contains("--demo-preview") {
            session.startDemo(silentPreview: true)
        } else {
            session.restoreSource()
        }
        openWindow()
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1100))
            self?.session.finishLaunch()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openWindow()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) { session.tearDown() }

    func windowDidEnterFullScreen(_ notification: Notification) { session.isFullScreen = true }
    func windowDidExitFullScreen(_ notification: Notification) { session.isFullScreen = false }

    func windowWillClose(_ notification: Notification) {
        if session.isDemo { session.stopDemo() }
    }

    @objc private func openWindow() {
        if window == nil {
            let initialSize = NSSize(width: 952, height: 612)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: initialSize),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered, defer: false)
            window.delegate = self
            window.title = "Lyreo"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.collectionBehavior.insert(.fullScreenPrimary)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = NSColor(srgbRed: 0.065, green: 0.059, blue: 0.071, alpha: 1)
            let hosting = NSHostingView(rootView: PlayerView(session: session))
            // Changing lyric lines must not change the containing window's size.
            hosting.sizingOptions = []
            window.contentView = hosting
            window.contentMinSize = NSSize(width: 750, height: 540)
            let frameName = "Overtone.Placement"
            let restored = window.setFrameUsingName(frameName)
            let display = window.screen ?? NSScreen.main
            let fitsScreen = display.map {
                window.frame.width <= $0.visibleFrame.width && window.frame.height <= $0.visibleFrame.height
            } ?? true
            if !restored || !fitsScreen {
                window.setContentSize(initialSize)
                window.center()
            }
            window.setFrameAutosaveName(frameName)
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    @objc private func toggleGlow() { session.toggleListening() }
    @objc private func togglePin() { session.isPinned.toggle() }

    func menuWillOpen(_ menu: NSMenu) {
        switch session.listeningState {
        case .on: glowItem?.title = "Выключить подсветку"
        case .connecting: glowItem?.title = "Отменить подключение"
        default: glowItem?.title = "Включить подсветку"
        }
        pinItem?.state = session.isPinned ? .on : .off
    }

    private func installStatusMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "waveform.path", accessibilityDescription: "Lyreo")
        item.button?.imagePosition = .imageOnly
        item.button?.toolTip = "Lyreo"

        let menu = NSMenu(title: "Lyreo")
        menu.delegate = self
        let open = NSMenuItem(title: "Открыть Lyreo", action: #selector(openWindow), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        let glow = NSMenuItem(title: "Включить подсветку", action: #selector(toggleGlow), keyEquivalent: "")
        glow.target = self
        menu.addItem(glow)
        glowItem = glow
        let pin = NSMenuItem(title: "Окно поверх других", action: #selector(togglePin), keyEquivalent: "")
        pin.target = self
        menu.addItem(pin)
        pinItem = pin
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Выйти", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
        item.menu = menu
        statusItem = item
    }
}
