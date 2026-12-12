import Foundation

/// Decodes a JSON value that may be a String or a number, always as a String.
struct FlexibleString: Decodable {
    let value: String

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let string = try? container.decode(String.self) {
            value = string
        } else if let int = try? container.decode(Int.self) {
            value = String(int)
        } else if let double = try? container.decode(Double.self) {
            value = String(Int(double))
        } else {
            value = ""
        }
    }
}

// MARK: - Kuwo search

struct KuwoSearchResponse: Decodable {
    let code: Int?
    let data: KuwoSearchData?
}

struct KuwoSearchData: Decodable {
    let items: [KuwoItem]?
}

struct KuwoItem: Decodable {
    let song: String?
    let singer: String?
    let album: String?
    let time: FlexibleString?
    let rid: String?
    let picture: String?
    let types: [KuwoType]?
}

struct KuwoType: Decodable {
    let level: String?
    let bitrate: FlexibleString?
    let format: String?
    let size: String?
}

// MARK: - Kuwo detail (direct audio URL)

struct KuwoDetailResponse: Decodable {
    let data: KuwoDetailData?
}

struct KuwoDetailData: Decodable {
    let url: String?
    let format: String?
    let bitrate: FlexibleString?
    let level: String?
    let lyric: String?
    let lrc: String?
}

// MARK: - Meting (NetEase / QQ) search

struct MetingItem: Decodable {
    let name: String?
    let artist: String?
    let pic: String?
    let url: String?
    let lrc: String?
}

/// Search + direct-URL clients. Kuwo (oiapi.net) is the primary source and was
/// verified live; Meting (api.qijieya.cn) is a secondary source that may
/// return empty results when its proxy is down, so failures are tolerated.
final class APIService {

    static let shared = APIService()

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
        ]
        session = URLSession(configuration: config)
    }

    // MARK: - Combined search

    /// Searches Kuwo first, then NetEase and QQ via Meting. Each source is
    /// independent: one failing never blocks the others.
    func searchAll(keyword: String, completion: @escaping ([Song]) -> Void) {
        let group = DispatchGroup()
        var kuwoSongs: [Song] = []
        var neteaseSongs: [Song] = []
        var tencentSongs: [Song] = []

        group.enter()
        searchKuwo(keyword: keyword) { songs in
            kuwoSongs = songs
            group.leave()
        }

        group.enter()
        searchMeting(keyword: keyword, server: "netease", source: .netease) { songs in
            neteaseSongs = songs
            group.leave()
        }

        group.enter()
        searchMeting(keyword: keyword, server: "tencent", source: .tencent) { songs in
            tencentSongs = songs
            group.leave()
        }

        group.notify(queue: .main) {
            completion(kuwoSongs + neteaseSongs + tencentSongs)
        }
    }

    // MARK: - Kuwo

    func searchKuwo(keyword: String, limit: Int = 10, completion: @escaping ([Song]) -> Void) {
        var components = URLComponents(string: "https://oiapi.net/api/Kuwo")!
        components.queryItems = [
            URLQueryItem(name: "msg", value: keyword),
            URLQueryItem(name: "page", value: "1"),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        guard let url = components.url else {
            completion([])
            return
        }
        let task = session.dataTask(with: url) { data, _, _ in
            guard let data = data,
                  let response = try? JSONDecoder().decode(KuwoSearchResponse.self, from: data),
                  let items = response.data?.items else {
                completion([])
                return
            }
            var songs: [Song] = []
            for (index, item) in items.enumerated() {
                let rid = item.rid ?? "kuwo-\(index)"
                let song = Song(
                    id: "kuwo-\(rid)",
                    source: .kuwo,
                    songId: rid,
                    title: item.song ?? "",
                    artist: item.singer ?? "",
                    album: item.album ?? "",
                    coverURL: URL(string: item.picture ?? ""),
                    duration: TimeInterval(item.time?.value ?? ""),
                    audioURL: nil,
                    qualityLabel: Self.bestQualityLabel(from: item.types),
                    lyric: nil,
                    keyword: keyword,
                    kuwoIndex: index + 1
                )
                songs.append(song)
            }
            completion(songs)
        }
        task.resume()
    }

    /// Resolves a Kuwo song's direct audio URL (and lyric, when available).
    func fetchKuwoDetail(song: Song, completion: @escaping (Song) -> Void) {
        guard let keyword = song.keyword, let index = song.kuwoIndex else {
            completion(song)
            return
        }
        var components = URLComponents(string: "https://oiapi.net/api/Kuwo")!
        components.queryItems = [
            URLQueryItem(name: "msg", value: keyword),
            URLQueryItem(name: "n", value: String(index)),
            URLQueryItem(name: "br", value: "1")
        ]
        guard let url = components.url else {
            completion(song)
            return
        }
        let task = session.dataTask(with: url) { data, _, _ in
            guard let data = data,
                  let response = try? JSONDecoder().decode(KuwoDetailResponse.self, from: data),
                  let detail = response.data else {
                completion(song)
                return
            }
            var resolved = song
            if var urlString = detail.url, !urlString.isEmpty {
                // Prefer https so App Transport Security never blocks playback.
                if urlString.hasPrefix("http://") {
                    urlString = "https://" + urlString.dropFirst("http://".count)
                }
                resolved.audioURL = URL(string: urlString)
            }
            if let format = detail.format?.lowercased(), !format.isEmpty {
                if format.contains("flac") || format.contains("wav") || format.contains("ape") {
                    resolved.qualityLabel = "FLAC"
                } else if let bitrate = detail.bitrate?.value, !bitrate.isEmpty {
                    resolved.qualityLabel = bitrate + "K"
                }
            }
            resolved.lyric = detail.lyric ?? detail.lrc
            completion(resolved)
        }
        task.resume()
    }

    /// Picks the best quality label from a Kuwo item's type list.
    private static func bestQualityLabel(from types: [KuwoType]?) -> String? {
        guard let types = types, !types.isEmpty else { return nil }
        for type in types {
            let format = (type.format ?? "").lowercased()
            if format.contains("flac") || format.contains("wav") || format.contains("ape") {
                return "FLAC"
            }
        }
        let bitrates = types.compactMap { Int($0.bitrate?.value ?? "") }
        if let max = bitrates.max() {
            return "\(max)K"
        }
        return nil
    }

    // MARK: - Meting (NetEase / QQ)

    func searchMeting(keyword: String, server: String, source: MusicSource, completion: @escaping ([Song]) -> Void) {
        var components = URLComponents(string: "https://api.qijieya.cn/meting/")!
        components.queryItems = [
            URLQueryItem(name: "type", value: "search"),
            URLQueryItem(name: "id", value: keyword),
            URLQueryItem(name: "limit", value: "10"),
            URLQueryItem(name: "server", value: server)
        ]
        guard let url = components.url else {
            completion([])
            return
        }
        let task = session.dataTask(with: url) { data, _, _ in
            guard let data = data,
                  let items = try? JSONDecoder().decode([MetingItem].self, from: data) else {
                completion([])
                return
            }
            var songs: [Song] = []
            for (index, item) in items.enumerated() {
                let songId = Self.songId(from: item.url) ?? "\(keyword)-\(index + 1)"
                let song = Song(
                    id: "\(server)-\(songId)",
                    source: source,
                    songId: songId,
                    title: item.name ?? "",
                    artist: item.artist ?? "",
                    album: "",
                    coverURL: URL(string: item.pic ?? ""),
                    duration: nil,
                    audioURL: URL(string: item.url ?? ""),
                    qualityLabel: nil,
                    lyric: item.lrc,
                    keyword: keyword,
                    kuwoIndex: nil
                )
                songs.append(song)
            }
            completion(songs)
        }
        task.resume()
    }

    /// Extracts the `id` query parameter from a Meting audio URL.
    private static func songId(from urlString: String?) -> String? {
        guard let urlString = urlString,
              let components = URLComponents(string: urlString) else {
            return nil
        }
        return components.queryItems?.first(where: { $0.name == "id" })?.value
    }
}
