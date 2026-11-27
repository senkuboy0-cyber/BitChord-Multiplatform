import SwiftUI
import AVFoundation
import MediaPlayer
import Combine
import BitChordShared

/// The playback pipeline: AVPlayer for the audio/video itself, the shared
/// Kotlin `PlaybackQueue` for "what plays next", AVAudioSession + MPRemoteCommand
/// for background play and lock-screen control, and MPNowPlayingInfoCenter for
/// the system UI. One shared instance lives for the whole app lifetime.
@MainActor
final class PlayerEngine: NSObject, ObservableObject {

    static let shared = PlayerEngine()

    let service = MusicService.shared
    let queue = PlaybackQueue()

    /// Single long-lived player so the video layer can stay attached to it.
    let avPlayer = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var controlStatusSub: Any?
    private var sessionActivated = false

    // MARK: - Published state

    @Published var isPlaying = false
    @Published var isBuffering = false
    @Published var positionMs: Double = 0
    @Published var durationMs: Double = 0
    @Published var currentSong: Song?
    @Published var queueSongs: [Song] = []
    @Published var queueIndex: Int = -1
    @Published var shuffle = false
    @Published var repeatMode: RepeatMode = .OFF
    @Published var videoMode = false
    @Published var playbackRate: Float = 1.0
    @Published var isResolving = false
    @Published var loadError: String?
    @Published var ambientColors: [Color] = Theme.defaultAmbient
    @Published var artworkImage: UIImage?
    @Published var lyrics: LyricsResult?
    @Published var isLoadingLyrics = false
    /// Label of the chosen rendition ("128 kbps", "720p") for the scrubber badge.
    @Published var streamQuality: String = ""
    /// Set while a track is resolving; drives the mini-player spinner.
    var isBusy: Bool { isResolving || isBuffering }

    /// The lyric line currently being sung, for the strip above the scrubber.
    var currentLyricLine: LyricLine? {
        guard let lyrics, lyrics.isSynced else { return nil }
        let lines = lyrics.syncedLines as? [LyricLine] ?? []
        let position = positionMs
        return lines.last { Double($0.startMs) <= position }
    }

    var currentStreamQuality: String {
        if videoMode, !streamQuality.isEmpty, streamQuality.contains("p") { return streamQuality }
        return streamQuality.isEmpty ? "Streaming" : streamQuality
    }

    private var resolveTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?

    override private init() {
        super.init()
        setupAudioSession()
        setupRemoteCommands()
        installTimeObserver()
        observeEndOfItem()
        observeControlStatus()
        avPlayer.automaticallyWaitsToMinimizeStalling = true
    }

    // MARK: - Session

    private func setupAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            sessionActivated = true
        } catch {
            loadError = "Audio session error: \(error.localizedDescription)"
        }
    }

    // MARK: - Observers

    private func installTimeObserver() {
        timeObserver = avPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard let self else { return }
            self.positionMs = max(0, time.seconds * 1000)
            if self.durationMs <= 0, let item = self.avPlayer.currentItem {
                let secs = item.duration.seconds
                if secs.isFinite && secs > 0 { self.durationMs = secs * 1000 }
            }
        }
    }

    private func observeEndOfItem() {
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handleTrackEnded() }
        }
    }

    private func observeControlStatus() {
        controlStatusSub = avPlayer.publisher(for: \.timeControlStatus)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                guard let self else { return }
                self.isBuffering = status == .waitingToPlayAtSpecifiedRate
                self.isPlaying = status == .playing
                if self.isPlaying, !self.sessionActivated {
                    self.setupAudioSession()
                }
            }
    }

    // MARK: - Public transport

    /// Starts [song]; when [context] is given it becomes the queue.
    func play(_ song: Song, context: [Song]? = nil, startIndex: Int? = nil) {
        if let context, !context.isEmpty {
            let start = startIndex ?? context.firstIndex(where: { $0.videoId == song.videoId }) ?? 0
            queue.setQueue(songs: context, startIndex: Int32(start))
        } else if let existing = (Array(queue.songs)).firstIndex(where: { $0.videoId == song.videoId }) {
            queue.jump(to: Int32(existing))
        } else {
            queue.setQueue(songs: [song], startIndex: 0)
        }
        startCurrentTrack()
    }

    /// Plays a persisted track (favorite / playlist / history row).
    func play(_ track: TrackItem, context: [TrackItem] = [], startIndex: Int? = nil) {
        let songs = context.map { service.makeSong(from: $0) }
        let song: Song
        if track.isLocal, let url = LibraryStore.shared.resolveLocalURL(track) {
            song = service.makeLocalSong(track, fileURL: url)
        } else {
            song = service.makeSong(from: track)
        }
        if context.isEmpty {
            play(song)
        } else {
            // Local files must carry their file URL inside the queue.
            let fullSongs = context.enumerated().map { (i, t) -> Song in
                if i == (startIndex ?? 0), t.isLocal, let url = LibraryStore.shared.resolveLocalURL(t) {
                    return service.makeLocalSong(t, fileURL: url)
                }
                return service.makeSong(from: t)
            }
            let start = startIndex ?? 0
            queue.setQueue(songs: fullSongs, startIndex: Int32(start))
            startCurrentTrack()
        }
    }

    func playNext(_ song: Song) {
        queue.playNext(song: song)
        syncQueueState()
    }

    func enqueue(_ song: Song) {
        queue.enqueue(song: song)
        syncQueueState()
    }

    func togglePlayPause() {
        if currentSong == nil, let first = queueSongs.first {
            play(first)
            return
        }
        if isPlaying {
            avPlayer.pause()
        } else {
            avPlayer.play()
        }
    }

    func next() {
        if queue.advance() {
            startCurrentTrack()
        } else {
            avPlayer.pause()
            seek(to: 0)
        }
    }

    func previous() {
        if positionMs > 3000 {
            seek(to: 0)
        } else if queue.back() {
            startCurrentTrack()
        } else {
            seek(to: 0)
        }
    }

    func seek(to ms: Double) {
        let clamped = max(0, min(ms, durationMs > 0 ? durationMs : ms))
        positionMs = clamped
        let time = CMTime(seconds: clamped / 1000.0, preferredTimescale: 600)
        avPlayer.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func setRate(_ rate: Float) {
        playbackRate = rate
        if isPlaying {
            avPlayer.rate = rate
        }
        updateNowPlayingInfo()
    }

    func toggleShuffle() {
        shuffle = queue.toggleShuffle()
        syncQueueState()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func cycleRepeat() {
        repeatMode = queue.cycleRepeat()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func jump(to index: Int) {
        if queue.jump(to: Int32(index)) {
            startCurrentTrack()
        }
    }

    func removeQueueItem(at index: Int) {
        _ = queue.removeAt(index: Int32(index))
        syncQueueState()
    }

    func moveQueueItem(from source: IndexSet, to destination: Int) {
        guard let from = source.first else { return }
        queue.move(from: Int32(from), to: Int32(destination > from ? destination - 1 : destination))
        syncQueueState()
    }

    func clearUpcoming() {
        queue.clearUpcoming()
        syncQueueState()
    }

    /// Switches between the audio-only rendition and the progressive video one.
    func toggleVideoMode() {
        videoMode.toggle()
        if let song = currentSong {
            let resumeMs = positionMs
            startCurrentTrack(resumeMs: resumeMs)
        }
    }

    // MARK: - Track loading

    private func startCurrentTrack(resumeMs: Double = 0) {
        guard let song = queue.current() else { return }
        currentSong = song
        syncQueueState()
        LibraryStore.shared.recordPlay(song)
        loadError = nil
        lyrics = nil
        artworkImage = nil
        ambientColors = Theme.defaultAmbient
        durationMs = 0
        positionMs = resumeMs
        isResolving = true
        refreshNowPlaying()

        resolveTask?.cancel()
        resolveTask = Task { [weak self] in
            guard let self else { return }
            do {
                try Task.checkCancellation()

                let item: AVPlayerItem
                if let localUri = song.localUri, let url = URL(string: localUri) {
                    streamQuality = "Local"
                    item = AVPlayerItem(url: url)
                } else {
                    let set = try await self.service.resolveStreams(song.videoId)
                    try Task.checkCancellation()
                    let urlString: String
                    if self.videoMode {
                        let video = set.bestVideo()
                        self.streamQuality = video?.label ?? set.bestAudio()?.label ?? ""
                        urlString = video?.url ?? set.bestAudio()?.url ?? ""
                    } else {
                        let audio = set.bestAudio()
                        self.streamQuality = audio?.label ?? set.bestVideo()?.label ?? ""
                        urlString = audio?.url ?? set.bestVideo()?.url ?? ""
                    }
                    guard !urlString.isEmpty, let url = URL(string: urlString) else {
                        throw MusicServiceError.badUrl
                    }
                    if set.durationMs > 0 { self.durationMs = Double(set.durationMs) }
                    item = AVPlayerItem(url: url)
                }

                self.avPlayer.replaceCurrentItem(with: item)
                if resumeMs > 0 {
                    self.seek(to: resumeMs)
                }
                self.avPlayer.play()
                self.avPlayer.rate = self.playbackRate
                self.isResolving = false
                self.loadArtwork(for: song)
                self.refreshLyrics(for: song)
                self.updateNowPlayingInfo()
            } catch is CancellationError {
                // A newer track took over; nothing to do.
            } catch {
                self.isResolving = false
                self.loadError = "Could not play this track: \(error.localizedDescription)"
                // Auto-advance when the queue has more, after a short pause.
                if (self.Array(queue.songs)).count > 1 {
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    if !Task.isCancelled, self.loadError != nil {
                        if self.queue.advance() {
                            self.startCurrentTrack()
                        }
                    }
                }
            }
        }
    }

    private func handleTrackEnded() {
        if repeatMode == .ONE {
            seek(to: 0)
            avPlayer.play()
            return
        }
        if queue.advance() {
            startCurrentTrack()
        } else {
            isPlaying = false
            seek(to: 0)
        }
    }

    private func syncQueueState() {
        queueSongs = Array(queue.songs)
        queueIndex = Int(queue.currentIndex)
        shuffle = queue.shuffle
        repeatMode = queue.repeatMode
    }

    // MARK: - Artwork + lyrics

    private func loadArtwork(for song: Song) {
        Task { [weak self] in
            guard let self else { return }
            let image = await self.service.artwork(for: song.thumbnailUrl)
            if self.currentSong?.videoId == song.videoId {
                withAnimation(.easeInOut(duration: 0.6)) {
                    self.artworkImage = image
                }
                let palette = await Task.detached {
                    MusicService.ambientPalette(from: image)
                }.value
                if self.currentSong?.videoId == song.videoId {
                    withAnimation(.easeInOut(duration: 1.0)) {
                        self.ambientColors = palette
                    }
                }
            }
        }
    }

    func refreshLyrics(for song: Song? = nil) {
        let song = song ?? currentSong
        guard let song else { return }
        let duration = durationMs
        lyricsTask?.cancel()
        isLoadingLyrics = true
        lyricsTask = Task { [weak self] in
            guard let self else { return }
            let result = await self.service.lyrics(
                title: song.title,
                artist: song.artist,
                durationMs: Int64(duration)
            )
            if !Task.isCancelled, self.currentSong?.videoId == song.videoId {
                withAnimation(.easeOut(duration: 0.4)) {
                    self.lyrics = result
                }
            }
            self.isLoadingLyrics = false
        }
    }

    // MARK: - Remote commands + Now Playing

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            self?.avPlayer.play()
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            self?.avPlayer.pause()
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.togglePlayPause()
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            self?.next()
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            self?.previous()
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(to: positionEvent.positionTime * 1000)
            return .success
        }
    }

    private func refreshNowPlaying() {
        updateNowPlayingInfo()
    }

    private func updateNowPlayingInfo() {
        var info: [String: Any] = [:]
        if let song = currentSong {
            info[MPMediaItemPropertyTitle] = song.title
            info[MPMediaItemPropertyArtist] = song.artist
        }
        if durationMs > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = durationMs / 1000
        }
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = positionMs / 1000
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? playbackRate : 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info

        if let image = artworkImage {
            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPMediaItemPropertyArtwork] = artwork
        }
    }
}
