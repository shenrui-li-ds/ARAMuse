import AppKit
import SwiftUI
import Carbon.HIToolbox
import MayhemCore

private final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@main @MainActor final class Application: NSObject, NSApplicationDelegate {
    private var panel: NSPanel!
    private var item: NSStatusItem!
    private var keys: [EventHotKeyRef] = []
    private let desk = Desk()

    static func main() {
        let app = NSApplication.shared
        if !CommandLine.arguments.contains("--preview") {
            let defaults = UserDefaults.standard
            do {
                try Migration.run(root: .applicationSupportDirectory,
                    legacy: defaults.persistentDomain(forName:"local.aramhelper.Frostline") ?? [:],
                    defaults: defaults)
            } catch {
                NSAlert(error:error).runModal()
                return
            }
        }
        let delegate = Application()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = FloatingPanel(contentRect: NSRect(x: 0,y: 0,width: Panel.windowWidth,height: 944),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "ARAMuse"
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .ignoresCycle]
        panel.isFloatingPanel = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        let host = NSHostingView(rootView: Panel(desk: desk))
        host.sizingOptions = []
        panel.contentView = host
        panel.setContentSize(NSSize(width: Panel.windowWidth, height: 944))
        panel.center()
        if !CommandLine.arguments.contains("--preview") {
            panel.setFrameAutosaveName("ARAMusePanel")
        }
        desk.resize = { [weak self] in self?.resize() }
        desk.hide = { [weak self] in self?.panel.orderOut(nil) }
        desk.restart = { [weak self] in self?.restart() }
        if let index = CommandLine.arguments.firstIndex(of: "--preview"), CommandLine.arguments.count > index+1 {
            let path = CommandLine.arguments[index+1]
            if !CommandLine.arguments.contains("--empty") { desk.changeMode(.demo) }
            if CommandLine.arguments.contains("--compact") { desk.layout.toggleCompact() }
            if CommandLine.arguments.contains("--picked") { desk.state.hand.choose(0) }
            resize()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                host.layoutSubtreeIfNeeded()
                guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { exit(1) }
                host.cacheDisplay(in: host.bounds, to: bitmap)
                guard let png = bitmap.representation(using: .png, properties: [:]) else { exit(1) }
                do { try png.write(to: URL(fileURLWithPath: path)) } catch { exit(1) }
                exit(0)
            }
            return
        }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let mark = Branding.load("ARAMuseMenu")
        mark?.size = NSSize(width:20,height:20)
        mark?.isTemplate = true
        mark?.accessibilityDescription = "ARAMuse"
        item.button?.image = mark
        let menu = NSMenu()
        for (title, action) in [("Show / hide ARAMuse", #selector(togglePanel)), ("Scan cards", #selector(scan)),
                                ("Restart ARAMuse", #selector(restart)), ("Quit ARAMuse", #selector(quit))] {
            let menuItem = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            menuItem.target = self
        }
        item.menu = menu
        registerKeys()
        resize()
        updatePanelLevel()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(updatePanelLevel),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        panel.orderFrontRegardless()
        // League may rebuild its surface well after didActivateApplication.
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(updatePanelLevel),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                self?.updatePanelLevel()
            }
        }
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey:"screenRecordingSetupV1"),
           NSRunningApplication.runningApplications(withBundleIdentifier: Capture.gameID).isEmpty {
            defaults.set(true,forKey:"screenRecordingSetupV1")
            if !CGPreflightScreenCaptureAccess() {
                _ = CGRequestScreenCaptureAccess()
            }
        }
        desk.start()
    }

    @objc private func updatePanelLevel() {
        guard let surface = LeagueSurface.current, surface.level > NSWindow.Level.floating.rawValue else {
            if panel.level != .floating { panel.level = .floating }
            return
        }
        let ceiling = Int(CGWindowLevelForKey(.maximumWindow))
        let needed = NSWindow.Level(rawValue: min(ceiling, surface.level + 1))
        if panel.level != needed || !panel.isOnActiveSpace || !panel.occlusionState.contains(.visible) {
            panel.level = needed
            if panel.isVisible { panel.orderFrontRegardless() }
        }
    }

    func resize() {
        let frame = panel.frame
        let limit = (panel.screen ?? NSScreen.main)?.visibleFrame.height ?? 944
        let height: CGFloat = min(desk.layout.height + 2 * Panel.shadowInset, limit)
        desk.panelHeight = height - 2 * Panel.shadowInset
        var rect = NSRect(x: frame.minX, y: frame.maxY-height, width: Panel.windowWidth, height: height)
        if let screen = (panel.screen ?? NSScreen.main)?.visibleFrame {
            rect.origin.x = min(max(rect.minX, screen.minX), screen.maxX-rect.width)
            rect.origin.y = min(max(rect.minY, screen.minY), screen.maxY-height)
        }
        panel.setFrame(rect, display: true)
    }

    @objc func togglePanel() {
        if panel.isVisible { panel.orderOut(nil) } else { updatePanelLevel(); panel.orderFrontRegardless() }
    }
    @objc func scan() {
        panel.orderFrontRegardless()
        desk.scan()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        resize()
        panel.orderFrontRegardless()
        return true
    }
    @objc func restart() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 1 && /usr/bin/open -g \"$1\"", "restart", Bundle.main.bundlePath]
        do { try task.run(); quit() } catch { desk.issue = "Restart failed. Quit and reopen ARAMuse." }
    }
    @objc func quit() { NSApp.terminate(nil) }

    private func registerKeys() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var key = EventHotKeyID()
            guard let event, GetEventParameter(event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr
                else { return OSStatus(eventNotHandledErr) }
            let id = key.id
            DispatchQueue.main.async {
                guard let delegate = NSApp.delegate as? Application else { return }
                if id == 1 { delegate.scan() } else { delegate.togglePanel() }
            }
            return noErr
        }, 1, &spec, nil, nil)
        if installed != noErr { desk.shortcutWarning = true; return }
        for (i, code) in [kVK_ANSI_S, kVK_ANSI_F].enumerated() {
            var key: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x46524F53, id: UInt32(i+1))
            if RegisterEventHotKey(UInt32(code), UInt32(controlKey | optionKey), id,
                                   GetApplicationEventTarget(), 0, &key) == noErr, let key {
                keys.append(key)
            } else { desk.shortcutWarning = true }
        }
    }
}

@MainActor enum Branding {
    static func load(_ name: String) -> NSImage? {
        Catalog.resources.url(forResource: name, withExtension: "png").flatMap { NSImage(contentsOf: $0) }
    }
    static let logo = load("ARAMuseMark") ?? NSImage()
}
