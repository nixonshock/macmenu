import AppKit
import Foundation

/// Fetches the real name of a link so a tile never sits there called "New link".
/// oEmbed for the services that expose it (YouTube, Spotify), otherwise the page's
/// og:title, falling back to <title>.
enum LinkMetadataLoader {
    static func title(for urlString: String) async -> String? {
        guard let url = URL(string: urlString), let host = url.host?.lowercased() else { return nil }

        if host.contains("youtube.com") || host.contains("youtu.be") {
            if let title = await oEmbedTitle("https://www.youtube.com/oembed?format=json&url=\(encoded(urlString))") {
                return title
            }
        }
        if host.contains("spotify.com") {
            if let title = await oEmbedTitle("https://open.spotify.com/oembed?url=\(encoded(urlString))") {
                return title
            }
        }
        return await pageTitle(url)
    }

    private static func encoded(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? value
    }

    private static func oEmbedTitle(_ endpoint: String) async -> String? {
        guard let url = URL(string: endpoint), let data = await IconLoader.fetch(url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let title = object["title"] as? String, !title.isEmpty else { return nil }
        return title
    }

    private static func pageTitle(_ url: URL) async -> String? {
        guard let data = await IconLoader.fetch(url) else { return nil }
        let html = String(decoding: data.prefix(400_000), as: UTF8.self)
        let candidates = [
            "<meta[^>]+property=[\"']og:title[\"'][^>]*content=[\"']([^\"']+)",
            "<meta[^>]+content=[\"']([^\"']+)[\"'][^>]*property=[\"']og:title[\"']",
            "<title[^>]*>([^<]+)</title>"
        ]
        for pattern in candidates {
            if let raw = firstGroup(pattern: pattern, in: html) {
                let cleaned = decodeEntities(raw)
                if !cleaned.isEmpty { return cleaned }
            }
        }
        return nil
    }

    private static func firstGroup(pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > 1,
              let captured = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[captured])
    }

    private static func decodeEntities(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
