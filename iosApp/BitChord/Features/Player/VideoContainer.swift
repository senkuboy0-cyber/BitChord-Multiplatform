import SwiftUI
import AVFoundation

/// An AVPlayerLayer-backed video surface. Used by the mini player and the
/// now-playing screen when video mode is on — AVPlayer serves the same item
/// to both, so the picture is continuous everywhere.
struct VideoContainer: UIViewRepresentable {
    var cornerRadius: CGFloat = 18
    var onTap: (() -> Void)? = nil

    @EnvironmentObject var player: PlayerEngine

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.playerLayer.player = player.avPlayer
        view.playerLayer.videoGravity = .resizeAspect
        view.backgroundColor = .black
        view.layer.cornerRadius = cornerRadius
        view.layer.masksToBounds = true
        if let onTap {
            let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped))
            view.addGestureRecognizer(tap)
            context.coordinator.onTap = onTap
        }
        return view
    }

    func updateUIView(_ uiView: PlayerLayerView, context: Context) {
        if uiView.playerLayer.player !== player.avPlayer {
            uiView.playerLayer.player = player.avPlayer
        }
        uiView.layer.cornerRadius = cornerRadius
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject {
        var onTap: (() -> Void)?
        @objc func tapped() { onTap?() }
    }

    final class PlayerLayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
