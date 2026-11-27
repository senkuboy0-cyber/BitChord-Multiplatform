import SwiftUI

/// The glass design system: translucent material pills with a hairline
/// specular border — the SwiftUI counterpart of the Android app's
/// Haze-frosted bars and liquid-glass tab pill.

// MARK: - Glass capsule / rectangle

struct GlassShapeModifier: ViewModifier {
    var cornerRadius: CGFloat
    var tint: Color?

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        (tint ?? .white).opacity(0.14),
                                        .white.opacity(0.03),
                                        .clear,
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    stops: [
                                        .init(color: .white.opacity(0.35), location: 0),
                                        .init(color: .white.opacity(0.06), location: 0.4),
                                        .init(color: .white.opacity(0.0), location: 1),
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.8
                            )
                    )
                    .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
            )
    }
}

extension View {
    /// Frosted-glass material with a specular hairline, over any background.
    func glass(cornerRadius: CGFloat, tint: Color? = nil) -> some View {
        modifier(GlassShapeModifier(cornerRadius: cornerRadius, tint: tint))
    }
}

// MARK: - Ambient animated backdrop

/// Four slowly drifting, heavily blurred color blobs derived from the current
/// artwork palette — the analogue of the Android player's mesh gradient.
struct AmbientBackdrop: View {
    var colors: [Color]
    var reduceMotion: Bool = false

    @State private var phase: CGFloat = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            Canvas { context, size in
                let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                context.addFilter(.blur(radius: 90))

                let palette = colors.count >= 4 ? colors : Theme.defaultAmbient
                let positions = blobPositions(time: t, size: size)
                for (index, position) in positions.enumerated() {
                    let radius = size.width * (index.isMultiple(of: 2) ? 0.55 : 0.42)
                    let rect = CGRect(
                        x: position.x - radius,
                        y: position.y - radius,
                        width: radius * 2,
                        height: radius * 2
                    )
                    context.fill(
                        Circle().path(in: rect),
                        with: .color(palette[index % palette.count])
                    )
                }
            }
        }
        .ignoresSafeArea()
        .overlay(Color.black.opacity(0.25))
    }

    private func blobPositions(time: TimeInterval, size: CGSize) -> [CGPoint] {
        let w = size.width
        let h = size.height
        let slow = time * 0.12
        return [
            CGPoint(x: w * (0.25 + 0.12 * sin(slow)), y: h * (0.2 + 0.08 * cos(slow * 1.3))),
            CGPoint(x: w * (0.8 + 0.1 * cos(slow * 0.8)), y: h * (0.3 + 0.1 * sin(slow * 1.1))),
            CGPoint(x: w * (0.3 + 0.14 * sin(slow * 0.9 + 2.0)), y: h * (0.78 + 0.07 * cos(slow))),
            CGPoint(x: w * (0.75 + 0.09 * cos(slow * 1.2 + 1.0)), y: h * (0.82 + 0.09 * sin(slow * 0.7 + 3.0))),
        ]
    }
}

// MARK: - Pressable button style

struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.94

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableStyle {
    static var pressable: PressableStyle { PressableStyle() }
}

// MARK: - Marquee text

/// Scrolling text for long titles — the player's title row mirrors the
/// Android app's marquee behavior.
struct MarqueeText: View {
    let text: String
    var font: Font = .system(size: 20, weight: .bold)
    var color: Color = .white
    var speed: CGFloat = 32 // points per second

    @State private var animate = false
    @State private var textSize: CGFloat = .zero

    var body: some View {
        GeometryReader { geo in
            let overflow = textSize - geo.size.width
            ZStack(alignment: .leading) {
                Text(text)
                    .font(font)
                    .foregroundColor(color)
                    .lineLimit(1)
                    .fixedSize()
                    .background(
                        Text(text).font(font).lineLimit(1).fixedSize().background(GeometryReader {
                            Color.clear.preference(key: MarqueeWidthKey.self, value: $0.size.width)
                        })
                        .hidden()
                    )
                    .offset(x: animate ? min(0, -overflow + 8) - 8 : 0)
            }
            .clipped()
            .onPreferenceChange(MarqueeWidthKey.self) { textSize = $0 }
            .onAppear {
                guard overflow > 0 else { return }
                withAnimation(.easeInOut(duration: Double(overflow) / Double(speed)).delay(0.8).repeatForever(autoreverses: true)) {
                    animate = true
                }
            }
        }
        .frame(height: 26)
    }

    private struct MarqueeWidthKey: PreferenceKey {
        static var defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
            value = nextValue()
        }
    }
}
