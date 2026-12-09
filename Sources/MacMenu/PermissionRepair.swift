import AppKit
import Foundation

/// One-click repair for the permission mess: duplicate copies, mounted installer volumes
/// and stale Accessibility grants. Doing this by hand in System Settings is where users
/// give up, and the failure looks identical to a broken toggle.
enum PermissionRepair {
    static func mountedAppVolumes() -> [String] {
        guard let volumes = try? FileManager.default.contentsOfDirectory(atPath: "/Volumes") else { return [] }
        return volumes
            .filter { $0.hasPrefix("MacMenu") }
            .map { "/Volumes/" + $0 }
    }

    @discardableResult
    static func fix() -> [String] {
        var log: [String] = []

        for volume in mountedAppVolumes() {
            if run("/usr/bin/hdiutil", ["detach", volume, "-force"]) {
                log.append("Ejected \(volume)")
            } else {
                log.append("Could not eject \(volume) — close any window using it")
            }
        }

        for path in AppControl.copiesOfApp() where !path.hasPrefix("/Applications/") {
            do {
                try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
                log.append("Moved to Trash: \(path)")
            } catch {
                log.append("Could not move \(path) — delete it yourself")
            }
        }

        let bundleID = Bundle.main.bundleIdentifier ?? "com.nixonshock.MacMenu"
        if run("/usr/bin/tccutil", ["reset", "Accessibility", bundleID]) {
            log.append("Cleared every old Accessibility entry for \(bundleID)")
        } else {
            log.append("Could not clear the old Accessibility entries")
        }

        AXMirror.requestPermission()
        log.append("Asked macOS again — switch MacMenu on in the dialog, then press Relaunch MacMenu")
        return log
    }

    private static func run(_ tool: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            return false
        }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}
