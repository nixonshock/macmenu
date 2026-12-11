import AppKit
import Combine
import CryptoKit
import Foundation

// MARK: - Item model

enum VaultKind: String, Codable, CaseIterable, Identifiable {
    case app
    case command
    case url
    case folder

    var id: String { rawValue }

    var label: String {
        switch self {
        case .app: return "App"
        case .command: return "Command"
        case .url: return "Link"
        case .folder: return "Folder"
        }
    }

    var symbol: String {
        switch self {
        case .app: return "app.dashed"
        case .command: return "terminal"
        case .url: return "link"
        case .folder: return "folder"
        }
    }
}

// MARK: - Presentation preferences

enum LayoutStyle: String, Codable, CaseIterable, Identifiable {
    case tiles
    case list

    var id: String { rawValue }
    var label: String {
        switch self {
        case .tiles: return "Tiles"
        case .list: return "List"
        }
    }
}

enum Density: String, Codable, CaseIterable, Identifiable {
    case normal
    case compact

    var id: String { rawValue }
    var label: String {
        switch self {
        case .normal: return "Normal"
        case .compact: return "Compact"
        }
    }
}

struct VaultItem: Codable, Identifiable, Equatable {
    var id: UUID
    var kind: VaultKind
    var title: String
    var target: String

    init(id: UUID = UUID(), kind: VaultKind, title: String, target: String) {
        self.id = id
        self.kind = kind
        self.title = title
        self.target = target
    }

    // A missing key must not wipe the whole vault: decode field by field.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        kind = (try? c.decode(VaultKind.self, forKey: .kind)) ?? .app
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        target = (try? c.decode(String.self, forKey: .target)) ?? ""
    }
}

// MARK: - Notes

struct Note: Codable, Identifiable, Equatable {
    var id: UUID
    var title: String
    var body: String
    var updatedAt: Date

    init(id: UUID = UUID(), title: String = "Note", body: String = "", updatedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.body = body
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        title = (try? c.decode(String.self, forKey: .title)) ?? "Note"
        body = (try? c.decode(String.self, forKey: .body)) ?? ""
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date()
    }

    /// What the picker shows: the title, or the first line of the body.
    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let firstLine = body
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first
            .map(String.init) ?? ""
        let clipped = firstLine.trimmingCharacters(in: .whitespaces)
        return clipped.isEmpty ? "Untitled" : String(clipped.prefix(28))
    }
}

// MARK: - Persistence

final class VaultStore: ObservableObject {
    @Published var items: [VaultItem] = [] { didSet { scheduleSave() } }
    @Published var notes: [Note] = [] { didSet { scheduleSave() } }
    @Published var activeNoteID: UUID? = nil { didSet { scheduleSave() } }

    /// Loaded link artwork. Not persisted — refetched from the cache on launch.
    @Published var artwork: [UUID: NSImage] = [:]

    @Published var openOnHover: Bool = false {
        didSet { defaults.set(openOnHover, forKey: Keys.openOnHover) }
    }
    @Published var closeAfterLaunch: Bool = true {
        didSet { defaults.set(closeAfterLaunch, forKey: Keys.closeAfterLaunch) }
    }
    @Published var showLabels: Bool = true {
        didSet { defaults.set(showLabels, forKey: Keys.showLabels) }
    }
    @Published var showNotes: Bool = true {
        didSet {
            defaults.set(showNotes, forKey: Keys.showNotes)
            objectWillChange.send()
        }
    }
    @Published var layoutStyle: LayoutStyle = .tiles {
        didSet {
            defaults.set(layoutStyle.rawValue, forKey: Keys.layoutStyle)
            objectWillChange.send()
        }
    }

    /// The three things the panel can show. Each one can be switched off, and the panel
    /// arranges whatever is left into one, two or three columns.
    enum Pane: String, CaseIterable, Identifiable {
        case notes
        case mirror
        case shortcuts

        var id: String { rawValue }

        var title: String {
            switch self {
            case .notes: return "Notes"
            case .mirror: return "Menu bar items"
            case .shortcuts: return "Shortcuts"
            }
        }
    }

    /// None of these is a hard limit — 0 columns is not a thing, so 1 is the floor.
    @Published var columns: Int = 2 {
        didSet {
            defaults.set(columns, forKey: Keys.columns)
            objectWillChange.send()
        }
    }

    @Published var showShortcuts: Bool = true {
        didSet {
            defaults.set(showShortcuts, forKey: Keys.showShortcuts)
            objectWillChange.send()
        }
    }

    /// Panes switched on, in the order they appear in the panel.
    var enabledPanes: [Pane] {
        var panes: [Pane] = []
        if showNotes { panes.append(.notes) }
        if mirrorEnabled { panes.append(.mirror) }
        if showShortcuts { panes.append(.shortcuts) }
        return panes
    }
    @Published var density: Density = .normal {
        didSet {
            defaults.set(density.rawValue, forKey: Keys.density)
            objectWillChange.send()
        }
    }

    /// Mirroring another app's status items needs Accessibility permission.
    @Published var mirrorEnabled: Bool = false {
        didSet {
            defaults.set(mirrorEnabled, forKey: Keys.mirrorEnabled)
            if !mirrorEnabled { mirrorItems = [] }
            objectWillChange.send()
        }
    }
    @Published var mirrorItems: [MirrorItem] = []
    @Published var axTrusted: Bool = AXMirror.isTrusted
    private var fetchingTitles = Set<UUID>()

    /// Which mirrored items to show in the vault, in the order the user arranged.
    @Published var mirrorPins: [String] = [] { didSet { scheduleSave() } }

    /// "MacMenu is the last icon": inflate a spacer to push the neighbouring icons away.
    @Published var hideRest: Bool = false {
        didSet {
            defaults.set(hideRest, forKey: Keys.hideRest)
            objectWillChange.send()
        }
    }

    /// How hard that spacer pushes, as a fraction of the most macOS will allow. One value
    /// to trade "show a few icons" against "free more space".
    @Published var hideStrength: Double = 1.0 {
        didSet {
            defaults.set(hideStrength, forKey: Keys.hideStrength)
            objectWillChange.send()
        }
    }

    /// Items the bar is clipping away right now — the ones the vault is standing in for.
    var offscreenItems: [MirrorItem] { mirrorItems.filter(\.offscreen) }

    /// Where our chevron sits on screen; set by the status-bar controller.
    @Published var chevronX: CGFloat = 0

    /// Icons that sit to the right of the chevron. Nothing can push those — the bar only
    /// grows leftwards — so they are reported instead of silently ignored.
    var unreachableItems: [MirrorItem] {
        guard chevronX > 0 else { return [] }
        return mirrorItems.filter { $0.screenX > chevronX + 2 }
    }

    var pinnedOffscreenCount: Int { pinnedMirror.filter(\.offscreen).count }

    /// Adopt everything the bar has already swallowed, so the vault matches the gap.
    func adoptOffscreenItems() {
        for item in offscreenItems where !mirrorPins.contains(item.key) {
            mirrorPins.append(item.key)
        }
    }

    enum Keys {
        static let openOnHover = "openOnHover"
        static let closeAfterLaunch = "closeAfterLaunch"
        static let showLabels = "showLabels"
        static let showNotes = "showNotes"
        static let layoutStyle = "layoutStyle"
        static let density = "density"
        static let mirrorEnabled = "mirrorEnabled"
        static let hideRest = "hideRest"
        static let columns = "columns"
        static let showShortcuts = "showShortcuts"
        static let hideStrength = "hideStrength"
    }

    private struct Snapshot: Codable {
        var version: Int
        var items: [VaultItem]
        var notes: [Note]
        var activeNoteID: UUID?
        var mirrorPins: [String]

        init(items: [VaultItem], notes: [Note], activeNoteID: UUID?, mirrorPins: [String], version: Int = 3) {
            self.items = items
            self.notes = notes
            self.activeNoteID = activeNoteID
            self.mirrorPins = mirrorPins
            self.version = version
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            version = (try? c.decode(Int.self, forKey: .version)) ?? 1
            items = (try? c.decode([VaultItem].self, forKey: .items)) ?? []
            notes = (try? c.decode([Note].self, forKey: .notes)) ?? []
            activeNoteID = try? c.decode(UUID.self, forKey: .activeNoteID)
            mirrorPins = (try? c.decode([String].self, forKey: .mirrorPins)) ?? []
        }
    }

    private let defaults = UserDefaults.standard
    private var loaded = false
    private var fileExisted = true
    private var saveWork: DispatchWorkItem?

    init() {
        defaults.register(defaults: [
            Keys.openOnHover: false,
            Keys.closeAfterLaunch: true,
            Keys.showLabels: true,
            Keys.showNotes: true,
            Keys.layoutStyle: LayoutStyle.tiles.rawValue,
            Keys.density: Density.normal.rawValue,
            Keys.mirrorEnabled: false,
            Keys.hideRest: false,
            Keys.columns: 2,
            Keys.showShortcuts: true,
            Keys.hideStrength: 1.0
        ])
        openOnHover = defaults.bool(forKey: Keys.openOnHover)
        closeAfterLaunch = defaults.bool(forKey: Keys.closeAfterLaunch)
        showLabels = defaults.bool(forKey: Keys.showLabels)
        showNotes = defaults.bool(forKey: Keys.showNotes)
        layoutStyle = LayoutStyle(rawValue: defaults.string(forKey: Keys.layoutStyle) ?? "") ?? .tiles
        density = Density(rawValue: defaults.string(forKey: Keys.density) ?? "") ?? .normal
        mirrorEnabled = defaults.bool(forKey: Keys.mirrorEnabled)
        hideRest = defaults.bool(forKey: Keys.hideRest)
        columns = max(1, min(3, defaults.integer(forKey: Keys.columns)))
        showShortcuts = defaults.bool(forKey: Keys.showShortcuts)
        hideStrength = defaults.double(forKey: Keys.hideStrength)
        load()
        // First run: open with a usable note area instead of an empty section with no way in.
        if notes.isEmpty && !fileExisted {
            addNote(title: "Scratch")
        }
        loadArtwork()
    }

    var folderURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("MacMenu", isDirectory: true)
    }

    var fileURL: URL { folderURL.appendingPathComponent("vault.json") }

    func load() {
        defer { loaded = true }
        guard let data = try? Data(contentsOf: fileURL) else {
            fileExisted = false
            return
        }
        fileExisted = true
        guard let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else {
            NSLog("MacMenu: vault.json could not be decoded; keeping an empty vault")
            return
        }
        items = snapshot.items
        notes = snapshot.notes
        activeNoteID = snapshot.activeNoteID
        mirrorPins = snapshot.mirrorPins
        if activeNoteID == nil { activeNoteID = notes.first?.id }
    }

    func save() {
        do {
            try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
            let snapshot = Snapshot(items: items, notes: notes, activeNoteID: activeNoteID,
                                    mirrorPins: mirrorPins)
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            NSLog("MacMenu: could not save vault: \(error.localizedDescription)")
        }
    }

    private func scheduleSave() {
        guard loaded else { return }
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.save() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    // MARK: Items

    func add(_ item: VaultItem) {
        items.append(item)
        if item.kind == .url {
            fetchArtwork(for: item)
            fetchTitle(for: item)
        }
    }

    /// A tile called "New link" or a bare URL means nobody named it yet.
    func isPlaceholderTitle(_ title: String, target: String) -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty
            || trimmed == "New link"
            || trimmed == target
            || trimmed.hasPrefix("http://")
            || trimmed.hasPrefix("https://")
    }

    func applyTitle(_ title: String, to id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let clipped = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(90))
        guard !clipped.isEmpty, items[index].title != clipped else { return }
        items[index].title = clipped
    }

    /// Fills in the real name of a link unless one was typed by hand.
    func fetchTitle(for item: VaultItem, force: Bool = false) {
        guard item.kind == .url else { return }
        guard force || isPlaceholderTitle(item.title, target: item.target) else { return }
        guard !fetchingTitles.contains(item.id) else { return }
        fetchingTitles.insert(item.id)
        let target = item.target
        let id = item.id
        Task { @MainActor in
            defer { self.fetchingTitles.remove(id) }
            guard let title = await LinkMetadataLoader.title(for: target) else { return }
            self.applyTitle(title, to: id)
        }
    }

    /// Toolbar action: re-read the page's name and artwork.
    func refreshMetadata(for id: UUID) {
        guard let item = items.first(where: { $0.id == id }), item.kind == .url else { return }
        artwork[id] = nil
        fetchArtwork(for: item)
        fetchTitle(for: item, force: true)
    }

    func remove(id: UUID) {
        items.removeAll { $0.id == id }
    }

    func move(id: UUID, by delta: Int) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let target = index + delta
        guard target >= 0, target < items.count else { return }
        items.swapAt(index, target)
    }

    var appItems: [VaultItem] { items.filter { $0.kind != .command } }
    var commandItems: [VaultItem] { items.filter { $0.kind == .command } }

    // MARK: Notes

    var activeNote: Note? {
        if let id = activeNoteID, let match = notes.first(where: { $0.id == id }) { return match }
        return notes.first
    }

    @discardableResult
    func addNote(title: String = "Note") -> Note {
        let note = Note(title: title)
        notes.append(note)
        activeNoteID = note.id
        return note
    }

    func removeNote(id: UUID) {
        notes.removeAll { $0.id == id }
        if activeNoteID == id { activeNoteID = notes.first?.id }
    }

    func selectNote(_ id: UUID) {
        activeNoteID = id
    }

    func updateActiveNote(_ text: String) {
        guard !notes.isEmpty else {
            addNote()
            updateActiveNote(text)
            return
        }
        let id = activeNoteID ?? notes[0].id
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        if notes[index].body == text { return }
        notes[index].body = text
        notes[index].updatedAt = Date()
    }

    var activeNoteBody: String { activeNote?.body ?? "" }

    /// Keeps the panel honest about height: the notes area counts whenever it is shown,
    /// even before the first note exists — an empty section is what made the editor
    /// impossible to find.
    var notesVisible: Bool { showNotes }

    // MARK: Menu-bar mirror

    var mirrorVisible: Bool { mirrorEnabled }

    /// Re-reads the Accessibility grant. macOS applies a TCC change to a *new* process
    /// reliably, so this is polled while settings are open and can be forced by hand.
    func refreshTrust() {
        let trusted = AXMirror.isTrusted
        if trusted != axTrusted { axTrusted = trusted }
    }

    /// Only the items the user picked, in their chosen order.
    var pinnedMirror: [MirrorItem] {
        let byKey = Dictionary(mirrorItems.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        return mirrorPins.compactMap { byKey[$0] }
    }

    func togglePin(_ key: String) {
        if let index = mirrorPins.firstIndex(of: key) {
            mirrorPins.remove(at: index)
        } else {
            mirrorPins.append(key)
        }
    }

    func movePin(_ key: String, by delta: Int) {
        guard let index = mirrorPins.firstIndex(of: key) else { return }
        let target = index + delta
        guard target >= 0, target < mirrorPins.count else { return }
        mirrorPins.swapAt(index, target)
    }

    /// Reads other apps' status items. Runs off the main thread: each AX round trip can
    /// block for a fraction of a second and there are dozens of apps.
    func scanMenuBar() {
        axTrusted = AXMirror.isTrusted
        guard mirrorEnabled, axTrusted else {
            if !mirrorItems.isEmpty { mirrorItems = [] }
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let items = AXMirror.scan()
            DispatchQueue.main.async {
                self?.mirrorItems = items
                self?.normalizePins()
            }
        }
    }

    /// Older builds keyed pins by the item's title, which ticks every minute, so the pin
    /// stopped matching and the panel fell back to "Pick items to show here". Re-attach
    /// those pins to the item's position when the owning app is unambiguous.
    private func normalizePins() {
        guard !mirrorPins.isEmpty else { return }
        let valid = Set(mirrorItems.map(\.key))
        var resolved: [String] = []
        for pin in mirrorPins {
            var key = pin
            if !valid.contains(pin),
               let bundle = pin.split(separator: "|").first.map(String.init), !bundle.isEmpty {
                let owned = mirrorItems.filter { $0.bundleID == bundle }
                if owned.count == 1, let only = owned.first { key = only.key }
            }
            if !resolved.contains(key) { resolved.append(key) }
        }
        if resolved != mirrorPins { mirrorPins = resolved }
    }

    @discardableResult
    func exportMenuBarDump() -> URL? {
        AXMirror.exportDump(to: folderURL)
    }

    // MARK: Link artwork

    private func loadArtwork() {
        for item in items where item.kind == .url {
            if let image = IconLoader.shared.cachedImage(for: item.target) {
                artwork[item.id] = image
            } else {
                fetchArtwork(for: item)
            }
            fetchTitle(for: item)
        }
    }

    func fetchArtwork(for item: VaultItem) {
        guard item.kind == .url, artwork[item.id] == nil else { return }
        let target = item.target
        let id = item.id
        Task { @MainActor in
            if let image = await IconLoader.shared.image(for: target) {
                self.artwork[id] = image
            }
        }
    }
}
