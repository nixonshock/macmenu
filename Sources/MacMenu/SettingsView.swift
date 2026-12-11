import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: VaultStore
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var loginError: String?
    @State private var repairLog: [String] = []
    @State private var hoveredAction: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                group("Look") { look }
                group("Behaviour") { behaviour }
                group("Menu bar") { mirrorSection }
                group("Notes") { notesEditor }
                group("Vault items") { itemEditor }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 560, minHeight: 480)
        .background(Color(nsColor: NSColor.windowBackgroundColor))
        .onAppear {
            launchAtLogin = LoginItem.isEnabled
            store.refreshTrust()
        }
        // A permission granted in System Settings must show up here without a restart.
        .onReceive(Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()) { _ in
            store.refreshTrust()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            store.refreshTrust()
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "chevron.down.2")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text("MacMenu").font(.system(size: 15, weight: .semibold))
                Text("Click the double chevron in the menu bar to drop the vault.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    // MARK: Look

    private var look: some View {
        VStack(spacing: 0) {
            pickerRow("Layout", subtitle: "Tiles for icons, list for reading names.",
                      selection: Binding(get: { store.layoutStyle }, set: { store.layoutStyle = $0 }),
                      options: LayoutStyle.allCases.map { ($0.label, $0) })
            divider
            pickerRow("Density", subtitle: "Compact fits more; normal is easier to hit.",
                      selection: Binding(get: { store.density }, set: { store.density = $0 }),
                      options: Density.allCases.map { ($0.label, $0) })
            divider
            toggleRow("Show app names", subtitle: "Labels under the tiles.",
                      isOn: Binding(get: { store.showLabels }, set: { store.showLabels = $0 }))
            divider
            pickerRow("Columns", subtitle: "How many panes sit side by side. Extra panes stack in the last column.",
                      selection: Binding(get: { store.columns }, set: { store.columns = $0 }),
                      options: [("1", 1), ("2", 2), ("3", 3)])
            divider
            toggleRow("Notes pane", subtitle: "The quick-note editor.",
                      isOn: Binding(get: { store.showNotes }, set: { store.showNotes = $0 }))
            divider
            toggleRow("Shortcuts pane", subtitle: "Your apps, links and shell commands.",
                      isOn: Binding(get: { store.showShortcuts }, set: { store.showShortcuts = $0 }))
        }
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
    }

    // MARK: Behaviour

    private var behaviour: some View {
        VStack(spacing: 0) {
            toggleRow("Open on hover", subtitle: "Opens when the pointer rests on the icon, without a click.",
                      isOn: Binding(get: { store.openOnHover }, set: { store.openOnHover = $0 }))
            divider
            toggleRow("Close after launching", subtitle: "The panel gets out of the way once you pick something.",
                      isOn: Binding(get: { store.closeAfterLaunch }, set: { store.closeAfterLaunch = $0 }))
            divider
            loginRow
        }
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
    }

    private var loginRow: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Launch at login")
                    .font(.system(size: 12, weight: .medium))
                    .onTapGesture { toggleLogin() }
                Text(loginError ?? "Starts MacMenu when you log in.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(loginError == nil ? Color.secondary : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("", isOn: Binding(get: { launchAtLogin }, set: { _ in toggleLogin() }))
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .padding(12)
    }

    private func toggleLogin() {
        let wanted = !launchAtLogin
        do {
            try LoginItem.set(wanted)
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        launchAtLogin = LoginItem.isEnabled
    }

    // MARK: Menu bar mirror

    private var mirrorSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            toggleRow("MacMenu is the last icon",
                      subtitle: "Hides the icons beside it, so the bar ends with the double chevron. The icons come back while the vault is open. macOS 27 caps how far this can push.",
                      isOn: Binding(get: { store.hideRest }, set: { store.hideRest = $0 }))
            divider
            if store.hideRest {
                squeezeRow
                divider
            }
            toggleRow("Mirror other apps' menu bar items",
                      subtitle: "Lists their status titles inside the vault. Needs Accessibility permission.",
                      isOn: Binding(get: { store.mirrorEnabled }, set: { on in
                          store.mirrorEnabled = on
                          if on { store.scanMenuBar() }
                      }))
            divider
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(store.axTrusted ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(store.axTrusted ? "Accessibility granted — \(store.mirrorItems.count) item(s) readable"
                                         : "Accessibility not granted")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color.secondary)
                    Spacer()
                }
                HStack(spacing: 8) {
                    Button {
                        repairLog = PermissionRepair.fix()
                        store.refreshTrust()
                    } label: {
                        Label("Fix Permission", systemImage: "wrench.and.screwdriver")
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)

                    Spacer(minLength: 8)

                    iconAction("arrow.clockwise", "Recheck whether macOS has granted Accessibility") {
                        store.refreshTrust()
                    }
                    iconAction("arrow.triangle.2.circlepath", "Relaunch MacMenu so macOS picks up the change") {
                        AppControl.relaunch()
                    }
                    iconAction("lock.shield", "Open Privacy & Security → Accessibility") {
                        AXMirror.openAccessibilitySettings()
                    }
                    iconAction("magnifyingglass", "Scan the menu bar again") {
                        store.scanMenuBar()
                    }
                    iconAction("square.and.arrow.up", "Write ax-dump.json and reveal it in Finder") {
                        if let url = store.exportMenuBarDump() {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        }
                    }
                }
                .font(.system(size: 11))

                // Hovering an icon explains it here, so the row can stay small.
                Text(hoveredAction ?? "Fix Permission clears old entries, ejects installer volumes and asks macOS again.")
                    .font(.system(size: 10))
                    .foregroundStyle(hoveredAction == nil ? Color.secondary : Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !repairLog.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(repairLog, id: \.self) { line in
                            Text(line)
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(Color.secondary)
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(0.05)))
                }
                Text("Running from \(AppControl.bundlePath)")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(Color.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                appCopiesNote
                if !store.axTrusted {
                    Text("Granted but still not seen? Each build is a new ad-hoc signature, so macOS keeps the old entry: in System Settings select MacMenu, click − to remove it, then add the app from Applications again — or press Relaunch MacMenu.")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("The dump records every menu bar item macOS exposes, including ones MacMenu cannot read — send it over if the list comes up short.")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            divider
            mirrorCuration
        }
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
    }

    private func iconAction(_ symbol: String, _ detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 26, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(hoveredAction == detail ? 0.14 : 0.06))
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside {
                hoveredAction = detail
            } else if hoveredAction == detail {
                hoveredAction = nil
            }
        }
        .help(detail)
    }

    /// How hard the spacer pushes. One slider instead of juggling ⌘-drag: what vanishes is
    /// what the vault should be holding, so the count is shown live.
    private var squeezeRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("How much bar to swallow")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Text("\(Int(store.hideStrength * 100))%")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Slider(value: Binding(get: { store.hideStrength }, set: { store.hideStrength = $0 }),
                   in: 0.1...1.0)
            Text("100% is as far as macOS lets a status item push. \(store.offscreenItems.count) item(s) are off the bar right now — that is the space the vault is standing in for.")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !store.unreachableItems.isEmpty {
                Text("\(store.unreachableItems.count) icon(s) sit to the right of ⌄⌄. The bar only grows leftwards, so those can never be pushed — hold ⌘ and drag the chevron past them, then raise the slider.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Adopt everything that is off the bar") {
                store.adoptOffscreenItems()
            }
            .buttonStyle(.bordered)
            .disabled(store.offscreenItems.isEmpty)
        }
        .padding(12)
    }

    private var appCopiesNote: some View {
        let copies = AppControl.copiesOfApp()
        return Group {
            if copies.count > 1 {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(copies.count) copies of MacMenu.app found — macOS grants permission per copy, so only the /Applications one counts:")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(copies, id: \.self) { path in
                        Text(path)
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(Color.secondary)
                    }
                }
            }
        }
    }

    /// "com.nixonshock.Timewise|#0" -> "Timewise", for pins whose app is not running.
    private func appName(fromKey key: String) -> String {
        guard let bundle = key.split(separator: "|").first.map(String.init) else { return key }
        return bundle.split(separator: ".").last.map(String.init) ?? bundle
    }

    private func pinnedRow(_ key: String) -> some View {
        let item = store.mirrorItems.first { $0.key == key }
        let position = (store.mirrorPins.firstIndex(of: key) ?? 0) + 1
        return HStack(spacing: 8) {
            Text("\(position).")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Color.secondary)
                .frame(width: 18, alignment: .trailing)
            Text(item?.label ?? "\(appName(fromKey: key)) — not running")
                .font(.system(size: 11))
                .foregroundStyle(item == nil ? Color.secondary : Color.primary)
                .lineLimit(1)
            Text(item?.value ?? "")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(Color.secondary)
            Spacer(minLength: 0)
            Button { store.movePin(key, by: -1) } label: { Image(systemName: "arrow.up") }
                .buttonStyle(.borderless)
            Button { store.movePin(key, by: 1) } label: { Image(systemName: "arrow.down") }
                .buttonStyle(.borderless)
            Button { store.togglePin(key) } label: { Image(systemName: "minus.circle") }
                .buttonStyle(.borderless)
                .foregroundStyle(Color.red)
        }
    }

    private var mirrorCuration: some View {
        VStack(alignment: .leading, spacing: 8) {
            if store.mirrorItems.isEmpty {
                Text("Press Scan now to discover what your apps put in the menu bar.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.secondary)
            } else {
                Text("IN THE VAULT — IN THIS ORDER")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color.secondary)
                    .tracking(0.5)
                if store.mirrorPins.isEmpty {
                    Text("Nothing picked yet — tick items below.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color.secondary)
                } else {
                    VStack(spacing: 4) {
                        ForEach(store.mirrorPins, id: \.self) { key in
                            pinnedRow(key)
                        }
                    }
                }

                Divider().opacity(0.4)

                Text("AVAILABLE")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color.secondary)
                    .tracking(0.5)
                VStack(spacing: 4) {
                    ForEach(store.mirrorItems.filter { !store.mirrorPins.contains($0.key) }) { item in
                        HStack(spacing: 8) {
                            Button { store.togglePin(item.key) } label: { Image(systemName: "plus.circle") }
                                .buttonStyle(.borderless)
                            Text(item.label)
                                .font(.system(size: 11))
                                .lineLimit(1)
                            Text(item.value)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(Color.secondary)
                            Spacer(minLength: 0)
                            Text(item.appName)
                                .font(.system(size: 9.5))
                                .foregroundStyle(Color.secondary)
                        }
                    }
                    if store.mirrorItems.allSatisfy({ store.mirrorPins.contains($0.key) }) {
                        Text("Everything discovered is already in the vault.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.secondary)
                    }
                }
            }
        }
        .padding(12)
    }

    // MARK: Notes

    private var notesEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            if store.notes.isEmpty {
                Text("No notes yet — the panel creates one when you start typing.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach($store.notes) { $note in
                        HStack(spacing: 8) {
                            Image(systemName: "note.text")
                                .foregroundStyle(.secondary)
                            TextField("Title", text: $note.title)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 140)
                            Text(note.body.split(separator: "\n").first.map(String.init) ?? "Empty")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Button { store.selectNote(note.id) } label: {
                                Image(systemName: note.id == store.activeNote?.id ? "checkmark.circle.fill" : "circle")
                            }
                            .buttonStyle(.borderless)
                            .help("Make this the active note")
                            Button { store.removeNote(id: note.id) } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.red)
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.05)))
                    }
                }
            }
            HStack(spacing: 10) {
                Button("Add note") { store.addNote(title: "Note \(store.notes.count + 1)") }
                Text("The note you last edited reopens automatically.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .font(.system(size: 11.5))
        }
    }

    // MARK: Items

    private var itemEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            if store.items.isEmpty {
                Text("No items yet — add an app, a link or a shell command.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach($store.items) { $item in
                        VaultRow(item: $item, store: store)
                    }
                }
            }
            HStack(spacing: 8) {
                Button("Add App…") { addApp() }
                Button("Add Command…") {
                    store.add(VaultItem(kind: .command, title: "New command", target: "open -a Terminal"))
                }
                Button("Add Link…") {
                    store.add(VaultItem(kind: .url, title: "New link", target: "https://"))
                }
                Spacer()
                Button("Show vault file") {
                    NSWorkspace.shared.activateFileViewerSelecting([store.fileURL])
                }
                .buttonStyle(.link)
            }
            .font(.system(size: 11.5))
        }
    }

    // MARK: Building blocks

    private var divider: some View {
        Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1).padding(.leading, 12)
    }

    private func toggleRow(_ title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .onTapGesture { isOn.wrappedValue.toggle() }
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .padding(12)
    }

    private func pickerRow<T: Hashable>(_ title: String, subtitle: String,
                                        selection: Binding<T>, options: [(String, T)]) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Picker("", selection: selection) {
                ForEach(options, id: \.1) { option in
                    Text(option.0).tag(option.1)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 170)
        }
        .padding(12)
    }

    @ViewBuilder
    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
            content()
        }
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        if panel.runModal() == .OK {
            for url in panel.urls {
                let name = url.deletingPathExtension().lastPathComponent
                store.add(VaultItem(kind: .app, title: name, target: url.path))
            }
        }
    }
}

private struct VaultRow: View {
    @Binding var item: VaultItem
    @ObservedObject var store: VaultStore
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            icon
                .frame(width: 24, height: 24)

            VStack(spacing: 4) {
                TextField("Name", text: $item.title)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                TextField("Target — app path, URL or shell command", text: $item.target)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11, design: .monospaced))
            }

            Picker("", selection: $item.kind) {
                ForEach(VaultKind.allCases) { kind in
                    Text(kind.label).tag(kind)
                }
            }
            .labelsHidden()
            .frame(width: 92)

            Button { store.move(id: item.id, by: -1) } label: {
                Image(systemName: "arrow.up")
            }
            .buttonStyle(.borderless)
            .help("Move up")

            Button { store.move(id: item.id, by: 1) } label: {
                Image(systemName: "arrow.down")
            }
            .buttonStyle(.borderless)
            .help("Move down")

            if item.kind == .url {
                Button { store.refreshMetadata(for: item.id) } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(.borderless)
                .help("Fetch the real title and icon again")
            }

            Button { Runner.run(item) } label: {
                Image(systemName: "play.fill")
            }
            .buttonStyle(.borderless)
            .help("Test this item")

            Button { store.remove(id: item.id) } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.red)
            .help("Remove")
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(hovering ? 0.09 : 0.05))
        )
        .onHover { hovering = $0 }
        .onChange(of: item.target) { newValue in
            // Pull the page's own name once a full URL has been typed.
            if item.kind == .url, newValue.hasPrefix("http"), newValue.contains("."), newValue.count > 12 {
                store.fetchTitle(for: item)
            }
        }
    }

    @ViewBuilder
    private var icon: some View {
        if let artwork = store.artwork[item.id] {
            Image(nsImage: artwork)
                .resizable()
                .interpolation(.high)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        } else if item.kind == .app, FileManager.default.fileExists(atPath: item.target) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.target))
                .resizable()
                .interpolation(.high)
        } else {
            Image(systemName: item.kind.symbol)
                .resizable()
                .scaledToFit()
                .padding(3)
                .foregroundStyle(.secondary)
        }
    }
}
