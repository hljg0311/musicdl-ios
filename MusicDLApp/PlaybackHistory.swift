import Foundation

/// Persists listening habits: play counts per artist, and the playlist.
/// The playlist holds songs the user liked and added, so they can be played
/// by streaming without downloading. Recommendations are built from the
/// most-played artists.
final class PlaybackHistory: ObservableObject {

    static let shared = PlaybackHistory()

    @Published private(set) var playlist: [SavedSong] = []

    private let playCountsKey = "musicdl.playCounts.v1"
    private let artistCountsKey = "musicdl.artistCounts.v1"
    private let playlistKey = "musicdl.playlist.v1"

    private var playCounts: [String: Int] = [:]
    private var artistCounts: [String: Int] = [:]

    private init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: playCountsKey),
           let decoded = try? JSONDecoder().decode([String: Int].self, from: data) {
            playCounts = decoded
        }
        if let data = defaults.data(forKey: artistCountsKey),
           let decoded = try? JSONDecoder().decode([String: Int].self, from: data) {
            artistCounts = decoded
        }
        if let data = defaults.data(forKey: playlistKey),
           let decoded = try? JSONDecoder().decode([SavedSong].self, from: data) {
            playlist = decoded
        }
    }

    func recordPlay(title: String, artist: String) {
        let key = "\(artist) - \(title)"
        playCounts[key, default: 0] += 1
        if !artist.isEmpty, artist != "本地音乐" {
            artistCounts[artist, default: 0] += 1
        }
        save()
    }

    func recordPlay(song: Song) {
        recordPlay(title: song.title, artist: song.artist)
    }

    /// Most-played artists, most first.
    func topArtists(limit: Int) -> [String] {
        artistCounts
            .sorted { $0.value > $1.value }
            .prefix(limit)
            .map { $0.key }
    }

    func isInPlaylist(song: Song) -> Bool {
        playlist.contains(where: { $0.songID == song.id })
    }

    @discardableResult
    func togglePlaylist(song: Song) -> Bool {
        if let index = playlist.firstIndex(where: { $0.songID == song.id }) {
            playlist.remove(at: index)
            save()
            return false
        }
        playlist.append(SavedSong(song: song))
        save()
        return true
    }

    func removeFromPlaylist(song: Song) {
        playlist.removeAll(where: { $0.songID == song.id })
        save()
    }

    private func save() {
        let defaults = UserDefaults.standard
        if let data = try? JSONEncoder().encode(playCounts) {
            defaults.set(data, forKey: playCountsKey)
        }
        if let data = try? JSONEncoder().encode(artistCounts) {
            defaults.set(data, forKey: artistCountsKey)
        }
        if let data = try? JSONEncoder().encode(playlist) {
            defaults.set(data, forKey: playlistKey)
        }
    }
}
