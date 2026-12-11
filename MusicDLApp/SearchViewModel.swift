import Foundation

final class SearchViewModel: ObservableObject {

    @Published var keyword = ""
    @Published var songs: [Song] = []
    @Published var isSearching = false
    @Published var notice: String?

    func search() {
        let keyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty, !isSearching else { return }
        isSearching = true
        songs = []
        notice = nil
        APIService.shared.searchAll(keyword: keyword) { [weak self] results in
            self?.isSearching = false
            self?.songs = results
            if results.isEmpty {
                self?.notice = "没搜到，换个词试试"
            }
        }
    }

    func play(_ song: Song) {
        PlayerManager.shared.play(song: song)
    }

    func download(_ song: Song) {
        DownloadManager.shared.download(song)
    }
}
