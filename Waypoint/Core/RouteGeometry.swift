import SwiftUI

/// A shared centerline and its normal offsets keep both rails and the train aligned.
struct RailCurve {
    let start: CGPoint
    let control1: CGPoint
    let control2: CGPoint
    let end: CGPoint

    func point(at fraction: Double, offset: CGFloat = 0) -> CGPoint {
        let t = min(1, max(0, fraction)), u = 1 - t
        let center = CGPoint(x: u*u*u*start.x + 3*u*u*t*control1.x + 3*u*t*t*control2.x + t*t*t*end.x,
                             y: u*u*u*start.y + 3*u*u*t*control1.y + 3*u*t*t*control2.y + t*t*t*end.y)
        let dx = 3*u*u*(control1.x - start.x) + 6*u*t*(control2.x - control1.x) + 3*t*t*(end.x - control2.x)
        let dy = 3*u*u*(control1.y - start.y) + 6*u*t*(control2.y - control1.y) + 3*t*t*(end.y - control2.y)
        let length = max(0.001, hypot(dx, dy))
        return CGPoint(x: center.x - dy / length * offset, y: center.y + dx / length * offset)
    }
    func railPath(offset: CGFloat, through fraction: Double = 1) -> Path {
        let fraction = min(1, max(0, fraction))
        return Path { path in
            path.addLines((0...80).map { point(at: fraction * Double($0) / 80, offset: offset) })
        }
    }
    func sleepers(halfWidth: CGFloat = 8, count: Int = 10) -> Path {
        Path { path in
            for i in 1...max(1, count) {
                let t = Double(i) / Double(max(1, count) + 1)
                path.move(to: point(at: t, offset: -halfWidth))
                path.addLine(to: point(at: t, offset: halfWidth))
            }
        }
    }
}

// Drawing and train placement share the same cubic Bézier control points.
struct RouteGeometry {
    var count: Int
    var size: CGSize
    var segments: Int { max(1, count) }
    func anchor(_ index: Int) -> CGPoint {
        CGPoint(x: index.isMultiple(of: 2) ? size.width * 0.22 : size.width * 0.78,
                y: 28 + (size.height - 56) * Double(index) / Double(segments))
    }
    func controls(_ index: Int) -> (CGPoint, CGPoint) {
        let a = anchor(index), b = anchor(index + 1)
        return (CGPoint(x: a.x, y: (a.y + b.y) / 2), CGPoint(x: b.x, y: (a.y + b.y) / 2))
    }
    func curve(_ index: Int) -> RailCurve {
        let (a, b) = controls(index)
        return RailCurve(start: anchor(index), control1: a, control2: b, end: anchor(index + 1))
    }
    func point(segment: Int, fraction: Double) -> CGPoint {
        curve(min(max(0, segment), segments - 1)).point(at: fraction)
    }
    func path(segment: Int) -> Path {
        Path { p in
            p.move(to: anchor(segment))
            let (a, b) = controls(segment)
            p.addCurve(to: anchor(segment + 1), control1: a, control2: b)
        }
    }
}

/// Gap length follows time; a minimum keeps short stages and multiline names legible.
enum RouteDistance {
    static func seconds(for station: Station, at date: Date) -> Double {
        station.completedEarly ? station.focusedSeconds(at: date) : station.targetSeconds
    }
    static func gap(seconds: Double, compact: Bool) -> Double {
        max(24, max(0, seconds) / 60 * (compact ? 2 : 3))
    }
}

private struct RouteStopAnchors: PreferenceKey {
    static let defaultValue: [Int: Anchor<CGPoint>] = [:]
    static func reduce(value: inout [Int: Anchor<CGPoint>], nextValue: () -> [Int: Anchor<CGPoint>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

struct JourneyRouteView: View {
    let goal: Goal
    var date: Date = .now
    var compact = false
    var body: some View {
        let stations = goal.orderedStations
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                stopAnchor(0)
                Text("출발").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(Array(stations.enumerated()), id: \.element.id) { index, station in
                Color.clear.frame(height: RouteDistance.gap(seconds: RouteDistance.seconds(for: station, at: date), compact: compact))
                    .accessibilityHidden(true)
                HStack(alignment: .center, spacing: 16) {
                    stopAnchor(index + 1)
                    VStack(alignment: .leading, spacing: 6) {
                        KoreanText(station.name, style: .subheadline, weight: .semibold)
                        Text(station.completedEarly
                             ? "실제 \(FocusFormat.duration(station.focusedSeconds(at: date))) · 예상 \(FocusFormat.duration(station.targetSeconds))"
                             : "예상 \(FocusFormat.duration(station.targetSeconds))")
                            .font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("routeStation_\(index)")
            }
        }
        .overlayPreferenceValue(RouteStopAnchors.self) { anchors in
            GeometryReader { proxy in
                let index = stations.firstIndex { $0.state != .completed && $0.state != .arrived } ?? max(0, stations.count - 1)
                ZStack {
                    if let origin = anchors[0] { Circle().fill(Color.secondary).frame(width: 7, height: 7).position(proxy[origin]) }
                    ForEach(Array(stations.enumerated()), id: \.element.id) { i, station in
                        if let from = anchors[i], let to = anchors[i + 1] {
                            let start = proxy[from], end = proxy[to]
                            let delta = (end.y - start.y) / 3
                            let curve = RailCurve(start: start, control1: CGPoint(x: start.x, y: start.y + delta),
                                                  control2: CGPoint(x: end.x, y: end.y - delta), end: end)
                            let progress = station.progress(at: date)
                            curve.sleepers(halfWidth: 7, count: max(2, Int((end.y - start.y) / 18)))
                                .stroke(Color.secondary.opacity(0.2), lineWidth: 1.5)
                            ForEach([-1.0, 1.0], id: \.self) { side in
                                curve.railPath(offset: side * 4).stroke(Color.secondary.opacity(0.2), lineWidth: 2)
                                curve.railPath(offset: side * 4, through: progress).stroke(Color.accentColor, lineWidth: 2)
                            }
                            Circle().fill(progress >= 1 ? Color.accentColor : Color(.systemBackground))
                                .frame(width: 14, height: 14).overlay(Circle().stroke(Color.accentColor, lineWidth: 2))
                                .position(end)
                            if i == index {
                                Image(systemName: "tram.fill").font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Color(.systemBackground))
                                    .frame(width: 32, height: 32).background(Color.accentColor, in: Circle())
                                    .position(curve.point(at: progress))
                            }
                        }
                    }
                }.accessibilityHidden(true).allowsHitTesting(false)
            }
        }
    }
    private func stopAnchor(_ index: Int) -> some View {
        Color.clear.frame(width: 32, height: 32)
            .anchorPreference(key: RouteStopAnchors.self, value: .center) { [index: $0] }
            .accessibilityHidden(true)
    }
}
