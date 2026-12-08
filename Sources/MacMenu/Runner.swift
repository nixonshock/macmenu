import AppKit
import Foundation

enum Runner {
    static func run(_ item: VaultItem) {
        switch item.kind {
        case .app:
            let url = URL(fileURLWithPath: item.target)
            guard FileManager.default.fileExists(atPath: url.path) else {
                NSWorkspace.shared.open(url)
                return
            }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
                if let error = error {
                    NSLog("MacMenu: could not open \(item.target): \(error.localizedDescription)")
                }
            }

        case .folder:
            NSWorkspace.shared.open(URL(fileURLWithPath: item.target))

        case .url:
            if let url = URL(string: item.target) {
                NSWorkspace.shared.open(url)
            }

        case .command:
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/zsh")
            process.arguments = ["-lc", item.target]
            do {
                try process.run()
            } catch {
                NSLog("MacMenu: command failed to start: \(error.localizedDescription)")
            }
        }
    }
}
