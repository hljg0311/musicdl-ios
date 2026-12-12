import Foundation
import AVFoundation

// MARK: - Downloads

final class DownloadManager: NSObject, ObservableObject {

    static let shared = DownloadManager()

    struct DownloadItem: Identifiable {
        enum State {
            case downloading
            case done
            case failed
        }

        let id: String
        let song: Song
        var progress: Double
        var state: State
    }

    struct DownloadedFile: Identifiable {
        let id = UUID()
        let fileName: String
        let url: URL
        let size: Int64

        /// File names are saved as "title - artist.ext".
        var title: String {
            let base = (fileName as NSString).deletingPathExtension
            if let range = base.range(of: " - ", options: .backwards) {
                return String(base[..<range.lowerBound])
            }
            return base
        }

        var artist: String {
            let base = (fileName as NSString).deletingPathExtension
            if let range = base.range(of: " - ", options: .backwards) {
                return String(base[range.upperBound...])
            }
            return "本地音乐"
        }
    }

    @Published private(set) var downloads: [DownloadItem] = []
    @Published private(set) var downloadedFiles: [DownloadedFile] = []

    static var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var session: URLSession!
    private var taskSongIDs: [Int: String] = [:]
    private var destinations: [String: URL] = [:]

    private override init() {
        super.init()
        let config = URLSessionConfiguration.default
        session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        refreshDownloadedFiles()
    }

    func downloadState(for songID: String) -> DownloadItem? {
        downloads.first(where: { $0.id == songID })
    }

    func download(_ song: Song) {
        if downloads.contains(where: { $0.id == song.id && $0.state == .downloading }) {
            return
        }
        if song.audioURL == nil {
            if song.source == .kuwo {
                APIService.shared.fetchKuwoDetail(song: song) { [weak self] resolved in
                    guard resolved.audioURL != nil else {
                        self?.markFailed(song)
                        return
                    }
                    self?.startDownload(resolved)
                }
            } else {
                markFailed(song)
            }
            return
        }
        startDownload(song)
    }

    private func startDownload(_ song: Song) {
        guard let url = song.audioURL else { return }
        let ext = url.pathExtension.isEmpty ? "mp3" : url.pathExtension
        let base = "\(song.title) - \(song.artist)"
        var fileName = sanitizedFileName(base) + "." + ext
        var destination = Self.documentsURL.appendingPathComponent(fileName)
        var counter = 2
        while FileManager.default.fileExists(atPath: destination.path) {
            fileName = sanitizedFileName(base) + " (\(counter))." + ext
            destination = Self.documentsURL.appendingPathComponent(fileName)
            counter += 1
        }
        destinations[song.id] = destination
        let task = session.downloadTask(with: url)
        taskSongIDs[task.taskIdentifier] = song.id
        DispatchQueue.main.async {
            self.downloads.removeAll(where: { $0.id == song.id })
            self.downloads.append(DownloadItem(id: song.id, song: song, progress: 0, state: .downloading))
        }
        task.resume()
    }

    private func markFailed(_ song: Song) {
        DispatchQueue.main.async {
            self.downloads.removeAll(where: { $0.id == song.id })
            self.downloads.append(DownloadItem(id: song.id, song: song, progress: 0, state: .failed))
        }
    }

    func refreshDownloadedFiles() {
        let audioExtensions: Set<String> = ["mp3", "flac", "ogg", "aac", "m4a", "wav"]
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: Self.documentsURL,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        var files: [DownloadedFile] = []
        for url in urls where audioExtensions.contains(url.pathExtension.lowercased()) {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey])
            files.append(DownloadedFile(
                fileName: url.lastPathComponent,
                url: url,
                size: Int64(values?.fileSize ?? 0)
            ))
        }
        files.sort { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
        DispatchQueue.main.async {
            self.downloadedFiles = files
        }
    }

    func delete(_ file: DownloadedFile) {
        try? FileManager.default.removeItem(at: file.url)
        refreshDownloadedFiles()
    }

    private func sanitizedFileName(_ name: String) -> String {
        let illegal = CharacterSet(charactersIn: "/\\:*?\"<>|")
        var cleaned = name.components(separatedBy: illegal).joined(separator: "-")
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.count > 120 {
            cleaned = String(cleaned.prefix(120))
        }
        return cleaned.isEmpty ? "song" : cleaned
    }
}

extension DownloadManager: URLSessionDownloadDelegate {

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0,
              let songID = taskSongIDs[downloadTask.taskIdentifier] else {
            return
        }
        let progress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        DispatchQueue.main.async {
            if let index = self.downloads.firstIndex(where: { $0.id == songID }) {
                self.downloads[index].progress = progress
            }
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let songID = taskSongIDs[downloadTask.taskIdentifier],
              let destination = destinations[songID] else {
            return
        }
        do {
            try FileManager.default.moveItem(at: location, to: destination)
            DispatchQueue.main.async {
                if let index = self.downloads.firstIndex(where: { $0.id == songID }) {
                    self.downloads[index].progress = 1
                    self.downloads[index].state = .done
                }
                self.refreshDownloadedFiles()
            }
        } catch {
            DispatchQueue.main.async {
                if let index = self.downloads.firstIndex(where: { $0.id == songID }) {
                    self.downloads[index].state = .failed
                }
            }
        }
        taskSongIDs.removeValue(forKey: downloadTask.taskIdentifier)
        destinations.removeValue(forKey: songID)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error = error,
              let songID = taskSongIDs[task.taskIdentifier] else {
            return
        }
        DispatchQueue.main.async {
            if let index = self.downloads.firstIndex(where: { $0.id == songID }) {
                self.downloads[index].state = .failed
            }
        }
        taskSongIDs.removeValue(forKey: task.taskIdentifier)
        destinations.removeValue(forKey: songID)
    }
}

// MARK: - Playback

final class PlayerManager: ObservableObject {

    static let shared = PlayerManager()

    @Published private(set) var queue: [QueueItem] = []
    @Published private(set) var currentIndex: Int? = nil
    @Published private(set) var playMode: PlayMode = .sequence
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published var showDetail = false

    var currentItem: QueueItem? {
        guard let index = currentIndex, queue.indices.contains(index) else { return nil }
        return queue[index]
    }

    var currentTitle: String? { currentItem?.title }

    private var player: AVPlayer?
    private var timeObserver: Any?

    private init() {}

    // MARK: - Starting playback

    func play(song: Song) {
        if song.audioURL == nil, song.source == .kuwo {
            APIService.shared.fetchKuwoDetail(song: song) { [weak self] resolved in
                guard let url = resolved.audioURL else { return }
                DispatchQueue.main.async {
                    self?.playQueue([QueueItem.from(song: resolved, audioURL: url)], startingAt: 0)
                }
            }
            return
        }
        guard let url = song.audioURL else { return }
        playQueue([QueueItem.from(song: song, audioURL: url)], startingAt: 0)
    }

    func playLocalFiles(_ files: [DownloadManager.DownloadedFile], startingAt file: DownloadManager.DownloadedFile) {
        let items = files.map { QueueItem.from(file: $0) }
        guard let index = items.firstIndex(where: { $0.audioURL == file.url }) else { return }
        playQueue(items, startingAt: index)
    }

    func playShuffledFiles(_ files: [DownloadManager.DownloadedFile]) {
        guard !files.isEmpty else { return }
        playMode = .shuffle
        playQueue(files.map { QueueItem.from(file: $0) }.shuffled(), startingAt: 0)
    }

    /// Shuffles the whole playlist: downloaded files plus songs the user
    /// added to the playlist (streamed, never downloaded). Streamed songs
    /// have their audio URLs resolved first; ones that fail to resolve
    /// are skipped.
    func playShuffledPlaylist(files: [DownloadManager.DownloadedFile], savedSongs: [SavedSong]) {
        var items = files.map { QueueItem.from(file: $0) }
        let songs = savedSongs.map { $0.toSong() }
        guard !songs.isEmpty else {
            guard !items.isEmpty else { return }
            playMode = .shuffle
            playQueue(items.shuffled(), startingAt: 0)
            return
        }
        let group = DispatchGroup()
        let lock = NSLock()
        for song in songs {
            group.enter()
            resolveAudioURL(for: song) { url in
                if let url = url {
                    lock.lock()
                    items.append(QueueItem.from(song: song, audioURL: url))
                    lock.unlock()
                }
                group.leave()
            }
        }
        group.notify(queue: .main) { [weak self] in
            guard let self = self, !items.isEmpty else { return }
            self.playMode = .shuffle
            self.playQueue(items.shuffled(), startingAt: 0)
        }
    }

    private func resolveAudioURL(for song: Song, completion: @escaping (URL?) -> Void) {
        if let url = song.audioURL {
            completion(url)
            return
        }
        if song.source == .kuwo {
            APIService.shared.fetchKuwoDetail(song: song) { resolved in
                completion(resolved.audioURL)
            }
            return
        }
        completion(nil)
    }

    func playQueue(_ items: [QueueItem], startingAt index: Int) {
        guard items.indices.contains(index) else { return }
        queue = items
        startItem(at: index)
    }

    // MARK: - Controls

    func next() {
        guard let index = currentIndex, !queue.isEmpty else { return }
        if playMode == .shuffle {
            startItem(at: randomIndex(excluding: index))
        } else if index + 1 < queue.count {
            startItem(at: index + 1)
        }
    }

    func previous() {
        guard let index = currentIndex, !queue.isEmpty else { return }
        if playMode == .shuffle {
            startItem(at: randomIndex(excluding: index))
        } else if index > 0 {
            startItem(at: index - 1)
        } else {
            seek(to: 0)
        }
    }

    func toggle() {
        guard let player = player else { return }
        if player.rate == 0 {
            player.play()
            isPlaying = true
        } else {
            player.pause()
            isPlaying = false
        }
    }

    func stop() {
        if let token = timeObserver {
            player?.removeTimeObserver(token)
            timeObserver = nil
        }
        player?.pause()
        player = nil
        currentIndex = nil
        currentTime = 0
        duration = 0
        isPlaying = false
    }

    func cycleMode() {
        playMode = playMode.next()
    }

    func setMode(_ mode: PlayMode) {
        playMode = mode
    }

    func seek(to seconds: Double) {
        guard let player = player else { return }
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
        currentTime = seconds
    }

    // MARK: - Internals

    private func randomIndex(excluding index: Int) -> Int {
        guard queue.count > 1 else { return index }
        var next = Int.random(in: 0..<queue.count)
        while next == index {
            next = Int.random(in: 0..<queue.count)
        }
        return next
    }

    private func startItem(at index: Int) {
        guard queue.indices.contains(index) else { return }
        let item = queue[index]
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // Playback can still work without the session change.
        }
        if let token = timeObserver {
            player?.removeTimeObserver(token)
            timeObserver = nil
        }
        currentIndex = index
        currentTime = 0
        duration = 0
        player = AVPlayer(url: item.audioURL)
        timeObserver = player?.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard let self = self else { return }
            self.currentTime = time.seconds
            if let total = self.player?.currentItem?.duration.seconds, total.isFinite {
                self.duration = total
            }
        }
        NotificationCenter.default.removeObserver(self)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(itemDidFinish),
            name: .AVPlayerItemDidPlayToEndTime,
            object: player?.currentItem
        )
        PlaybackHistory.shared.recordPlay(title: item.title, artist: item.artist)
        player?.play()
        isPlaying = true
    }

    @objc private func itemDidFinish() {
        guard let index = currentIndex else { return }
        switch playMode {
        case .repeatOne:
            seek(to: 0)
            player?.play()
            isPlaying = true
        case .shuffle:
            startItem(at: randomIndex(excluding: index))
        case .sequence:
            if index + 1 < queue.count {
                startItem(at: index + 1)
            } else {
                isPlaying = false
            }
        }
    }
}
