import AppKit

/// Panel geometry. Height is computed, not measured, so the panel never opens at a
/// stale size: every section contributes its own height under the current layout and
/// density, and anything past `maxHeight` scrolls instead of clipping.
enum PanelMetrics {
    static let width: CGFloat = 340
    static let maxHeight: CGFloat = 620
    static let headerHeight: CGFloat = 42
    static let footerHeight: CGFloat = 28
    static let contentPadding: CGFloat = 24
    static let sectionGap: CGFloat = 14
    static let rowGap: CGFloat = 8
    static let notesHeight: CGFloat = 150
    static let commandRowHeight: CGFloat = 34
    static let mirrorRowHeight: CGFloat = 26

    static func tileHeight(density: Density, labels: Bool) -> CGFloat {
        let base: CGFloat = density == .compact ? 44 : 66
        return labels ? base : base - 16
    }

    static func tileIconSize(density: Density) -> CGFloat {
        density == .compact ? 20 : 28
    }

    static func columns(style: LayoutStyle, density: Density) -> Int {
        guard style == .tiles else { return 1 }
        return density == .compact ? 5 : 4
    }

    static func listRowHeight(density: Density) -> CGFloat {
        density == .compact ? 26 : 34
    }

    static func listIconSize(density: Density) -> CGFloat {
        density == .compact ? 16 : 22
    }

    static func height(apps: Int, commands: Int, showLabels: Bool, style: LayoutStyle,
                       density: Density, notesVisible: Bool, mirrorRows: Int = 0) -> CGFloat {
        var sections: [CGFloat] = []
        if notesVisible { sections.append(notesHeight) }
        if mirrorRows > 0 { sections.append(CGFloat(mirrorRows) * mirrorRowHeight) }

        if apps > 0 {
            if style == .tiles {
                let cols = columns(style: style, density: density)
                let rows = Int(ceil(Double(apps) / Double(cols)))
                let tiles = CGFloat(rows) * tileHeight(density: density, labels: showLabels)
                    + CGFloat(max(0, rows - 1)) * rowGap
                sections.append(tiles)
            } else {
                sections.append(CGFloat(apps) * listRowHeight(density: density))
            }
        }

        if commands > 0 {
            sections.append(CGFloat(commands) * commandRowHeight)
        }

        guard !sections.isEmpty else {
            return headerHeight + footerHeight + 108
        }
        let content = sections.reduce(0, +) + CGFloat(max(0, sections.count - 1)) * sectionGap
        return min(maxHeight, headerHeight + footerHeight + contentPadding + content)
    }
}
