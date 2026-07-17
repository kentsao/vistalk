import Foundation

/// Fetches openly licensed (commercial-use) images from the Openverse API —
/// the in-app twin of tools/fetch_images.py, including its two hard-won
/// lessons: relax over-specific queries progressively, and validate that the
/// downloaded bytes are actually a usable image, not an HTML error page.
///
/// Privacy note: the only data sent is the scenario's topic keywords (never
/// learner text), over HTTPS.
struct OpenverseImage: Sendable {
    let data: Data
    let credit: String
    let license: String
}

struct OpenverseClient: Sendable {
    private static let minBytes = 15_000
    private static let magic: [[UInt8]] = [
        [0xFF, 0xD8], [0x89, 0x50, 0x4E, 0x47], Array("GIF8".utf8), Array("RIFF".utf8),
    ]

    let session: URLSession

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        session = URLSession(configuration: config)
    }

    /// Progressively simpler queries, mirroring fetch_images.query_candidates.
    static func queryCandidates(imageQuery: String, topic: String) -> [String] {
        let words = imageQuery
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        var candidates = [
            words.prefix(6).joined(separator: " "),
            words.prefix(3).joined(separator: " "),
            words.first.map { $0.lowercased() != topic.lowercased() ? "\(topic) \($0)" : topic }
                ?? topic,
            topic,
        ]
        candidates = candidates.map { $0.lowercased() }
        var seen = Set<String>()
        return candidates.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    static func looksLikeImage(_ data: Data) -> Bool {
        guard data.count >= minBytes else { return false }
        return magic.contains { data.starts(with: $0) }
    }

    func fetchImage(imageQuery: String, topic: String) async throws -> OpenverseImage? {
        for query in Self.queryCandidates(imageQuery: imageQuery, topic: topic) {
            var components = URLComponents(string: "https://api.openverse.org/v1/images/")!
            components.queryItems = [
                .init(name: "q", value: query),
                .init(name: "license_type", value: "commercial"),
                .init(name: "page_size", value: "10"),
            ]
            guard let url = components.url,
                let (data, response) = try? await session.data(from: url),
                (response as? HTTPURLResponse)?.statusCode == 200
            else { continue }

            struct SearchResponse: Decodable {
                struct Item: Decodable {
                    let url: String?
                    let creator: String?
                    let license: String?
                }
                let results: [Item]
            }
            guard let hits = try? JSONDecoder().decode(SearchResponse.self, from: data)
            else { continue }

            for hit in hits.results {
                guard let urlString = hit.url, let imageURL = URL(string: urlString),
                    let (bytes, imgResponse) = try? await session.data(from: imageURL),
                    (imgResponse as? HTTPURLResponse)?.statusCode == 200,
                    Self.looksLikeImage(bytes)
                else { continue }
                return OpenverseImage(
                    data: bytes,
                    credit: hit.creator ?? "unknown",
                    license: hit.license?.uppercased() ?? "")
            }
        }
        return nil
    }
}
