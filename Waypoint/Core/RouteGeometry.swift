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

struct JourneyRouteView: View {
    let goal: Goal
    var date: Date = .now
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let stations = goal.orderedStations
        let height = compact ? 240 : max(220, Double(stations.count) * 105 + 60)
        GeometryReader { proxy in
            let geometry = RouteGeometry(count: stations.count, size: proxy.size)
            let index = stations.firstIndex { $0.state != .completed && $0.state != .arrived } ?? max(0, stations.count - 1)
            let fraction = stations.indices.contains(index) ? min(1, stations[index].focusedSeconds(at: date) / stations[index].targetSeconds) : 0
            ZStack {
                ForEach(Array(stations.enumerated()), id: \.element.id) { i, station in
                    let curve = geometry.curve(i)
                    let progress = min(1, station.focusedSeconds(at: date) / station.targetSeconds)
                    curve.sleepers(halfWidth: 7, count: compact ? 5 : 9)
                        .stroke(Color.secondary.opacity(0.16), lineWidth: 2)
                    ForEach([-1.0, 1.0], id: \.self) { side in
                        curve.railPath(offset: side * 4).stroke(Color.secondary.opacity(0.24), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        curve.railPath(offset: side * 4, through: progress).stroke(Color.blue, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    }
                    Circle().fill(station.remaining(at: date) <= 0 ? Color.blue : Color(.systemBackground))
                        .frame(width: 18, height: 18).overlay(Circle().stroke(Color.blue, lineWidth: 3))
                        .position(geometry.anchor(i + 1))
                    if !compact {
                        Text(station.name).font(.caption.weight(.semibold)).lineLimit(2).frame(width: proxy.size.width * 0.4)
                            .position(x: geometry.anchor(i + 1).x < proxy.size.width / 2 ? proxy.size.width * 0.64 : proxy.size.width * 0.36, y: geometry.anchor(i + 1).y)
                    }
                }
                if !stations.isEmpty {
                    Image(systemName: "tram.fill").font(.title2).foregroundStyle(.white).padding(10)
                        .background(.blue, in: Circle())
                        .position(geometry.point(segment: index, fraction: fraction))
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.8), value: fraction)
                }
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("기차 여정, \(goal.currentStation?.name ?? "목적지") 방향, \(Int(goal.progress(at: date) * 100))퍼센트 진행")
    }
}
