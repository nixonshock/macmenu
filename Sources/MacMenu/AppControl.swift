import AppKit
import Foundation

enum AppControl {
    /// Relaunch in place: a TCC change is often only picked up by a fresh process, and
    /// this build is ad-hoc signed, so every update is a new signature anyway.
    static func relaunch() {
        let path = Bundle.main.bundleURL.path
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        task.arguments = ["-n", path]
        do {
            try task.run()
        } catch {
            NSLog("MacMenu: could not relaunch: \(error.localizedDescription)")
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            NSApp.terminate(nil)
        }
    }

    static var bundlePath: String { Bundle.main.bundleURL.path }
    static var inApplications: Bool { bundlePath.hasPrefix("/Applications") }
}
