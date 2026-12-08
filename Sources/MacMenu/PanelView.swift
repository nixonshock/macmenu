import AppKit
import SwiftUI

/// What drops out of the double chevron.
struct PanelView: View {
    @ObservedObject var store: VaultStore
    var onLaunch: (VaultItem) -> Void
    var onSettings: () -> Void

    private var emptyState: Bool { store.items.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            header
            separator
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: PanelMetrics.sectionGap) {
                    if emptyState {
                        emptyStateView
                    } else {
                        if !store.appItems.isEmpty { appGrid }
                        if !store.commandItems.isEmpty { commandList }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            separator
            footer
        }
        .frame(width: PanelMetrics.width)
        .background(panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .preferredColorScheme(.dark)
    }

    private var separator: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 1)
    }

    private var panelBackground: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color(nsColor: NSColor(calibratedWhite: 0.10, alpha: 0.98)))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
            )
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text("Vault")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
            Text("\(store.items.count)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
            Spacer()
            iconButton("plus", help: "Add items") { onSettings() }
            iconButton("gearshape", help: "Settings") { onSettings() }
        }
        .padding(.horizontal, 14)
        .frame(height: PanelMetrics.headerHeight)
    }

    private func iconButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private var appGrid: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: PanelMetrics.rowGap), count: PanelMetrics.columns),
            spacing: PanelMetrics.rowGap
        ) {
            ForEach(store.appItems) { item in
                VaultTile(item: item, showLabel: store.showLabels) {
                    onLaunch(item)
                }
            }
        }
    }

    private var commandList: some View {
        VStack(spacing: 0) {
            ForEach(store.commandItems) { item in
                CommandRow(item: item) {
                    onLaunch(item)
                }
                if item.id != store.commandItems.last?.id {
                    Rectangle()
                        .fill(Color.white.opacity(0.05))
                        .frame(height: 1)
                        .padding(.leading, 26)
                }
            }
        }
    }

    private var emptyStateView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("The vault is empty")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
            Text("Add apps, links and shell commands — they live here, under the double chevron.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Settings") { onSettings() }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        HStack {
            Text(store.openOnHover ? "Hover or click the icon" : "Click the icon to reopen")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.4))
            Spacer()
            Text("esc")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.35))
        }
        .padding(.horizontal, 14)
        .frame(height: PanelMetrics.footerHeight)
    }
}

// MARK: - Rows

private struct VaultTile: View {
    let item: VaultItem
    let showLabel: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ItemIcon(item: item, size: 28)
                if showLabel {
                    Text(item.title.isEmpty ? item.kind.label : item.title)
                        .font(.system(size: 10.5, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 2)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: showLabel ? PanelMetrics.tileHeight : PanelMetrics.tileHeightCompact)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.14 : 0.05))
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(item.title.isEmpty ? item.target : "\(item.title)\n\(item.target)")
    }
}

private struct CommandRow: View {
    let item: VaultItem
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ItemIcon(item: item, size: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title.isEmpty ? item.target : item.title)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                    Text(item.target)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.4))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .frame(height: PanelMetrics.commandRowHeight)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.10 : 0.0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct ItemIcon: View {
    let item: VaultItem
    let size: CGFloat

    var body: some View {
        Group {
            if item.kind == .app, FileManager.default.fileExists(atPath: item.target) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: item.target))
                    .resizable()
                    .interpolation(.high)
            } else {
                Image(systemName: item.kind.symbol)
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.16)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .frame(width: size, height: size)
    }
}
