import SwiftUI

/// A brief in-app continuation of the static system launch screen.
struct AnimatedLaunchView: View {
    var reduceMotionOverride = false
    let completed: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionDisabled: Bool { reduceMotion || reduceMotionOverride }
    @State private var rails = 0.0
    @State private var sleepers = Array(repeating: 0.0, count: 5)
    @State private var finishing = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color("LaunchBackground").ignoresSafeArea()
                VStack(spacing: 24) {
                    LaunchRailArtwork(rails: rails, sleepers: sleepers)
                        .frame(width: 112, height: 160)
                    Text("Waypoint").font(.system(size: 28, weight: .medium))
                        .fixedSize()
                }
                // Matches the launch storyboard's safe-area center and -24pt offset.
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2 - 24)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Waypoint 시작 중")
        .accessibilityIdentifier("animatedLaunch")
        .task {
            guard !finishing else { return }
            if motionDisabled {
                rails = 1; sleepers = Array(repeating: 1, count: 5)
                finish(); return
            }
            withAnimation(.easeInOut(duration: 0.6)) { rails = 1 }
            for index in sleepers.indices {
                withAnimation(.easeOut(duration: 0.18).delay(0.48 + Double(index) * 0.09)) { sleepers[index] = 1 }
            }
            do { try await Task.sleep(for: .milliseconds(1200)) }
            catch { return }
            finish()
        }
        .onChange(of: motionDisabled) { _, enabled in if enabled { finish() } }
    }
    private func finish() {
        guard !finishing else { return }
        finishing = true; completed()
    }
}

struct LaunchRailArtwork: View {
    let rails: Double
    let sleepers: [Double]
    private let bars: [(CGFloat, CGFloat, CGFloat)] = [(51, 61, 84), (47, 65, 98), (40, 72, 115), (31, 81, 135), (20, 92, 151)]
    private let ink = Color(red: 248 / 255, green: 247 / 255, blue: 243 / 255)
    var body: some View {
        ZStack {
            Color(red: 37 / 255, green: 39 / 255, blue: 37 / 255)
            ForEach(0..<2) { side in
                LaunchRail(side: side).trim(from: 0, to: min(1, max(0, rails)))
                    .stroke(ink, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
            }
            ForEach(bars.indices, id: \.self) { index in
                Path { path in
                    path.move(to: CGPoint(x: bars[index].0, y: bars[index].2))
                    path.addLine(to: CGPoint(x: bars[index].1, y: bars[index].2))
                }.trim(from: 0, to: min(1, max(0, sleepers.indices.contains(index) ? sleepers[index] : 0)))
                    .stroke(ink, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
        }.clipShape(RoundedRectangle(cornerRadius: 32))
    }
}
private struct LaunchRail: Shape {
    let side: Int
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: side == 0 ? 52 : 60, y: 67))
            path.addCurve(to: CGPoint(x: side == 0 ? 8 : 104, y: 160),
                          control1: CGPoint(x: side == 0 ? 48 : 64, y: 94),
                          control2: CGPoint(x: side == 0 ? 29 : 83, y: 135))
        }
    }
}

#if DEBUG
/// Deterministic stills of the exact artwork used by the animation for visual QA.
struct LaunchAnimationReview: View {
    var body: some View {
        VStack(spacing: 36) {
            Text("철로가 이어지는 시작").font(.headline)
            HStack(spacing: 8) {
                LaunchRailArtwork(rails: 0, sleepers: [0, 0, 0, 0, 0])
                LaunchRailArtwork(rails: 1, sleepers: [1, 1, 0, 0, 0])
                LaunchRailArtwork(rails: 1, sleepers: [1, 1, 1, 1, 1])
            }.frame(height: 160)
            Text("차창 → 두 레일 → 가로 침목").font(.footnote)
        }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color("LaunchBackground"))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("launchAnimationReview")
    }
}
#endif
