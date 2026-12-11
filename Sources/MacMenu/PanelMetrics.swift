import AppKit

/// Panel geometry. Height is computed, not measured, so the panel never opens at a
/// stale size: every column reports its own height under the current layout and density,
/// and anything past `maxHeight` scrolls instead of clipping.
enum PanelMetrics {
    static let columnWidth: CGFloat = 280
    static let columnPadding: CGFloat = 12
    static let maxHeight: CGFloat = 620
    static let headerHeight: CGFloat = 42
    static let footerHeight: CGFloat = 28
    static let contentPadding: CGFloat = 24
    static let sectionGap: CGFloat = 14
    static let rowGap: CGFloat = 8
    static let paneGap: CGFloat = 12
    static let notesHeight: CGFloat = 150
    static let commandRowHeight: CGFloat = 34
    static let mirrorRowHeight: CGFloat = 26

    /// Splits the enabled panes over the requested number of columns. Extra panes stack in
    /// the last columns rather than starting a fourth one.
    static func columns(panes: [VaultStore.Pane], requested: Int) -> [[VaultStore.Pane]] {
        guard !panes.isEmpty else { return [] }
        let count = max(1, min(requested, panes.count))
        var groups = Array(repeating: [VaultStore.Pane](), count: count)
        for (index, pane) in panes.enumerated() {
            groups[index % count].append(pane)
        }
        return groups
    }

    /// Total panel width for a column count: the columns, one hairline between them, and
    /// each column's own horizontal padding.
    static func width(columnCount: Int) -> CGFloat {
        let count = CGFloat(max(1, columnCount))
        let columns = count * (columnWidth + columnPadding * 2)
        let rules = max(0, count - 1)
        return 4 + columns + rules
    }

    static func tileHeight(density: Density, labels: Bool) -> CGFloat {
        let base: CGFloat = density == .compact ? 44 : 66
        return labels ? base : base - 16
    }

    static func tileIconSize(density: Density) -> CGFloat {
        density == .compact ? 20 : 28
    }

    static func tileColumns(density: Density) -> Int {
        density == .compact ? 4 : 3
    }

    static func listRowHeight(density: Density) -> CGFloat {
        density == .compact ? 26 : 34
    }

    static func listIconSize(density: Density) -> CGFloat {
        density == .compact ? 16 : 22
    }

    /// How tall one pane wants to be.
    static func paneHeight(_ pane: VaultStore.Pane, apps: Int, commands: Int, showLabels: Bool,
                           style: LayoutStyle, density: Density, mirrorRows: Int) -> CGFloat {
        switch pane {
        case .notes:
            return notesHeight

        case .mirror:
            return CGFloat(max(1, mirrorRows)) * mirrorRowHeight

        case .shortcuts:
            var pieces: [CGFloat] = []
            if apps > 0 {
                if style == .tiles {
                    let columns = tileColumns(density: density)
                    let rows = Int(ceil(Double(apps) / Double(columns)))
                    pieces.append(CGFloat(rows) * tileHeight(density: density, labels: showLabels)
                                  + CGFloat(max(0, rows - 1)) * rowGap)
                } else {
                    pieces.append(CGFloat(apps) * listRowHeight(density: density))
                }
            }
            if commands > 0 {
                pieces.append(CGFloat(commands) * commandRowHeight)
            }
            guard !pieces.isEmpty else { return 48 }
            return pieces.reduce(0, +) + CGFloat(max(0, pieces.count - 1)) * sectionGap
        }
    }

    /// The panel is as tall as the tallest column, not the sum of everything.
    static func height(columns: [[VaultStore.Pane]], apps: Int, commands: Int, showLabels: Bool,
                       style: LayoutStyle, density: Density, mirrorRows: Int) -> CGFloat {
        guard !columns.isEmpty else {
            return headerHeight + footerHeight + 108
        }
        var tallest: CGFloat = 0
        for group in columns {
            let heights = group.map {
                paneHeight($0, apps: apps, commands: commands, showLabels: showLabels,
                           style: style, density: density, mirrorRows: mirrorRows)
            }
            let total = heights.reduce(0, +) + CGFloat(max(0, heights.count - 1)) * sectionGap
            tallest = max(tallest, total)
        }
        return min(maxHeight, headerHeight + footerHeight + contentPadding + tallest)
    }
}
