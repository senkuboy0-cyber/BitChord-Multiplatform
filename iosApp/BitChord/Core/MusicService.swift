import SwiftUI
import BitChordShared

enum MusicServiceError: LocalizedError {
    case noResult
    case badUrl

    var errorDescription: String? {
        switch self {
        case .noResult: return "The backend returned nothing."
        case .badUrl: return "No playable URL was found for this track."
        }
    }
}

/// Swift-side bridge to the shared Kotlin `MusicApi` (BitChordShared.framework).
/// Kotlin `suspend` functions surface as completion-handler methods; this layer
/// wraps them in `async` so the SwiftUI code stays linear.
@MainActor
final class MusicService {

    static let shared = MusicService()

    let api = MusicApi()

    // MARK: - Async bridges

    private func withCompletion<T>(_ perform: @escaping (@escaping (T?, Error?) -> Void) -> Void) async throws -> T {
        try await withCheckedThrowingContinuation { cont in
            perform { value, error in
                if let error {
                    cont.resume(throwing: error)
                } else if let value {
                    cont.resume(returning: value)
                } else {
                    cont.resume(throwing: MusicServiceError.noResult)
                }
            }
        }
    }

    func search(_ query: String, filter: SearchFilter) async throws -> SearchPage {
        try await withCompletion { [self] completion in
            api.search(query: query, filter: filter, completionHandler: completion)
        }
    }

    func searchMore(_ continuation: String) async throws -> SearchPage {
        try await withCompletion { [self] completion in
            api.searchMore(continuation: continuation, completionHandler: completion)
        }
    }

    func suggestions(_ query: String) async -> [String] {
        await withCheckedContinuation { [self] cont in
            api.suggestions(query: query) { result, _ in
                cont.resume(returning: result?.items ?? [])
            }
        }
    }

    func resolveStreams(_ videoId: String) async throws -> StreamSet {
        try await withCompletion { [self] completion in
            api.resolveStreams(videoId: videoId, completionHandler: completion)
        }
    }

    func trending(region: String = "US") async -> [Song] {
        await withCheckedContinuation { [self] cont in
            api.trending(region: region) { songs, _ in
                cont.resume(returning: songs ?? [])
            }
        }
    }

    /// Explore's mood and genre buttons — MusicApi.moodAndGenres().
    func moodAndGenres() async -> [MoodGenreSection] {
        await withCheckedContinuation { [self] cont in
            api.moodAndGenres { sections, _ in
                cont.resume(returning: sections ?? [])
            }
        }
    }

    func lyrics(title: String, artist: String, durationMs: Int64) async -> LyricsResult? {
        await withCheckedContinuation { [self] cont in
            api.lyrics(title: title, artist: artist, durationMs: durationMs) { result, _ in
                cont.resume(returning: result)
            }
        }
    }

    func makeSong(from track: TrackItem) -> Song {
        api.simpleSong(
            videoId: track.videoId,
            title: track.title,
            artist: track.artist,
            thumbnailUrl: track.thumbnailUrl,
            durationText: track.durationText,
            isVideo: track.isVideo
        )
    }

    func makeLocalSong(_ track: TrackItem, fileURL: URL) -> Song {
        api.localSong(
            videoId: track.videoId,
            title: track.title,
            artist: track.artist,
            localUri: fileURL.absoluteString
        )
    }

    // MARK: - Artwork loading + palette extraction

    private let imageCache = NSCache<NSString, UIImage>()

    func artwork(for urlString: String?) async -> UIImage? {
        guard let urlString, let url = URL(string: urlString) else { return nil }
        let key = urlString as NSString
        if let cached = imageCache.object(forKey: key) { return cached }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data) else { return nil }
        imageCache.setObject(image, forKey: key)
        return image
    }

    /// Saves a remote artwork into the photo library — the player's ⋯ menu
    /// action on Android ("Save artwork" on iOS holds the same place).
    func saveArtworkToPhotos(url: URL) async {
        guard let image = await artwork(for: url.absoluteString) else { return }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
    }

    /// Extracts an ambient palette (background wash, two accents, highlight)
    /// from artwork pixels — the iOS analogue of the Android mesh-gradient
    /// palette extraction.
    nonisolated static func ambientPalette(from image: UIImage?) -> [Color] {
        guard let image else { return Theme.defaultAmbient }
        guard let cg = image.cgImage else { return Theme.defaultAmbient }

        let width = 12
        let height = 12
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let ctx = CGContext(
            data: &pixels, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        ctx?.interpolationQuality = .low
        ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))

        var bestSaturation = (r: 0.55, g: 0.1, b: 0.2)
        var bestScore = -1.0
        var sumR = 0.0, sumG = 0.0, sumB = 0.0
        let count = width * height
        for i in 0..<count {
            let r = Double(pixels[i * 4]) / 255.0
            let g = Double(pixels[i * 4 + 1]) / 255.0
            let b = Double(pixels[i * 4 + 2]) / 255.0
            sumR += r; sumG += g; sumB += b
            let maxV = max(r, g, b), minV = min(r, g, b)
            let saturation = maxV == 0 ? 0 : (maxV - minV) / maxV
            let luminance = 0.299 * r + 0.587 * g + 0.114 * b
            // Favor saturated, mid-bright pixels — the "album mood".
            let score = saturation * (1.0 - abs(luminance - 0.55)) * 4.0
            if score > bestScore {
                bestScore = score
                bestSaturation = (r: r, g: g, b: b)
            }
        }
        let avg = (sumR / Double(count), sumG / Double(count), sumB / Double(count))

        func color(_ r: Double, _ g: Double, _ b: Double) -> Color {
            Color(red: r, green: g, blue: b)
        }
        func darken(_ c: (Double, Double, Double), _ f: Double) -> Color {
            color(c.0 * f, c.1 * f, c.2 * f)
        }
        return [
            darken(avg, 0.16),            // deep background wash
            darken(bestSaturation, 0.45), // mid tone
            color(bestSaturation.r, bestSaturation.g, bestSaturation.b), // accent
            darken(bestSaturation, 1.4),  // highlight
        ]
    }
}
