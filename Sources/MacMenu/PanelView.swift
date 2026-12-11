import AppKit
import SwiftUI

/// What drops out of the double chevron: notes, then the vault's items.
struct PanelView: View {
    @ObservedObject var store: VaultStore
    var onLaunch: (VaultItem) -> Void
    var onSettings: () -> Void
    var onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            panes
            separator
            footer
        }
        .frame(width: PanelMetrics.width(columnCount: max(1, columnGroups.count)))
        .background(panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .preferredColorScheme(.dark)
    }

    private var columnGroups: [[VaultStore.Pane]] {
        PanelMetrics.columns(panes: store.enabledPanes, requested: store.columns)
    }

    /// Whatever panes are switched on, laid out over 1–3 columns.
    private var panes: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(columnGroups.enumerated()), id: \.offset) { index, group in
                if index > 0 {
                    Rectangle()
                        .fill(Color.white.opacity(0.07))
                        .frame(width: 1)
                        .frame(maxHeight: .infinity)
                }
                VStack(alignment: .leading, spacing: PanelMetrics.sectionGap) {
                    ForEach(group) { pane in
                        paneBody(pane)
                    }
                }
                .padding(.horizontal, PanelMetrics.columnPadding)
                .frame(width: PanelMetrics.columnWidth + PanelMetrics.columnPadding * 2,
                       alignment: .topLeading)
            }
            if columnGroups.isEmpty {
                emptyStateView.padding(14)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func paneBody(_ pane: VaultStore.Pane) -> some View {
        switch pane {
        case .notes:
            NotesSection(store: store)
                .frame(maxHeight: .infinity, alignment: .topLeading)

        case .mirror:
            ScrollView(.vertical, showsIndicators: false) {
                MirrorSection(store: store,
                              onSettings: onSettings,
                              onPress: { item in
                                  if AXMirror.press(item.element) { onClose() }
                              })
            }
            .frame(maxHeight: .infinity, alignment: .topLeading)

        case .shortcuts:
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: PanelMetrics.sectionGap) {
                    if !store.appItems.isEmpty {
                        appsSection
                    }
                    if !store.commandItems.isEmpty {
                        commandList
                    }
                    if store.items.isEmpty {
                        emptyStateView
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity, alignment: .topLeading)
        }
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
            iconButton(store.layoutStyle == .tiles ? "list.bullet" : "square.grid.2x2",
                       help: store.layoutStyle == .tiles ? "Switch to list" : "Switch to tiles") {
                store.layoutStyle = store.layoutStyle == .tiles ? .list : .tiles
            }
            iconButton("gearshape", help: "Settings") { onSettings() }
            iconButton("power", help: "Quit MacMenu") { NSApp.terminate(nil) }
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

    @ViewBuilder
    private var appsSection: some View {
        switch store.layoutStyle {
        case .tiles: appGrid
        case .list: appList
        }
    }

    private var appGrid: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: PanelMetrics.rowGap),
                           count: PanelMetrics.tileColumns(density: store.density)),
            spacing: PanelMetrics.rowGap
        ) {
            ForEach(store.appItems) { item in
                VaultTile(item: item,
                          artwork: store.artwork[item.id],
                          showLabel: store.showLabels,
                          density: store.density) {
                    onLaunch(item)
                }
            }
        }
    }

    private var appList: some View {
        VStack(spacing: 0) {
            ForEach(store.appItems) { item in
                VaultListRow(item: item,
                             artwork: store.artwork[item.id],
                             density: store.density) {
                    onLaunch(item)
                }
                if item.id != store.appItems.last?.id {
                    rowDivider
                }
            }
        }
    }

    private var commandList: some View {
        VStack(spacing: 0) {
            ForEach(store.commandItems) { item in
                CommandRow(item: item, density: store.density) {
                    onLaunch(item)
                }
                if item.id != store.commandItems.last?.id {
                    rowDivider
                }
            }
        }
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.05))
            .frame(height: 1)
            .padding(.leading, 26)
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

// MARK: - Mirrored menu-bar items

struct MirrorSection: View {
    @ObservedObject var store: VaultStore
    var onSettings: () -> Void
    var onPress: (MirrorItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !store.axTrusted {
                permissionRow
            } else if store.pinnedMirror.isEmpty {
                if store.mirrorPins.isEmpty {
                    pickRow
                } else {
                    missingRow
                }
            } else {
                statusCaption
                ForEach(store.pinnedMirror) { item in
                    MirrorRow(item: item) { onPress(item) }
                    if item.id != store.pinnedMirror.last?.id {
                        Rectangle()
                            .fill(Color.white.opacity(0.05))
                            .frame(height: 1)
                            .padding(.leading, 24)
                    }
                }
            }
        }
    }

    private var pickRow: some View {
        Button(action: onSettings) {
            HStack(spacing: 6) {
                Image(systemName: "checklist")
                    .font(.system(size: 10, weight: .semibold))
                Text(store.mirrorItems.isEmpty ? "Scanning menu bar…" : "Pick items to show here")
                    .font(.system(size: 11, weight: .medium))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(.white.opacity(0.6))
            .padding(.horizontal, 6)
            .frame(height: PanelMetrics.mirrorRowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Pins exist but none of those apps are showing an item right now.
    private var missingRow: some View {
        Button { store.scanMenuBar() } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10, weight: .semibold))
                Text("Pinned item is not in the menu bar right now")
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                Spacer()
                Text("scan")
                    .font(.system(size: 9.5, weight: .semibold))
            }
            .foregroundStyle(.white.opacity(0.55))
            .padding(.horizontal, 6)
            .frame(height: PanelMetrics.mirrorRowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var statusCaption: some View {
        HStack(spacing: 5) {
            Text("\(store.pinnedMirror.count) in the vault")
            Text("·")
            Text(store.pinnedOffscreenCount > 0
                 ? "\(store.pinnedOffscreenCount) off the bar"
                 : "still in the bar")
                .foregroundStyle(store.pinnedOffscreenCount > 0
                                 ? Color.green.opacity(0.85)
                                 : Color.white.opacity(0.32))
            Spacer(minLength: 0)
        }
        .font(.system(size: 9.5))
        .foregroundStyle(Color.white.opacity(0.42))
        .padding(.bottom, 5)
    }

    private var permissionRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Accessibility permission needed")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.88))
            Text("Allow MacMenu in System Settings → Privacy & Security → Accessibility to read other apps' menu bar items.")
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
            Button("Fix Permission") {
                _ = PermissionRepair.fix()
            }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            Text("Already granted? Press Relaunch in Settings — macOS ties the permission to each build.")
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.4))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 2)
    }
}

private struct MirrorRow: View {
    let item: MirrorItem
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Circle()
                    .fill(item.offscreen ? Color.green.opacity(0.85) : Color.white.opacity(0.18))
                    .frame(width: 4, height: 4)
                Group {
                    if let icon = item.icon {
                        Image(nsImage: icon)
                            .resizable()
                            .interpolation(.high)
                    } else {
                        Image(systemName: "menubar.rectangle")
                            .resizable()
                            .scaledToFit()
                            .padding(2)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                .frame(width: 14, height: 14)

                Text(item.label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)

                Spacer(minLength: 6)

                Text(item.value)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .frame(height: PanelMetrics.mirrorRowHeight)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.10 : 0.0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("\(item.appName) — \(item.offscreen ? "off the bar, living in the vault" : "still visible in the menu bar"). Click to open its menu.")
    }
}

// MARK: - Notes

struct NotesSection: View {
    @ObservedObject var store: VaultStore
    @State private var hoveringAdd = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Menu {
                    ForEach(store.notes) { note in
                        Button {
                            store.selectNote(note.id)
                        } label: {
                            if note.id == store.activeNote?.id {
                                Label(note.displayTitle, systemImage: "checkmark")
                            } else {
                                Text(note.displayTitle)
                            }
                        }
                    }
                    Divider()
                    Button("New note") { store.addNote() }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "note.text")
                            .font(.system(size: 10, weight: .semibold))
                        Text(store.activeNote?.displayTitle ?? "Notes")
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 7.5, weight: .bold))
                    }
                    .foregroundStyle(.white.opacity(0.78))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()

                Spacer(minLength: 0)

                Text("\(store.notes.count)")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.35))
                Button { store.addNote() } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(hoveringAdd ? 0.9 : 0.5))
                }
                .buttonStyle(.plain)
                .onHover { hoveringAdd = $0 }
                .help("New note")
            }

            ZStack(alignment: .topLeading) {
                TextEditor(text: Binding(get: { store.activeNoteBody },
                                        set: { store.updateActiveNote($0) }))
                    .font(.system(size: 11.5))
                    .lineSpacing(2)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 4)
                if store.activeNoteBody.isEmpty {
                    Text("Type a quick note…")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.3))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                }
            }
            .frame(maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Rows

private struct VaultTile: View {
    let item: VaultItem
    let artwork: NSImage?
    let showLabel: Bool
    let density: Density
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ItemIcon(item: item, artwork: artwork, size: PanelMetrics.tileIconSize(density: density))
                if showLabel {
                    Text(item.title.isEmpty ? item.kind.label : item.title)
                        .font(.system(size: density == .compact ? 9.5 : 10.5, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 2)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: PanelMetrics.tileHeight(density: density, labels: showLabel))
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

private struct VaultListRow: View {
    let item: VaultItem
    let artwork: NSImage?
    let density: Density
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ItemIcon(item: item, artwork: artwork, size: PanelMetrics.listIconSize(density: density))
                Text(item.title.isEmpty ? item.kind.label : item.title)
                    .font(.system(size: density == .compact ? 11 : 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .frame(height: PanelMetrics.listRowHeight(density: density))
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.10 : 0.0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(item.target)
    }
}

private struct CommandRow: View {
    let item: VaultItem
    let density: Density
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ItemIcon(item: item, artwork: nil, size: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title.isEmpty ? item.target : item.title)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                    if density == .normal {
                        Text(item.target)
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.4))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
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
    let artwork: NSImage?
    let size: CGFloat

    var body: some View {
        Group {
            if let artwork = artwork {
                Image(nsImage: artwork)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            } else if item.kind == .app, FileManager.default.fileExists(atPath: item.target) {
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
