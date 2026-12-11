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
