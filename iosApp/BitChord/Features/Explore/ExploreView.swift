import SwiftUI
import BitChordShared

/// Explore: a responsive grid of mood & genre cards (duotone-tinted, like the
/// Android app's MoodGenreSleeve) over the trending feed.
struct ExploreView: View {
    @EnvironmentObject var player: PlayerEngine

    @State private var trending: [Song] = []
    @State private var isLoading = true
    @State private var activeMood: ActiveMood?

    private let moods: [(name: String, color: Color)] = [
        ("Energize", Color(red: 0.98, green: 0.3, blue: 0.15)),
        ("Feel good", Color(red: 1.0, green: 0.65, blue: 0.0)),
        ("Romance", Color(red: 0.95, green: 0.2, blue: 0.45)),
        ("Sad", Color(red: 0.35, green: 0.45, blue: 0.95)),
        ("Chill", Color(red: 0.1, green: 0.7, blue: 0.6)),
        ("Focus", Color(red: 0.45, green: 0.35, blue: 0.8)),
        ("Workout", Color(red: 0.9, green: 0.15, blue: 0.2)),
        ("Sleep", Color(red: 0.25, green: 0.35, blue: 0.5)),
        ("Party", Color(red: 0.85, green: 0.2, blue: 0.75)),
        ("Jazz", Color(red: 0.55, green: 0.4, blue: 0.25)),
        ("Hip-Hop", Color(red: 0.95, green: 0.4, blue: 0.1)),
        ("Rock", Color(red: 0.4, green: 0.4, blue: 0.45)),
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                Text("Explore")
                    .font(.system(size: 34, weight: .heavy))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(moods, id: \.name) { mood in
                        MoodCard(name: mood.name, color: mood.color) {
                            activeMood = ActiveMood(name: mood.name)
                        }
                    }
                }
                .padding(.horizontal, 16)

                if isLoading {
                    VStack(spacing: 14) {
                        ForEach(0..<6, id: \.self) { _ in SkeletonRow() }
                    }
                    .padding(.horizontal, 16)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "Trending now")
                        VStack(spacing: 0) {
                            ForEach(Array(trending.enumerated()), id: \.element.videoId) { _, song in
                                SongRow(song: song, context: trending)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
            .padding(.top, 8)
        }
        .refreshable { await loadTrending() }
        .task { await loadTrending() }
        .sheet(item: $activeMood) { mood in
            MoodSongsView(moodName: mood.name)
                .presentationDetents([.large])
        }
    }

    private func loadTrending() async {
        isLoading = trending.isEmpty
        let songs = await MusicService.shared.trending()
        withAnimation(Theme.softEase) {
            trending = songs
            isLoading = false
        }
    }
}

/// A mood the sheet can present; Identifiable so `sheet(item:)` works without
/// retroactively conforming String.
struct ActiveMood: Identifiable {
    let name: String
    var id: String { name }
}

/// One mood tile: color stripe + dark duotone body, like the Android sleeve.
struct MoodCard: View {
    let name: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Rectangle()
                    .fill(color)
                    .frame(width: 26)
                ZStack(alignment: .bottomLeading) {
                    color.opacity(0.18)
                    Text(name)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .padding(10)
                }
            }
            .frame(height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(color.opacity(0.4), lineWidth: 0.8)
            )
        }
        .buttonStyle(.pressable)
    }
}

/// The songs of one mood, loaded as a search.
struct MoodSongsView: View {
    let moodName: String

    @EnvironmentObject var player: PlayerEngine
    @Environment(\.dismiss) private var dismiss

    @State private var songs: [Song] = []
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    VStack(spacing: 14) {
                        ForEach(0..<8, id: \.self) { _ in SkeletonRow() }
                        Spacer()
                    }
                    .padding(.top, 16)
                } else if songs.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "music.note")
                            .font(.system(size: 30))
                            .foregroundColor(Theme.onSurfaceVariant)
                        Text("Nothing found for this mood")
                            .font(.system(size: 14))
                            .foregroundColor(Theme.onSurfaceVariant)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(songs, id: \.videoId) { song in
                                SongRow(song: song, context: songs)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
            .navigationTitle(moodName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task {
            if let page = try? await MusicService.shared.search("\(moodName) music", filter: .songs) {
                withAnimation(Theme.softEase) {
                    songs = page.results.compactMap { result -> Song? in
                        if let track = result as? SearchResultTrack { return track.song }
                        if let top = result as? SearchResultTopTrack { return top.song }
                        return nil
                    }
                    isLoading = false
                }
            } else {
                isLoading = false
            }
        }
    }
}
