import AppKit
import Combine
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

// MARK: - Persistence

final class VaultStore: ObservableObject {
    @Published var items: [VaultItem] = [] { didSet { scheduleSave() } }

    @Published var openOnHover: Bool = false {
        didSet { defaults.set(openOnHover, forKey: Keys.openOnHover) }
    }
    @Published var closeAfterLaunch: Bool = true {
        didSet { defaults.set(closeAfterLaunch, forKey: Keys.closeAfterLaunch) }
    }
    @Published var showLabels: Bool = true {
        didSet { defaults.set(showLabels, forKey: Keys.showLabels) }
    }

    enum Keys {
        static let openOnHover = "openOnHover"
        static let closeAfterLaunch = "closeAfterLaunch"
        static let showLabels = "showLabels"
    }

    private struct Snapshot: Codable {
        var version: Int
        var items: [VaultItem]

        init(items: [VaultItem], version: Int = 1) {
            self.items = items
            self.version = version
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            version = (try? c.decode(Int.self, forKey: .version)) ?? 1
            items = (try? c.decode([VaultItem].self, forKey: .items)) ?? []
        }
    }

    private let defaults = UserDefaults.standard
    private var loaded = false
    private var saveWork: DispatchWorkItem?

    init() {
        defaults.register(defaults: [
            Keys.openOnHover: false,
            Keys.closeAfterLaunch: true,
            Keys.showLabels: true
        ])
        openOnHover = defaults.bool(forKey: Keys.openOnHover)
        closeAfterLaunch = defaults.bool(forKey: Keys.closeAfterLaunch)
        showLabels = defaults.bool(forKey: Keys.showLabels)
        load()
    }

    var folderURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("MacMenu", isDirectory: true)
    }

    var fileURL: URL { folderURL.appendingPathComponent("vault.json") }

    func load() {
        defer { loaded = true }
        guard let data = try? Data(contentsOf: fileURL) else { return }
        guard let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else {
            NSLog("MacMenu: vault.json could not be decoded; keeping an empty vault")
            return
        }
        items = snapshot.items
    }

    func save() {
        do {
            try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(Snapshot(items: items))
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

    func add(_ item: VaultItem) {
        items.append(item)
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
}

// MARK: - Panel geometry

enum PanelMetrics {
    static let width: CGFloat = 340
    static let maxHeight: CGFloat = 560
    static let columns = 4

    static let headerHeight: CGFloat = 42
    static let footerHeight: CGFloat = 28
    static let contentPadding: CGFloat = 24
    static let tileHeight: CGFloat = 66
    static let tileHeightCompact: CGFloat = 42
    static let commandRowHeight: CGFloat = 34
    static let sectionGap: CGFloat = 14
    static let rowGap: CGFloat = 8

    static func height(apps: Int, commands: Int, showLabels: Bool) -> CGFloat {
        if apps == 0 && commands == 0 {
            return headerHeight + footerHeight + 108
        }
        var content: CGFloat = 0
        if apps > 0 {
            let rows = Int(ceil(Double(apps) / Double(columns)))
            let tile = showLabels ? tileHeight : tileHeightCompact
            content += CGFloat(rows) * tile + CGFloat(max(0, rows - 1)) * rowGap
        }
        if commands > 0 {
            if apps > 0 { content += sectionGap }
            content += CGFloat(commands) * commandRowHeight
        }
        return min(maxHeight, headerHeight + footerHeight + contentPadding + content)
    }
}
