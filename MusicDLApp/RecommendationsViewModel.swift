import Foundation

/// "Guess you like" recommendations built from listening habits:
/// the user's most-played artists, searched on Kuwo for more songs by them.
/// Falls back to the artists of downloaded songs when there is no play
/// history yet.
final class RecommendationsViewModel: ObservableObject {

    struct Section: Identifiable {
        let id = UUID()
        let reason: String
        var songs: [Song]
    }

    @Published var sections: [Section] = []
    @Published var isLoading = false
    @Published var notice: String?

    private var artistOffset = 0

    func load() {
        var artists = PlaybackHistory.shared.topArtists(limit: 9)
        var fromHistory = true
        if artists.isEmpty {
            fromHistory = false
            artists = downloadedArtists()
        }
        guard !artists.isEmpty else {
            sections = []
            notice = "先听几首歌，这里会按你的口味推荐"
            return
        }
        notice = nil
        isLoading = true
        if artistOffset >= artists.count { artistOffset = 0 }
        let end = min(artistOffset + 3, artists.count)
        let window = Array(artists[artistOffset..<end])
        artistOffset = end

        let group = DispatchGroup()
        var fetched: [(artist: String, songs: [Song])] = []
        let lock = NSLock()
        let downloaded = DownloadManager.shared.downloadedFiles
        for artist in window {
            group.enter()
            APIService.shared.searchKuwo(keyword: artist, limit: 6) { songs in
                let fresh = songs.filter { song in
                    !song.title.isEmpty &&
                    !downloaded.contains(where: { $0.fileName.hasPrefix(song.title) })
                }
                lock.lock()
                fetched.append((artist: artist, songs: fresh))
                lock.unlock()
                group.leave()
            }
        }
        group.notify(queue: .main) { [weak self] in
            guard let self = self else { return }
            self.isLoading = false
            var result: [Section] = []
            for entry in fetched where !entry.songs.isEmpty {
                let reason = fromHistory ? "因为你常听 \(entry.artist)" : "来自你下载的 \(entry.artist)"
                result.append(Section(reason: reason, songs: entry.songs))
            }
            // Keep sections in the same order as the artist window.
            result.sort { a, b in
                let ai = window.firstIndex(where: { a.reason.contains($0) }) ?? 0
                let bi = window.firstIndex(where: { b.reason.contains($0) }) ?? 0
                return ai < bi
            }
            self.sections = result
            if result.isEmpty {
                self.notice = "这次没找到新的推荐，换一批试试"
            }
        }
    }

    func refresh() {
        load()
    }

    func play(_ song: Song) {
        PlayerManager.shared.play(song: song)
    }

    func download(_ song: Song) {
        DownloadManager.shared.download(song)
    }

    private func downloadedArtists() -> [String] {
        var seen: [String] = []
        for file in DownloadManager.shared.downloadedFiles {
            let artist = file.artist
            if artist != "本地音乐", !seen.contains(artist) {
                seen.append(artist)
            }
        }
        return seen
    }
}
