import Foundation

enum MusicSource: String {
    case kuwo = "酷我"
    case netease = "网易云"
    case tencent = "QQ音乐"
}

struct Song: Identifiable, Equatable {
    let id: String
    let source: MusicSource
    let songId: String
    let title: String
    let artist: String
    let album: String
    let coverURL: URL?
    let duration: TimeInterval?
    var audioURL: URL?
    var qualityLabel: String?
    var lyric: String?
    /// Kuwo detail lookup: 1-based index in the search results for `keyword`.
    var keyword: String?
    var kuwoIndex: Int?

    static func == (lhs: Song, rhs: Song) -> Bool {
        lhs.id == rhs.id
    }
}

/// Playback order for the queue.
enum PlayMode: String, CaseIterable {
    case sequence = "sequence"
    case repeatOne = "repeatOne"
    case shuffle = "shuffle"

    var label: String {
        switch self {
        case .sequence: return "顺序播放"
        case .repeatOne: return "单曲循环"
        case .shuffle: return "随机播放"
        }
    }

    var systemImage: String {
        switch self {
        case .sequence: return "repeat"
        case .repeatOne: return "repeat.1"
        case .shuffle: return "shuffle"
        }
    }

    func next() -> PlayMode {
        switch self {
        case .sequence: return .repeatOne
        case .repeatOne: return .shuffle
        case .shuffle: return .sequence
        }
    }
}

/// One entry in the playback queue. Covers streamed songs and local files.
struct QueueItem: Identifiable, Equatable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let coverURL: URL?
    let audioURL: URL
    let sourceLabel: String
    let lyric: String?
    /// The original streamed song, when this item came from search or recommendations.
    let song: Song?

    static func == (lhs: QueueItem, rhs: QueueItem) -> Bool {
        lhs.id == rhs.id
    }

    static func from(song: Song, audioURL: URL) -> QueueItem {
        QueueItem(
            id: song.id,
            title: song.title,
            artist: song.artist,
            album: song.album,
            coverURL: song.coverURL,
            audioURL: audioURL,
            sourceLabel: song.source.rawValue,
            lyric: song.lyric,
            song: song
        )
    }

    static func from(file: DownloadManager.DownloadedFile) -> QueueItem {
        QueueItem(
            id: "local-\(file.url.lastPathComponent)",
            title: file.title,
            artist: file.artist,
            album: "",
            coverURL: nil,
            audioURL: file.url,
            sourceLabel: "本地",
            lyric: nil,
            song: nil
        )
    }
}

/// A song saved to the playlist, persisted so it can be played again later
/// without downloading. Covers streamed songs and their metadata.
struct SavedSong: Codable, Identifiable, Equatable {
    let songID: String
    let sourceRaw: String
    let title: String
    let artist: String
    let album: String
    let coverURLString: String?
    let audioURLString: String?
    let keyword: String?
    let kuwoIndex: Int?

    var id: String { songID }

    init(song: Song) {
        songID = song.id
        sourceRaw = song.source.rawValue
        title = song.title
        artist = song.artist
        album = song.album
        coverURLString = song.coverURL?.absoluteString
        audioURLString = song.audioURL?.absoluteString
        keyword = song.keyword
        kuwoIndex = song.kuwoIndex
    }

    func toSong() -> Song {
        Song(
            id: songID,
            source: MusicSource(rawValue: sourceRaw) ?? .kuwo,
            songId: songID,
            title: title,
            artist: artist,
            album: album,
            coverURL: coverURLString.flatMap(URL.init(string:)),
            duration: nil,
            audioURL: audioURLString.flatMap(URL.init(string:)),
            qualityLabel: nil,
            lyric: nil,
            keyword: keyword,
            kuwoIndex: kuwoIndex
        )
    }
}
