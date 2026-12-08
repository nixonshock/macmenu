import AppKit
import CryptoKit
import Foundation

/// Fetches and caches the artwork for link items: site favicon by default, video or
/// album cover for YouTube and Spotify, because a link tile with a real image reads
/// instantly and a generic glyph does not.
final class IconLoader {
    static let shared = IconLoader()

    private let folder: URL
    private var inFlight = Set<String>()

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        folder = base.appendingPathComponent("MacMenu/icons", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func cachedImage(for urlString: String) -> NSImage? {
        let file = folder.appendingPathComponent(Self.key(for: urlString)).appendingPathExtension("png")
        guard let data = try? Data(contentsOf: file) else { return nil }
        return NSImage(data: data)
    }

    @MainActor
    func image(for urlString: String) async -> NSImage? {
        if let cached = cachedImage(for: urlString) { return cached }
        guard !inFlight.contains(urlString) else { return nil }
        inFlight.insert(urlString)
        defer { inFlight.remove(urlString) }

        guard let remote = Self.remoteImageURL(for: urlString) else { return nil }
        guard let data = await Self.fetch(remote) else { return nil }

        if let image = NSImage(data: data) {
            persist(image, for: urlString)
            return image
        }
        // Spotify's oEmbed answers with JSON, not an image.
        if let cover = Self.spotifyCoverURL(from: data), let coverData = await Self.fetch(cover),
           let image = NSImage(data: coverData) {
            persist(image, for: urlString)
            return image
        }
        return nil
    }

    // MARK: Remote resolution

    static func remoteImageURL(for urlString: String) -> URL? {
        guard let url = URL(string: urlString), let host = url.host?.lowercased() else { return nil }

        if host.contains("youtube.com") || host.contains("youtu.be") {
            if let id = youTubeID(from: url) {
                return URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg")
            }
        }
        if host.contains("spotify.com") {
            let encoded = urlString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? urlString
            return URL(string: "https://open.spotify.com/oembed?url=\(encoded)")
        }
        // A 64pt favicon PNG. Google's endpoint answers for any host and needs no key.
        let bare = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return URL(string: "https://www.google.com/s2/favicons?domain=\(bare)&sz=64")
    }

    static func youTubeID(from url: URL) -> String? {
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let value = components.queryItems?.first(where: { $0.name == "v" })?.value,
           !value.isEmpty {
            return value
        }
        if url.host?.lowercased().contains("youtu.be") == true {
            let id = url.lastPathComponent
            return id.isEmpty ? nil : id
        }
        let parts = url.pathComponents.filter { $0 != "/" }
        if let first = parts.first, ["shorts", "embed", "live"].contains(first), parts.count > 1 {
            return parts[1]
        }
        return nil
    }

    static func spotifyCoverURL(from data: Data) -> URL? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let thumb = object["thumbnail_url"] as? String else { return nil }
        return URL(string: thumb)
    }

    static func fetch(_ url: URL) async -> Data? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("MacMenu/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request) else { return nil }
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 { return nil }
        return data
    }

    // MARK: Cache

    private func persist(_ image: NSImage, for urlString: String) {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        let file = folder.appendingPathComponent(Self.key(for: urlString)).appendingPathExtension("png")
        try? png.write(to: file, options: .atomic)
    }

    static func key(for urlString: String) -> String {
        let digest = SHA256.hash(data: Data(urlString.utf8))
        return digest.map { String(format: "%02x", $0) }.joined().prefix(32).description
    }
}
