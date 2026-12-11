import AppKit
import ApplicationServices

/// One mirrored menu-bar entry belonging to another app.
struct MirrorItem: Identifiable {
    let id: String
    let key: String
    let appName: String
    let bundleID: String
    let label: String
    let value: String
    let icon: NSImage?
    let element: AXUIElement
    /// Where the item sits on screen, and whether the bar is currently clipping it away.
    let screenX: CGFloat
    let offscreen: Bool
}

/// Reads the menu-bar extras of running apps through the Accessibility API.
///
/// Every status item an app owns lives under its `AXExtrasMenuBar`, separate from the
/// app's own File/Edit menus — so the titles ("Dinner in 8h 10m", "KUL 10:49") can be
/// listed without guessing which menu-bar item belongs to the status area.
enum AXMirror {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Asks macOS to register *this* binary for Accessibility. Using the system prompt
    /// matters: a grant added by hand can bind to a different copy or to a previous
    /// build's signature, which reads as "granted but not trusted".
    static func requestPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &result)
        return error == .success ? result : nil
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        value(element, attribute) as? String
    }

    static func scan() -> [MirrorItem] {
        var items: [MirrorItem] = []
        var seen = Set<String>()

        for app in NSWorkspace.shared.runningApplications {
            guard !app.isTerminated, app.processIdentifier > 0 else { continue }
            let pid = app.processIdentifier
            let application = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(application, 0.4)

            guard let raw = value(application, kAXExtrasMenuBarAttribute),
                  CFGetTypeID(raw) == AXUIElementGetTypeID() else { continue }
            let extras = raw as! AXUIElement
            guard let children = value(extras, kAXChildrenAttribute) as? [AXUIElement] else { continue }

            for (position, child) in children.enumerated() {
                AXUIElementSetMessagingTimeout(child, 0.4)
                let title = string(child, kAXTitleAttribute) ?? ""
                let description = string(child, kAXDescriptionAttribute) ?? ""
                let text = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? description : title
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }

                let appName = app.localizedName ?? "App"
                let bundle = app.bundleIdentifier ?? "pid\(pid)"
                // Key by position, never by the title: titles tick ("Dinner in 1h 56m" ->
                // "1h 52m"), so a pin keyed on the title stops matching a minute later.
                let key = "\(bundle)|#\(position)"
                guard !seen.contains(key) else { continue }
                seen.insert(key)

                let parts = split(trimmed)
                let rect = frame(of: child)
                let offscreen = rect.map { !isOnAnyScreen($0) } ?? false
                items.append(MirrorItem(
                    id: key,
                    key: key,
                    appName: appName,
                    bundleID: app.bundleIdentifier ?? "",
                    label: parts.label,
                    value: parts.value,
                    icon: app.icon,
                    element: child,
                    screenX: rect?.origin.x ?? 0,
                    offscreen: offscreen
                ))
            }
        }
        return items
    }

    /// Screen frame of a status item, so the panel can tell whether the bar is still able
    /// to show it or has pushed it off the edge.
    private static func frame(of element: AXUIElement) -> CGRect? {
        guard let originRaw = value(element, kAXPositionAttribute),
              CFGetTypeID(originRaw) == AXValueGetTypeID(),
              let sizeRaw = value(element, kAXSizeAttribute),
              CFGetTypeID(sizeRaw) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(originRaw as! AXValue, .cgPoint, &origin),
              AXValueGetValue(sizeRaw as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private static func isOnAnyScreen(_ rect: CGRect) -> Bool {
        NSScreen.screens.contains { $0.frame.intersects(rect) }
    }

    /// Splits a status title into the name and the reading, so a list row can put the
    /// value in a right-aligned column: "Dinner in 8h 10m" -> ("Dinner", "8h 10m"),
    /// "KUL 10:49" -> ("KUL", "10:49").
    static func split(_ raw: String) -> (label: String, value: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        if let range = text.range(of: " in ", options: .backwards) {
            let label = String(text[text.startIndex..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let value = String(text[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if !label.isEmpty, value.first?.isNumber == true { return (label, value) }
        }

        let tokens = text.split(separator: " ")
        if tokens.count >= 2, let last = tokens.last {
            let value = String(last)
            let isClock = value.contains(":") && value.first?.isNumber == true
            let isDuration = value.first?.isNumber == true && value.contains(where: { "hms".contains($0) })
            if isClock || isDuration {
                return (tokens.dropLast().joined(separator: " "), value)
            }
        }
        return (text, "")
    }

    static func press(_ element: AXUIElement) -> Bool {
        AXUIElementPerformAction(element, kAXPressAction as CFString) == .success
    }

    /// Writes everything readable to a JSON file the user can hand back, so a mirror
    /// that shows nothing can be diagnosed from facts instead of guesses.
    @discardableResult
    static func exportDump(to folder: URL) -> URL? {
        var rows: [[String: Any]] = []
        for app in NSWorkspace.shared.runningApplications where !app.isTerminated && app.processIdentifier > 0 {
            let application = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(application, 0.4)
            let mainBar = (value(application, kAXMenuBarAttribute).map { $0 as! AXUIElement })
            let extras = (value(application, kAXExtrasMenuBarAttribute).map { $0 as! AXUIElement })
            for (section, bar) in [("menuBar", mainBar), ("extrasMenuBar", extras)] {
                guard let bar = bar,
                      let children = value(bar, kAXChildrenAttribute) as? [AXUIElement] else { continue }
                for child in children {
                    let title = string(child, kAXTitleAttribute) ?? ""
                    let description = string(child, kAXDescriptionAttribute) ?? ""
                    let role = string(child, kAXRoleAttribute) ?? ""
                    rows.append([
                        "app": app.localizedName ?? "?",
                        "bundleID": app.bundleIdentifier ?? "",
                        "section": section,
                        "title": title,
                        "description": description,
                        "role": role
                    ])
                }
            }
        }
        let payload: [String: Any] = [
            "trusted": isTrusted,
            "generated": ISO8601DateFormatter().string(from: Date()),
            "items": rows
        ]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("ax-dump.json")
        guard let data = try? JSONSerialization.data(withJSONObject: payload,
                                                     options: [.prettyPrinted, .sortedKeys]) else { return nil }
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            NSLog("MacMenu: could not write ax-dump.json: \(error.localizedDescription)")
            return nil
        }
    }
}
