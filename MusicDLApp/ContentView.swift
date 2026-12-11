import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            SearchView()
                .tabItem {
                    Label("搜歌", systemImage: "magnifyingglass")
                }
            DownloadsView()
                .tabItem {
                    Label("已下载", systemImage: "arrow.down.doc")
                }
        }
    }
}

// MARK: - Search

struct SearchView: View {

    @StateObject private var viewModel = SearchViewModel()
    @StateObject private var downloads = DownloadManager.shared
    @StateObject private var player = PlayerManager.shared

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    TextField("输入歌名，如 江南雪", text: $viewModel.keyword, onCommit: {
                        viewModel.search()
                    })
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .autocapitalization(.none)
                    .disableAutocorrection(true)

                    Button("搜索") {
                        viewModel.search()
                    }
                    .disabled(viewModel.keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding()

                if viewModel.isSearching {
                    ProgressView("正在搜歌…")
                        .padding()
                } else if let notice = viewModel.notice {
                    Text(notice)
                        .foregroundColor(.secondary)
                        .padding()
                } else if viewModel.songs.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "music.note")
                            .font(.system(size: 44))
                            .foregroundColor(.secondary)
                        Text("搜一首歌，点下载存到手机里")
                            .foregroundColor(.secondary)
                        Text("来源：酷我 / 网易云 / QQ音乐")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 60)
                }

                List(viewModel.songs) { song in
                    SongRow(
                        song: song,
                        downloadState: downloads.downloadState(for: song.id),
                        onPlay: { viewModel.play(song) },
                        onDownload: { viewModel.download(song) }
                    )
                }
                .listStyle(PlainListStyle())

                if player.currentTitle != nil {
                    MiniPlayerBar()
                }
            }
            .navigationTitle("musicdl 搜歌")
        }
    }
}

struct SongRow: View {

    let song: Song
    let downloadState: DownloadManager.DownloadItem?
    let onPlay: () -> Void
    let onDownload: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: song.coverURL) { image in
                image.resizable()
            } placeholder: {
                Color.gray.opacity(0.3)
            }
            .frame(width: 52, height: 52)
            .cornerRadius(8)

            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .lineLimit(1)
                Text(song.artist + (song.album.isEmpty ? "" : " · \(song.album)"))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(song.source.rawValue)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.blue.opacity(0.15))
                        .cornerRadius(4)
                    if let quality = song.qualityLabel {
                        Text(quality)
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.15))
                            .cornerRadius(4)
                    }
                    if let duration = song.duration, duration > 0 {
                        Text(formattedDuration(duration))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Spacer()

            downloadButton
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onPlay)
    }

    @ViewBuilder
    private var downloadButton: some View {
        switch downloadState?.state {
        case .downloading:
            ProgressView(value: downloadState?.progress ?? 0)
                .progressViewStyle(CircularProgressViewStyle())
                .frame(width: 28, height: 28)
        case .done:
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
                .font(.system(size: 24))
        case .failed:
            Button(action: onDownload) {
                Image(systemName: "exclamationmark.circle")
                    .foregroundColor(.red)
                    .font(.system(size: 24))
            }
            .buttonStyle(PlainButtonStyle())
        case .none:
            Button(action: onDownload) {
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 24))
            }
            .buttonStyle(PlainButtonStyle())
        }
    }

    private func formattedDuration(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct MiniPlayerBar: View {

    @StateObject private var player = PlayerManager.shared

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "music.note")
                .foregroundColor(.secondary)
            Text(player.currentTitle ?? "")
                .lineLimit(1)
            Spacer()
            Button(action: { player.toggle() }) {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
            }
            Button(action: { player.stop() }) {
                Image(systemName: "xmark")
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(Color(UIColor.secondarySystemBackground))
    }
}

// MARK: - Downloads

struct DownloadsView: View {

    @StateObject private var downloads = DownloadManager.shared
    @StateObject private var player = PlayerManager.shared

    var body: some View {
        NavigationView {
            Group {
                if downloads.downloadedFiles.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "arrow.down.doc")
                            .font(.system(size: 44))
                            .foregroundColor(.secondary)
                        Text("还没有下载的歌")
                            .foregroundColor(.secondary)
                        Text("下载的文件存在这里，也能在“文件”App 里找到")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 60)
                } else {
                    List {
                        ForEach(downloads.downloadedFiles) { file in
                            HStack {
                                Image(systemName: "music.note")
                                    .foregroundColor(.secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(file.fileName)
                                        .lineLimit(1)
                                    Text(ByteCountFormatter.string(fromByteCount: file.size, countStyle: .file))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName: "play.circle")
                                    .font(.system(size: 22))
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                player.play(url: file.url, title: file.fileName)
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                downloads.delete(downloads.downloadedFiles[index])
                            }
                        }
                    }
                    .listStyle(PlainListStyle())
                }
            }
            .navigationTitle("已下载")
            .onAppear {
                downloads.refreshDownloadedFiles()
            }
        }
    }
}
