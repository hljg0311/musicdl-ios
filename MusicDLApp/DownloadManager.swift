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

    @Published private(set) var currentTitle: String?
    @Published private(set) var isPlaying = false

    private var player: AVPlayer?
    private var currentURL: URL?

    private init() {}

    func play(song: Song) {
        if song.audioURL == nil, song.source == .kuwo {
            APIService.shared.fetchKuwoDetail(song: song) { [weak self] resolved in
                guard let url = resolved.audioURL else { return }
                DispatchQueue.main.async {
                    self?.play(url: url, title: "\(resolved.title) - \(resolved.artist)")
                }
            }
            return
        }
        guard let url = song.audioURL else { return }
        play(url: url, title: "\(song.title) - \(song.artist)")
    }

    func play(url: URL, title: String) {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // Playback can still work without the session change.
        }
        if currentURL == url {
            toggle()
            return
        }
        currentURL = url
        currentTitle = title
        player = AVPlayer(url: url)
        player?.play()
        isPlaying = true
        NotificationCenter.default.removeObserver(self)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(itemDidFinish),
            name: .AVPlayerItemDidPlayToEndTime,
            object: player?.currentItem
        )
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
        player?.pause()
        player = nil
        currentURL = nil
        currentTitle = nil
        isPlaying = false
    }

    @objc private func itemDidFinish() {
        isPlaying = false
    }
}
