import AppKit
import Combine
import SwiftUI

/// A borderless panel that is allowed to take clicks without activating the app.
final class VaultPanel: NSPanel {
    init(size: NSSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isMovableByWindowBackground = false
        appearance = NSAppearance(named: .darkAqua)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Owns the status item, the vault panel and every way in and out of it.
final class StatusBarController: NSObject {
    private let store: VaultStore
    private let onSettings: () -> Void
    private let statusItem: NSStatusItem
    private let spacerItem: NSStatusItem
    private let panel: VaultPanel
    private var host: NSHostingView<PanelView>?
    private var isShown = false

    private var localClick: Any?
    private var globalClick: Any?
    private var keyMonitor: Any?
    private var hoverTimer: Timer?
    private var prefObserver: NSObjectProtocol?
    private var cancellables = Set<AnyCancellable>()

    init(store: VaultStore, onSettings: @escaping () -> Void) {
        self.store = store
        self.onSettings = onSettings
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        // Created after the main item so it sits to its LEFT: inflating it pushes the
        // neighbouring icons off-screen, leaving MacMenu as the last icon.
        self.spacerItem = NSStatusBar.system.statusItem(withLength: 0)
        self.panel = VaultPanel(size: NSSize(width: PanelMetrics.width(columnCount: 2), height: 240))
        super.init()
        spacerItem.button?.isEnabled = false
        spacerItem.length = 0
        configureButton()
        // The item's window exists a moment after creation; read the position then so the
        // "icons to the right of the chevron" hint is accurate before the panel is opened.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.syncChevronPosition()
        }
        buildHost()
        observe()
    }

    deinit {
        hoverTimer?.invalidate()
        if let observer = prefObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        removeDismissMonitors()
    }

    // MARK: Setup

    private func configureButton() {
        guard let button = statusItem.button else { return }
        button.image = ChevronIcon.image()
        button.imagePosition = .imageOnly
        button.toolTip = "MacMenu — click to open the vault"
        button.target = self
        button.action = #selector(buttonClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func buildHost() {
        let view = PanelView(
            store: store,
            onLaunch: { [weak self] item in
                guard let self = self else { return }
                Runner.run(item)
                if self.store.closeAfterLaunch { self.hide() }
            },
            onSettings: { [weak self] in
                guard let self = self else { return }
                self.hide()
                self.onSettings()
            },
            onClose: { [weak self] in
                self?.hide()
            }
        )
        let hosting = NSHostingView(rootView: view)
        let size = currentSize()
        hosting.frame = NSRect(origin: .zero, size: size)
        host = hosting
        panel.contentView = hosting
        panel.setContentSize(size)
    }

    private func observe() {
        store.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.resizeIfShown()
                    self.applySpacer(revealed: self.isShown)
                }
            }
            .store(in: &cancellables)

        prefObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateHoverTimer()
        }

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(pauseHover), name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(pauseHover), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(resumeHover), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(resumeHover), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)

        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    // MARK: Actions

    @objc private func buttonClicked(_ sender: Any?) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu()
        } else if isShown {
            hide()
        } else {
            show()
        }
    }

    @objc private func openFromMenu() { show() }
    @objc private func settingsFromMenu() { onSettings() }
    @objc private func quitFromMenu() { NSApp.terminate(nil) }

    private func showContextMenu() {
        let menu = NSMenu()
        let open = NSMenuItem(title: "Open Vault", action: #selector(openFromMenu), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        let settings = NSMenuItem(title: "Settings…", action: #selector(settingsFromMenu), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit MacMenu", action: #selector(quitFromMenu), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        if let button = statusItem.button {
            _ = menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 6), in: button)
        }
    }

    // MARK: Spacer ("MacMenu is the last icon")

    private func spacerTargetLength() -> CGFloat {
        guard store.hideRest else { return 0 }
        let widest = NSScreen.screens.map { $0.frame.width }.max() ?? 1440
        // macOS 27 discards a status item once its length reaches half the display width,
        // so stay just under that cliff instead of asking for 10,000pt.
        let ceiling = widest * 0.5 - 140
        let wanted = ceiling * max(0.1, min(1, store.hideStrength))
        return max(80, min(9000, wanted))
    }

    /// While the vault is open the icons come back, so the panel does not hide what the
    /// user just revealed.
    private func applySpacer(revealed: Bool = false) {
        // Growing a *separate* item only moves what sits on its left — and an item created
        // at launch has almost nothing on its left, which is why nothing moved. Growing our
        // own item is the lever that really displaces neighbours; keeping the glyph on the
        // right edge keeps the chevron clickable at the end of the block it swallowed.
        let target: CGFloat = revealed ? NSStatusItem.variableLength : spacerTargetLength()
        if abs(statusItem.length - target) > 0.5 {
            statusItem.length = target
        }
        statusItem.button?.imagePosition = (store.hideRest && !revealed) ? .imageRight : .imageOnly
        spacerItem.length = 0
    }

    /// Where our chevron sits, so the panel can tell which icons are out of reach on its
    /// right — those can never be pushed, only the ones on its left.
    private func syncChevronPosition() {
        guard let button = statusItem.button, let window = button.window else { return }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        if abs(store.chevronX - rect.midX) > 1 {
            store.chevronX = rect.midX
        }
    }

    // MARK: Show / hide

    private func currentSize() -> NSSize {
        let groups = PanelMetrics.columns(panes: store.enabledPanes, requested: store.columns)
        let height = PanelMetrics.height(columns: groups,
                                         apps: store.appItems.count,
                                         commands: store.commandItems.count,
                                         showLabels: store.showLabels,
                                         style: store.layoutStyle,
                                         density: store.density,
                                         mirrorRows: store.pinnedMirror.count)
        return NSSize(width: PanelMetrics.width(columnCount: max(1, groups.count)), height: height)
    }

    func show() {
        guard let button = statusItem.button,
              let buttonWindow = button.window,
              let host = host else { return }

        let size = currentSize()
        host.frame = NSRect(origin: .zero, size: size)
        panel.setContentSize(size)

        let buttonRect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = NSScreen.screens.first { $0.frame.intersects(buttonRect) } ?? NSScreen.main
        var origin = NSPoint(x: buttonRect.midX - size.width / 2,
                             y: buttonRect.minY - size.height - 6)
        if let visible = screen?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX + 8), max(visible.minX + 8, visible.maxX - size.width - 8))
            origin.y = min(max(origin.y, visible.minY + 8), max(visible.minY + 8, visible.maxY - size.height - 8))
        }

        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.orderFrontRegardless()
        panel.makeKey()
        isShown = true
        installDismissMonitors()
        updateHoverTimer()
        applySpacer(revealed: true)
        syncChevronPosition()
        if store.mirrorEnabled { store.scanMenuBar() }
    }

    func hide() {
        guard isShown else { return }
        panel.orderOut(nil)
        isShown = false
        removeDismissMonitors()
        updateHoverTimer()
        applySpacer()
        syncChevronPosition()
    }

    private func resizeIfShown() {
        guard isShown else { return }
        guard let host = host else { return }
        let size = currentSize()
        // Typing in a note publishes on every keystroke; only touch the frame when the
        // computed size actually changed, or the panel flickers while you write.
        if abs(panel.frame.width - size.width) < 0.5, abs(panel.frame.height - size.height) < 0.5 {
            return
        }
        let top = panel.frame.maxY
        host.frame = NSRect(origin: .zero, size: size)
        var frame = panel.frame
        frame.size = size
        frame.origin.y = top - size.height
        if let visible = (panel.screen ?? NSScreen.main)?.visibleFrame {
            frame.origin.x = min(max(frame.origin.x, visible.minX + 8), max(visible.minX + 8, visible.maxX - size.width - 8))
            frame.origin.y = min(max(frame.origin.y, visible.minY + 8), max(visible.minY + 8, visible.maxY - size.height - 8))
        }
        panel.setFrame(frame, display: true)
    }

    // MARK: Dismissal

    private func installDismissMonitors() {
        removeDismissMonitors()

        localClick = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self = self else { return event }
            let mouse = NSEvent.mouseLocation
            if let button = self.statusItem.button, let window = button.window {
                let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
                if rect.contains(mouse) { return event }   // the button itself toggles
            }
            if self.panel.frame.contains(mouse) { return event }
            self.hide()
            return event
        }

        globalClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.hide()
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.hide()
                return nil
            }
            return event
        }
    }

    private func removeDismissMonitors() {
        if let monitor = localClick { NSEvent.removeMonitor(monitor) }
        if let monitor = globalClick { NSEvent.removeMonitor(monitor) }
        if let monitor = keyMonitor { NSEvent.removeMonitor(monitor) }
        localClick = nil
        globalClick = nil
        keyMonitor = nil
    }

    // MARK: Hover (opt-in)

    private func updateHoverTimer() {
        guard store.openOnHover else {
            hoverTimer?.invalidate()
            hoverTimer = nil
            return
        }
        guard hoverTimer == nil else { return }
        let timer = Timer(timeInterval: 0.22, repeats: true) { [weak self] _ in
            self?.hoverTick()
        }
        RunLoop.main.add(timer, forMode: .common)
        hoverTimer = timer
    }

    private func hoverTick() {
        guard let button = statusItem.button, let window = button.window else { return }
        let buttonRect = window.convertToScreen(button.convert(button.bounds, to: nil)).insetBy(dx: -4, dy: -8)
        let mouse = NSEvent.mouseLocation
        let overButton = buttonRect.contains(mouse)
        let overPanel = isShown && panel.frame.insetBy(dx: -6, dy: -6).contains(mouse)

        if !isShown, overButton {
            show()
        } else if isShown, !overPanel, !overButton {
            hide()
        }
    }

    @objc private func pauseHover() {
        hoverTimer?.invalidate()
        hoverTimer = nil
    }

    @objc private func resumeHover() {
        updateHoverTimer()
    }

    @objc private func screensChanged() {
        if isShown { hide() }
    }
}
