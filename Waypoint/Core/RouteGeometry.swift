import SwiftUI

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
    func point(segment: Int, fraction: Double) -> CGPoint {
        let i = min(max(0, segment), segments - 1), t = min(1, max(0, fraction)), u = 1 - t
        let a = anchor(i), b = anchor(i + 1), (c, d) = controls(i)
        return CGPoint(x: u*u*u*a.x + 3*u*u*t*c.x + 3*u*t*t*d.x + t*t*t*b.x,
                       y: u*u*u*a.y + 3*u*u*t*c.y + 3*u*t*t*d.y + t*t*t*b.y)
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
                    geometry.path(segment: i).stroke(Color.secondary.opacity(0.18), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    geometry.path(segment: i).trim(from: 0, to: min(1, station.focusedSeconds(at: date) / station.targetSeconds))
                        .stroke(Color.blue, style: StrokeStyle(lineWidth: 5, lineCap: .round))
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
                        .background(.blue, in: Circle()).shadow(color: .blue.opacity(0.25), radius: 10, y: 4)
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
