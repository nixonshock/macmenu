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

    /// Every copy of MacMenu.app on disk. A second copy is a second TCC entry, and
    /// granting the wrong one is the usual reason "it is enabled" but still not trusted.
    static func copiesOfApp() -> [String] {
        var roots = ["/Applications", NSHomeDirectory() + "/Applications",
                     NSHomeDirectory() + "/Downloads", NSHomeDirectory() + "/Desktop", "/Volumes"]
        if let volumes = try? FileManager.default.contentsOfDirectory(atPath: "/Volumes") {
            for volume in volumes { roots.append("/Volumes/" + volume) }
        }
        var found: [String] = []
        for root in roots {
            let candidate = root + "/MacMenu.app"
            if FileManager.default.fileExists(atPath: candidate), !found.contains(candidate) {
                found.append(candidate)
            }
        }
        return found
    }
}
