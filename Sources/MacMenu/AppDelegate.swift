import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store = VaultStore()
    private var statusBar: StatusBarController?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainMenu.install(appDelegate: self)
        statusBar = StatusBarController(store: store) { [weak self] in
            self?.showSettings(nil)
        }
        // Running from a disk image is what breaks the Accessibility grant — offer to
        // install into /Applications before anything else.
        AppInstaller.promptIfNeeded()
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.save()
    }

    @objc func showSettings(_ sender: Any?) {
        if let window = settingsWindow {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let hosting = NSHostingController(rootView: SettingsView(store: store))
        let window = NSWindow(contentViewController: hosting)
        window.title = "MacMenu Settings"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.titlebarAppearsTransparent = false
        window.delegate = self
        window.setContentSize(NSSize(width: 620, height: 560))
        window.center()

        settingsWindow = window
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    @objc func quitNow(_ sender: Any?) {
        NSApp.terminate(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if window === settingsWindow { settingsWindow = nil }
        DispatchQueue.main.async { [weak self] in
            let visible = NSApp.windows.contains { $0.isVisible && $0 !== self?.settingsWindow }
            if !visible { NSApp.setActivationPolicy(.accessory) }
        }
    }
}
