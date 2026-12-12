import SwiftUI

// MARK: - Theme (MusicSquare web style: dark navy, glass panels, Pikachu yellow)

enum Theme {
    static let background = Color(red: 2 / 255, green: 3 / 255, blue: 10 / 255)
    static let accent = Color(red: 245 / 255, green: 200 / 255, blue: 76 / 255)
    static let accentStrong = Color(red: 255 / 255, green: 221 / 255, blue: 85 / 255)
    static let pink = Color(red: 255 / 255, green: 123 / 255, blue: 176 / 255)
    static let blue = Color(red: 74 / 255, green: 200 / 255, blue: 255 / 255)
    static let textMain = Color(red: 245 / 255, green: 246 / 255, blue: 255 / 255)
    static let textSub = Color(red: 161 / 255, green: 166 / 255, blue: 208 / 255)
    static let panel = Color.white.opacity(0.06)
    static let border = Color.white.opacity(0.12)

    static func sourceColor(_ source: MusicSource) -> Color {
        switch source {
        case .kuwo: return Color(red: 186 / 255, green: 104 / 255, blue: 200 / 255)
        case .netease: return Color(red: 255 / 255, green: 107 / 255, blue: 107 / 255)
        case .tencent: return Color(red: 77 / 255, green: 208 / 255, blue: 225 / 255)
        }
    }
}

struct GlassPanel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Theme.panel)
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.border, lineWidth: 1))
            .cornerRadius(18)
    }
}

extension View {
    func glassPanel() -> some View {
        modifier(GlassPanel())
    }
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.background
            Circle()
                .fill(Color(red: 27 / 255, green: 35 / 255, blue: 64 / 255).opacity(0.8))
                .frame(width: 320, height: 320)
                .offset(x: -140, y: -320)
                .blur(radius: 60)
            Circle()
                .fill(Color(red: 33 / 255, green: 26 / 255, blue: 56 / 255).opacity(0.8))
                .frame(width: 300, height: 300)
                .offset(x: 150, y: 340)
                .blur(radius: 60)
        }
    }
}

private func sectionHeader(_ text: String) -> some View {
    HStack(spacing: 6) {
        Circle().fill(Theme.accent).frame(width: 8, height: 8)
        Text(text).font(.subheadline).foregroundColor(Theme.textMain)
    }
    .padding(.vertical, 4)
}

private func formattedTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    return String(format: "%d:%02d", total / 60, total % 60)
}

struct LyricLine: Identifiable {
    let id = UUID()
    let time: TimeInterval
    let text: String
}

/// Parses LRC lyrics ("[mm:ss.xx]text" per line) into timed lines.
func parseLyrics(_ raw: String?) -> [LyricLine] {
    guard let raw = raw, !raw.isEmpty else { return [] }
    var lines: [LyricLine] = []
    for rawLine in raw.components(separatedBy: .newlines) {
        let line = rawLine.trimmingCharacters(in: .whitespaces)
        guard line.hasPrefix("["),
              let close = line.firstIndex(of: "]") else { continue }
        let tag = String(line[line.index(after: line.startIndex)..<close])
        let text = String(line[line.index(after: close)...]).trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { continue }
        let parts = tag.split(separator: ":")
        guard parts.count == 2,
              let minutes = Double(parts[0]),
              let seconds = Double(parts[1]) else { continue }
        lines.append(LyricLine(time: minutes * 60 + seconds, text: text))
    }
    return lines.sorted { $0.time < $1.time }
}

// MARK: - Root

struct ContentView: View {

    @StateObject private var player = PlayerManager.shared

    init() {
        UITableView.appearance().backgroundColor = .clear
        UITableView.appearance().separatorStyle = .none
    }

    var body: some View {
        TabView {
            SearchView()
                .tabItem {
                    Label("搜歌", systemImage: "magnifyingglass")
                }
            PlaylistView()
                .tabItem {
                    Label("歌单", systemImage: "music.note.list")
                }
            RecommendationsView()
                .tabItem {
                    Label("推荐", systemImage: "sparkles")
                }
        }
        .accentColor(Theme.accent)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $player.showDetail) {
            NowPlayingView()
        }
    }
}

// MARK: - Search

struct SearchView: View {

    @StateObject private var viewModel = SearchViewModel()
    @StateObject private var downloads = DownloadManager.shared
    @StateObject private var player = PlayerManager.shared
    @State private var selectedSources: Set<MusicSource> = [.kuwo, .netease, .tencent]

    private var filteredSongs: [Song] {
        viewModel.songs.filter { selectedSources.contains($0.source) }
    }

    var body: some View {
        NavigationView {
            ZStack {
                AppBackground()
                VStack(spacing: 0) {
                    searchBar
                    sourceChips
                    content
                    if player.currentItem != nil {
                        MiniPlayerBar()
                    }
                }
            }
            .navigationTitle("musicdl 搜歌")
        }
        .navigationViewStyle(.stackNavigationViewStyle())
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(Theme.textSub)
                TextField("输入歌名，如 江南雪", text: $viewModel.keyword, onCommit: {
                    viewModel.search()
                })
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .foregroundColor(Theme.textMain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassPanel()

            Button("搜索") {
                viewModel.search()
            }
            .font(.headline)
            .foregroundColor(.black)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Theme.accent)
            .cornerRadius(999)
            .disabled(viewModel.keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(viewModel.keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }

    private var sourceChips: some View {
        HStack(spacing: 8) {
            ForEach([MusicSource.kuwo, .netease, .tencent], id: \.self) { source in
                Button(action: {
                    if selectedSources.contains(source) {
                        selectedSources.remove(source)
                    } else {
                        selectedSources.insert(source)
                    }
                }) {
                    HStack(spacing: 6) {
                        Circle().fill(Theme.sourceColor(source)).frame(width: 8, height: 8)
                        Text(source.rawValue).font(.caption)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(selectedSources.contains(source) ? Color.white.opacity(0.12) : Color.white.opacity(0.04))
                    .foregroundColor(selectedSources.contains(source) ? Theme.textMain : Theme.textSub)
                    .cornerRadius(999)
                    .overlay(RoundedRectangle(cornerRadius: 999).stroke(Theme.border, lineWidth: 1))
                }
                .buttonStyle(PlainButtonStyle())
            }
            Spacer()
            Text("支持酷我 / 网易云 / QQ")
                .font(.caption2)
                .foregroundColor(Theme.textSub)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isSearching {
            ProgressView("正在搜歌…")
                .padding(.top, 40)
        } else if let notice = viewModel.notice {
            Text(notice)
                .foregroundColor(Theme.textSub)
                .padding(.top, 40)
        } else if viewModel.songs.isEmpty {
            VStack(spacing: 14) {
                ZStack {
                    Circle().fill(Color.black).frame(width: 120, height: 120)
                    Circle().stroke(Color.white.opacity(0.25), lineWidth: 1).frame(width: 110, height: 110)
                    Circle().stroke(Color.white.opacity(0.15), lineWidth: 1).frame(width: 84, height: 84)
                    Circle().fill(Theme.accent).frame(width: 34, height: 34)
                    Circle().fill(Color.black).frame(width: 10, height: 10)
                }
                Text("搜一首歌，点下载存到手机里")
                    .foregroundColor(Theme.textSub)
                Text("来源：酷我 / 网易云 / QQ音乐")
                    .font(.caption)
                    .foregroundColor(Theme.textSub)
            }
            .padding(.top, 60)
        } else if filteredSongs.isEmpty {
            Text("这个来源下没有结果，点一下上面的来源试试")
                .foregroundColor(Theme.textSub)
                .padding(.top, 40)
        } else {
            List(filteredSongs) { song in
                SongRow(
                    song: song,
                    downloadState: downloads.downloadState(for: song.id),
                    onPlay: { viewModel.play(song); player.showDetail = true },
                    onDownload: { viewModel.download(song) }
                )
            }
            .listStyle(.plain)
        }
    }
}

struct SongRow: View {

    let song: Song
    let downloadState: DownloadManager.DownloadItem?
    let onPlay: () -> Void
    let onDownload: () -> Void

    @ObservedObject private var history = PlaybackHistory.shared

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: song.coverURL) { image in
                image.resizable()
            } placeholder: {
                Color.gray.opacity(0.3)
            }
            .frame(width: 52, height: 52)
            .cornerRadius(10)

            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .lineLimit(1)
                    .foregroundColor(Theme.textMain)
                Text(song.artist + (song.album.isEmpty ? "" : " · \(song.album)"))
                    .font(.caption)
                    .foregroundColor(Theme.textSub)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Circle().fill(Theme.sourceColor(song.source)).frame(width: 7, height: 7)
                        Text(song.source.rawValue)
                    }
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Theme.sourceColor(song.source).opacity(0.15))
                    .cornerRadius(4)
                    .foregroundColor(Theme.textMain)
                    if let quality = song.qualityLabel {
                        Text(quality)
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.accent.opacity(0.15))
                            .cornerRadius(4)
                            .foregroundColor(Theme.accent)
                    }
                    if let duration = song.duration, duration > 0 {
                        Text(formattedTime(duration))
                            .font(.caption2)
                            .foregroundColor(Theme.textSub)
                    }
                }
            }

            Spacer()

            Button(action: { history.togglePlaylist(song: song) }) {
                Image(systemName: history.isInPlaylist(song: song) ? "checkmark.circle.fill" : "plus.circle")
                    .foregroundColor(history.isInPlaylist(song: song) ? Theme.accent : Theme.textSub)
                    .font(.system(size: 22))
            }
            .buttonStyle(PlainButtonStyle())

            downloadButton
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 12)
        .glassPanel()
        .contentShape(Rectangle())
        .onTapGesture(perform: onPlay)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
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
                    .foregroundColor(Theme.accent)
                    .font(.system(size: 24))
            }
            .buttonStyle(PlainButtonStyle())
        }
    }
}

// MARK: - Mini player + Now playing

struct MiniPlayerBar: View {

    @StateObject private var player = PlayerManager.shared

    var body: some View {
        if let item = player.currentItem {
            HStack(spacing: 12) {
                AsyncImage(url: item.coverURL) { image in
                    image.resizable()
                } placeholder: {
                    Color.gray.opacity(0.3)
                }
                .frame(width: 40, height: 40)
                .cornerRadius(8)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .lineLimit(1)
                        .foregroundColor(Theme.textMain)
                        .font(.subheadline)
                    Text(item.artist)
                        .lineLimit(1)
                        .foregroundColor(Theme.textSub)
                        .font(.caption)
                }

                Spacer()

                Button(action: { player.toggle() }) {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .foregroundColor(Theme.accent)
                        .font(.system(size: 20))
                }
                .buttonStyle(PlainButtonStyle())

                Button(action: { player.next() }) {
                    Image(systemName: "forward.fill")
                        .foregroundColor(Theme.textMain)
                        .font(.system(size: 18))
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassPanel()
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            .contentShape(Rectangle())
            .onTapGesture { player.showDetail = true }
        }
    }
}

struct NowPlayingView: View {

    @StateObject private var player = PlayerManager.shared
    @ObservedObject private var history = PlaybackHistory.shared

    @State private var showMoreByArtist = false
    @State private var moreSongs: [Song] = []
    @State private var moreLoading = false

    private var lyricLines: [LyricLine] {
        parseLyrics(player.currentItem?.lyric)
    }

    private var currentLyricIndex: Int {
        let time = player.currentTime
        var index = -1
        for (i, line) in lyricLines.enumerated() where time >= line.time {
            index = i
        }
        return index
    }

    private var dismissButton: some View {
        HStack {
            Spacer()
            Button(action: { player.showDetail = false }) {
                Image(systemName: "chevron.down")
                    .foregroundColor(Theme.textSub)
                    .font(.system(size: 20))
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.horizontal, 20)
    }

    private var artistRow: some View {
        Button(action: toggleMoreByArtist) {
            HStack(spacing: 6) {
                Image(systemName: "person.crop.circle")
                Text(player.currentItem?.artist ?? "")
                Text(showMoreByArtist ? "收起" : "更多作品")
                Image(systemName: showMoreByArtist ? "chevron.up" : "chevron.down")
            }
            .font(.subheadline)
            .foregroundColor(Theme.accent)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.06))
            .cornerRadius(999)
            .overlay(RoundedRectangle(cornerRadius: 999).stroke(Theme.border, lineWidth: 1))
        }
        .buttonStyle(PlainButtonStyle())
        .disabled((player.currentItem?.artist ?? "").isEmpty)
    }

    private func toggleMoreByArtist() {
        guard let artist = player.currentItem?.artist, !artist.isEmpty else { return }
        if showMoreByArtist {
            showMoreByArtist = false
            return
        }
        showMoreByArtist = true
        moreLoading = true
        APIService.shared.searchKuwo(keyword: artist, limit: 8) { songs in
            DispatchQueue.main.async {
                self.moreLoading = false
                self.moreSongs = songs.filter { $0.id != self.player.currentItem?.id }
            }
        }
    }

    private var lyricsSection: some View {
        VStack(spacing: 10) {
            if lyricLines.isEmpty {
                if let raw = player.currentItem?.lyric,
                   !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(raw)
                        .font(.subheadline)
                        .foregroundColor(Theme.textSub)
                        .multilineTextAlignment(.center)
                        .lineSpacing(8)
                } else {
                    Text("暂无歌词")
                        .foregroundColor(Theme.textSub)
                        .padding(.vertical, 24)
                }
            } else {
                ForEach(Array(lyricLines.enumerated()), id: \.element.id) { index, line in
                    Text(line.text)
                        .font(index == currentLyricIndex ? .headline : .subheadline)
                        .foregroundColor(index == currentLyricIndex ? Theme.accent : Theme.textSub)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .id(line.id)
                        .padding(.vertical, 2)
                }
            }
        }
        .padding(.horizontal, 28)
    }

    private var moreByArtistSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(player.currentItem?.artist ?? "") 的更多作品")
                .font(.headline)
                .foregroundColor(Theme.textMain)
            if moreLoading {
                ProgressView()
                    .padding(.vertical, 12)
            } else if moreSongs.isEmpty {
                Text("没有找到更多作品")
                    .font(.caption)
                    .foregroundColor(Theme.textSub)
            } else {
                ForEach(moreSongs) { song in
                    Button(action: {
                        PlayerManager.shared.play(song: song)
                    }) {
                        HStack(spacing: 10) {
                            AsyncImage(url: song.coverURL) { image in
                                image.resizable()
                            } placeholder: {
                                Color.gray.opacity(0.3)
                            }
                            .frame(width: 40, height: 40)
                            .cornerRadius(8)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title)
                                    .lineLimit(1)
                                    .foregroundColor(Theme.textMain)
                                    .font(.subheadline)
                                Text(song.artist)
                                    .lineLimit(1)
                                    .foregroundColor(Theme.textSub)
                                    .font(.caption)
                            }
                            Spacer()
                            Image(systemName: "play.circle")
                                .foregroundColor(Theme.textSub)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
        .padding(.horizontal, 24)
    }

    private var bottomControls: some View {
        VStack(spacing: 14) {
            Divider().background(Theme.border)
            progressSection
            controls
            modeAndFavorite
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 20)
    }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 20) {
                            dismissButton
                            vinylDisc
                            trackInfo
                            artistRow
                            lyricsSection
                            if showMoreByArtist {
                                moreByArtistSection
                            }
                        }
                        .padding(.vertical, 16)
                    }
                    .onChange(of: currentLyricIndex) { index in
                        guard index >= 0, index < lyricLines.count else { return }
                        withAnimation(.easeInOut(duration: 0.4)) {
                            proxy.scrollTo(lyricLines[index].id, anchor: .center)
                        }
                    }
                }
                bottomControls
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: player.currentItem?.id) { _ in
            showMoreByArtist = false
            moreSongs = []
        }
    }

    private var vinylDisc: some View {
        ZStack {
            Circle().fill(Color.black)
                .frame(width: 260, height: 260)
                .shadow(color: .black.opacity(0.6), radius: 20, x: 0, y: 10)
            Circle().stroke(Color.white.opacity(0.2), lineWidth: 1).frame(width: 240, height: 240)
            Circle().stroke(Color.white.opacity(0.12), lineWidth: 1).frame(width: 200, height: 200)
            Circle().stroke(Color.white.opacity(0.08), lineWidth: 1).frame(width: 160, height: 160)
            if let coverURL = player.currentItem?.coverURL {
                AsyncImage(url: coverURL) { image in
                    image.resizable()
                } placeholder: {
                    Color.gray.opacity(0.3)
                }
                .frame(width: 120, height: 120)
                .clipShape(Circle())
            } else {
                Circle().fill(Theme.accent)
                    .frame(width: 120, height: 120)
                    .overlay(
                        Image(systemName: "music.note")
                            .foregroundColor(.black)
                            .font(.system(size: 40))
                    )
            }
            Circle().fill(Theme.background).frame(width: 22, height: 22)
        }
        .rotationEffect(.degrees(player.isPlaying ? 360 : 0))
        .animation(
            player.isPlaying ? Animation.linear(duration: 18).repeatForever(autoreverses: false) : .default,
            value: player.isPlaying
        )
    }

    private var trackInfo: some View {
        VStack(spacing: 6) {
            Text(player.currentItem?.title ?? "")
                .font(.title2)
                .bold()
                .foregroundColor(Theme.textMain)
                .lineLimit(1)
            if let label = player.currentItem?.sourceLabel {
                Text(label)
                    .font(.caption2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(999)
                    .foregroundColor(Theme.textSub)
            }
        }
        .padding(.horizontal, 24)
    }

    private var progressSection: some View {
        VStack(spacing: 6) {
            Slider(
                value: Binding(get: { player.currentTime }, set: { player.seek(to: $0) }),
                in: 0...(player.duration > 0 ? player.duration : 1)
            )
            .accentColor(Theme.accent)
            HStack {
                Text(formattedTime(player.currentTime))
                    .font(.caption)
                    .foregroundColor(Theme.textSub)
                Spacer()
                Text(formattedTime(player.duration))
                    .font(.caption)
                    .foregroundColor(Theme.textSub)
            }
        }
        .padding(.horizontal, 28)
    }

    private var controls: some View {
        HStack(spacing: 48) {
            Button(action: { player.previous() }) {
                Image(systemName: "backward.fill")
                    .font(.system(size: 28))
                    .foregroundColor(Theme.textMain)
            }
            .buttonStyle(PlainButtonStyle())

            Button(action: { player.toggle() }) {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 30))
                    .foregroundColor(.black)
                    .frame(width: 72, height: 72)
                    .background(Theme.accent)
                    .clipShape(Circle())
                    .shadow(color: Theme.accent.opacity(0.4), radius: 12, x: 0, y: 4)
            }
            .buttonStyle(PlainButtonStyle())

            Button(action: { player.next() }) {
                Image(systemName: "forward.fill")
                    .font(.system(size: 28))
                    .foregroundColor(Theme.textMain)
            }
            .buttonStyle(PlainButtonStyle())
        }
    }

    private var modeAndFavorite: some View {
        HStack(spacing: 36) {
            Button(action: { player.cycleMode() }) {
                VStack(spacing: 4) {
                    Image(systemName: player.playMode.systemImage)
                        .font(.system(size: 20))
                    Text(player.playMode.label)
                        .font(.caption2)
                }
                .foregroundColor(Theme.accent)
            }
            .buttonStyle(PlainButtonStyle())

            if let song = player.currentItem?.song {
                Button(action: { history.togglePlaylist(song: song) }) {
                    VStack(spacing: 4) {
                        Image(systemName: history.isInPlaylist(song: song) ? "checkmark.circle.fill" : "plus.circle")
                            .font(.system(size: 20))
                        Text(history.isInPlaylist(song: song) ? "已在歌单" : "加入歌单")
                            .font(.caption2)
                    }
                    .foregroundColor(history.isInPlaylist(song: song) ? Theme.accent : Theme.textSub)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }
}

// MARK: - Playlist

struct PlaylistView: View {

    @StateObject private var downloads = DownloadManager.shared
    @StateObject private var player = PlayerManager.shared
    @ObservedObject private var history = PlaybackHistory.shared

    var body: some View {
        NavigationView {
            ZStack {
                AppBackground()
                VStack(spacing: 0) {
                    if downloads.downloadedFiles.isEmpty && history.playlist.isEmpty {
                        emptyState
                    } else {
                        playlistControls
                        List {
                            if !history.playlist.isEmpty {
                                Section(header: sectionHeader("歌单")) {
                                    ForEach(history.playlist) { saved in
                                        SavedSongRow(song: saved)
                                    }
                                }
                            }
                            Section(header: sectionHeader("已下载 · \(downloads.downloadedFiles.count) 首")) {
                                ForEach(downloads.downloadedFiles) { file in
                                    PlaylistRow(
                                        file: file,
                                        isCurrent: player.currentItem?.audioURL == file.url
                                    )
                                }
                                .onDelete(perform: deleteFiles)
                            }
                        }
                        .listStyle(.plain)
                    }
                    if player.currentItem != nil {
                        MiniPlayerBar()
                    }
                }
            }
            .navigationTitle("我的歌单")
        }
        .navigationViewStyle(.stackNavigationViewStyle())
        .onAppear {
            downloads.refreshDownloadedFiles()
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "music.note.list")
                .font(.system(size: 44))
                .foregroundColor(Theme.textSub)
            Text("歌单还是空的")
                .foregroundColor(Theme.textSub)
            Text("去搜歌下载几首，这里就是你的歌单")
                .font(.caption)
                .foregroundColor(Theme.textSub)
        }
        .padding(.top, 80)
    }

    private var playlistControls: some View {
        VStack(spacing: 12) {
            Button(action: { player.playShuffledPlaylist(files: downloads.downloadedFiles, savedSongs: history.playlist) }) {
                HStack {
                    Image(systemName: "shuffle")
                    Text("随机播放")
                }
                .font(.headline)
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Theme.accent)
                .cornerRadius(999)
            }
            .buttonStyle(PlainButtonStyle())
            .disabled(downloads.downloadedFiles.isEmpty && history.playlist.isEmpty)
            .opacity(downloads.downloadedFiles.isEmpty && history.playlist.isEmpty ? 0.5 : 1)

            HStack(spacing: 8) {
                ForEach(PlayMode.allCases, id: \.self) { mode in
                    Button(action: { player.setMode(mode) }) {
                        HStack(spacing: 4) {
                            Image(systemName: mode.systemImage)
                            Text(mode.label)
                        }
                        .font(.caption)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(player.playMode == mode ? Theme.blue.opacity(0.25) : Color.white.opacity(0.05))
                        .foregroundColor(player.playMode == mode ? Theme.textMain : Theme.textSub)
                        .cornerRadius(999)
                        .overlay(RoundedRectangle(cornerRadius: 999).stroke(Theme.border, lineWidth: 1))
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func deleteFiles(at offsets: IndexSet) {
        for index in offsets {
            downloads.delete(downloads.downloadedFiles[index])
        }
    }
}

struct PlaylistRow: View {

    let file: DownloadManager.DownloadedFile
    let isCurrent: Bool

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Theme.panel)
                Image(systemName: "music.note")
                    .foregroundColor(isCurrent ? Theme.accent : Theme.textSub)
            }
            .frame(width: 52, height: 52)

            VStack(alignment: .leading, spacing: 4) {
                Text(file.title)
                    .lineLimit(1)
                    .foregroundColor(isCurrent ? Theme.accent : Theme.textMain)
                Text(file.artist + " · " + ByteCountFormatter.string(fromByteCount: file.size, countStyle: .file))
                    .font(.caption)
                    .foregroundColor(Theme.textSub)
                    .lineLimit(1)
            }

            Spacer()

            if isCurrent {
                Image(systemName: "waveform")
                    .foregroundColor(Theme.accent)
            } else {
                Image(systemName: "play.circle")
                    .foregroundColor(Theme.textSub)
                    .font(.system(size: 22))
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 12)
        .glassPanel()
        .contentShape(Rectangle())
        .onTapGesture {
            PlayerManager.shared.playLocalFiles(DownloadManager.shared.downloadedFiles, startingAt: file)
            PlayerManager.shared.showDetail = true
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
    }
}

struct SavedSongRow: View {

    let song: SavedSong

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: song.coverURLString.flatMap(URL.init(string:))) { image in
                image.resizable()
            } placeholder: {
                Color.gray.opacity(0.3)
            }
            .frame(width: 52, height: 52)
            .cornerRadius(10)

            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .lineLimit(1)
                    .foregroundColor(Theme.textMain)
                Text(song.artist)
                    .font(.caption)
                    .foregroundColor(Theme.textSub)
                    .lineLimit(1)
            }

            Spacer()

            Image(systemName: "play.circle")
                .foregroundColor(Theme.textSub)
                .font(.system(size: 22))
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 12)
        .glassPanel()
        .contentShape(Rectangle())
        .onTapGesture {
            PlayerManager.shared.play(song: song.toSong())
            PlayerManager.shared.showDetail = true
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
    }
}

// MARK: - Recommendations

struct RecommendationsView: View {

    @StateObject private var viewModel = RecommendationsViewModel()
    @StateObject private var downloads = DownloadManager.shared
    @StateObject private var player = PlayerManager.shared

    var body: some View {
        NavigationView {
            ZStack {
                AppBackground()
                VStack(spacing: 0) {
                    header
                    if viewModel.isLoading {
                        ProgressView("正在为你找歌…")
                            .padding(.top, 40)
                    } else if let notice = viewModel.notice, viewModel.sections.isEmpty {
                        VStack(spacing: 14) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 44))
                                .foregroundColor(Theme.textSub)
                            Text(notice)
                                .foregroundColor(Theme.textSub)
                        }
                        .padding(.top, 80)
                    } else {
                        List {
                            ForEach(viewModel.sections) { section in
                                Section(header: sectionHeader(section.reason)) {
                                    ForEach(section.songs) { song in
                                        SongRow(
                                            song: song,
                                            downloadState: downloads.downloadState(for: song.id),
                                            onPlay: { viewModel.play(song); player.showDetail = true },
                                            onDownload: { viewModel.download(song) }
                                        )
                                    }
                                }
                            }
                        }
                        .listStyle(.plain)
                    }
                    if player.currentItem != nil {
                        MiniPlayerBar()
                    }
                }
            }
            .navigationTitle("猜你喜欢")
        }
        .navigationViewStyle(.stackNavigationViewStyle())
        .onAppear {
            if viewModel.sections.isEmpty {
                viewModel.load()
            }
        }
    }

    private var header: some View {
        HStack {
            Text("按你的听歌口味推荐")
                .font(.caption)
                .foregroundColor(Theme.textSub)
            Spacer()
            Button(action: { viewModel.refresh() }) {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.2.squarepath")
                    Text("换一批")
                }
                .font(.caption)
                .foregroundColor(Theme.accent)
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}
