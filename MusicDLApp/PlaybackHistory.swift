import Foundation

/// Persists listening habits: play counts per artist, and favorited songs.
/// Recommendations are built from the most-played artists.
final class PlaybackHistory: ObservableObject {

    static let shared = PlaybackHistory()

    @Published private(set) var favorites: [FavoriteSong] = []

    private let playCountsKey = "musicdl.playCounts.v1"
    private let artistCountsKey = "musicdl.artistCounts.v1"
    private let favoritesKey = "musicdl.favorites.v1"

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
        if let data = defaults.data(forKey: favoritesKey),
           let decoded = try? JSONDecoder().decode([FavoriteSong].self, from: data) {
            favorites = decoded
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

    func isFavorite(song: Song) -> Bool {
        favorites.contains(where: { $0.songID == song.id })
    }

    @discardableResult
    func toggleFavorite(song: Song) -> Bool {
        if let index = favorites.firstIndex(where: { $0.songID == song.id }) {
            favorites.remove(at: index)
            save()
            return false
        }
        favorites.append(FavoriteSong(song: song))
        save()
        return true
    }

    private func save() {
        let defaults = UserDefaults.standard
        if let data = try? JSONEncoder().encode(playCounts) {
            defaults.set(data, forKey: playCountsKey)
        }
        if let data = try? JSONEncoder().encode(artistCounts) {
            defaults.set(data, forKey: artistCountsKey)
        }
        if let data = try? JSONEncoder().encode(favorites) {
            defaults.set(data, forKey: favoritesKey)
        }
    }
}
