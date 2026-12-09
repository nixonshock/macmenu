import AppKit
import Foundation

/// Stops the root cause of every permission problem: running from the disk image.
/// macOS ties an Accessibility grant to the copy that is running (and a DMG run is
/// translocated to a random path), so the app must live in /Applications.
enum AppInstaller {
    static var needsInstall: Bool { !AppControl.inApplications }

    static func promptIfNeeded() {
        guard needsInstall else { return }

        let alert = NSAlert()
        alert.messageText = "Move MacMenu to Applications?"
        alert.informativeText = """
        It is running from:
        \(Bundle.main.bundleURL.path)

        macOS grants Accessibility permission per copy, and a copy inside the disk image is \
        moved to a throwaway location every launch — so the permission never sticks. \
        MacMenu will copy itself to /Applications and restart from there.
        """
        alert.addButton(withTitle: "Move to Applications")
        alert.addButton(withTitle: "Not Now")

        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        NSApp.setActivationPolicy(.accessory)

        guard response == .alertFirstButtonReturn else { return }
        if let error = installToApplications() {
            let failure = NSAlert()
            failure.messageText = "Could not move MacMenu"
            failure.informativeText = error
            NSApp.setActivationPolicy(.regular)
            failure.runModal()
            NSApp.setActivationPolicy(.accessory)
        }
    }

    private static func installToApplications() -> String? {
        let target = "/Applications/MacMenu.app"
        let manager = FileManager.default
        do {
            if manager.fileExists(atPath: target) {
                try manager.removeItem(atPath: target)
            }
            try manager.copyItem(at: Bundle.main.bundleURL, to: URL(fileURLWithPath: target))
        } catch {
            return "\(error.localizedDescription)\n\nCopy it manually: drag MacMenu.app into Applications."
        }

        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        task.arguments = ["-n", target]
        do {
            try task.run()
        } catch {
            return error.localizedDescription
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            NSApp.terminate(nil)
        }
        return nil
    }
}
