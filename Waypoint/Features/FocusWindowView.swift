import SwiftUI

/// The scenery is decorative; elapsed focus remains the sole source of progress.
struct FocusWindowView: View {
    let progress: Double
    let paused: Bool
    let elapsed: TimeInterval
    let date: Date
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 16) {
            TimelineView(.animation(minimumInterval: 1 / 24, paused: paused || reduceMotion || scenePhase != .active)) { timeline in
                let drift = reduceMotion ? 0 : elapsed + (paused ? 0 : max(0, timeline.date.timeIntervalSince(date)))
                WindowLandscape(date: date, drift: drift)
            }
            .frame(height: 208)
            .clipShape(RoundedRectangle(cornerRadius: 38))
            .padding(7)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 45))
            .overlay(RoundedRectangle(cornerRadius: 45).stroke(Color.primary.opacity(0.08), lineWidth: 1))
            .accessibilityHidden(true)

            GeometryReader { geometry in
                let width = geometry.size.width
                let t = min(1, max(0, progress))
                let start: CGFloat = 18
                let end = max(start, width - 18)
                let x = start + (end - start) * t
                ZStack(alignment: .topLeading) {
                    Path { path in
                        for y in [16.0, 24.0] {
                            path.move(to: CGPoint(x: start, y: y)); path.addLine(to: CGPoint(x: end, y: y))
                        }
                        for index in 0..<18 {
                            let position = start + (end - start) * Double(index) / 17
                            path.move(to: CGPoint(x: position, y: 12)); path.addLine(to: CGPoint(x: position, y: 28))
                        }
                    }.stroke(Color.primary.opacity(0.12), lineWidth: 1.5)
                    Path { path in
                        for y in [16.0, 24.0] {
                            path.move(to: CGPoint(x: start, y: y)); path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }.stroke(Color.accentColor, lineWidth: 2)
                    Image(systemName: "tram.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color(.systemBackground))
                        .frame(width: 36, height: 36)
                        .background(Color.accentColor, in: Circle())
                        .position(x: x, y: 20)
                }
            }.frame(height: 40).padding(.horizontal, 4)

        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("이번 집중 진행률")
        .accessibilityValue("\(Int(min(1, max(0, progress)) * 100))퍼센트")
    }
}

private struct WindowLandscape: View {
    let date: Date
    let drift: Double
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }
    private var hour: Double {
        let values = calendar.dateComponents([.hour, .minute], from: date)
        return Double(values.hour ?? 12) + Double(values.minute ?? 0) / 60
    }
    private var night: Bool { hour < 6 || hour >= 19 }
    private var twilight: Bool { (6..<8).contains(hour) || (17..<19).contains(hour) }
    private var month: Int { calendar.component(.month, from: date) }
    private var sky: [Color] {
        if night { return [Color(red: 0.06, green: 0.12, blue: 0.24), Color(red: 0.21, green: 0.3, blue: 0.43)] }
        if twilight { return [Color(red: 0.45, green: 0.61, blue: 0.81), Color(red: 1, green: 0.79, blue: 0.64)] }
        return [Color(red: 0.48, green: 0.75, blue: 0.94), Color(red: 0.86, green: 0.93, blue: 0.97)]
    }
    private var field: Color {
        if night { return Color(red: 0.12, green: 0.23, blue: 0.28) }
        switch month {
        case 3...5: return Color(red: 0.66, green: 0.76, blue: 0.56)
        case 6...8: return Color(red: 0.39, green: 0.64, blue: 0.48)
        case 9...11: return Color(red: 0.74, green: 0.63, blue: 0.44)
        default: return Color(red: 0.82, green: 0.87, blue: 0.89)
        }
    }
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                LinearGradient(colors: sky, startPoint: .top, endPoint: .bottom)
                Canvas { context, size in
                    if night {
                        for index in 0..<12 {
                            let x = CGFloat((index * 79 + 23) % 311) / 311 * size.width
                            let y = CGFloat((index * 37 + 13) % 83) / 140 * size.height
                            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.8, height: 1.8)), with: .color(.white.opacity(0.65)))
                        }
                    }
                    let orb = CGRect(x: size.width * 0.72, y: size.height * (twilight ? 0.53 : 0.18), width: 26, height: 26)
                    context.fill(Path(ellipseIn: orb), with: .color(night ? .white.opacity(0.85) : Color(red: 1, green: 0.93, blue: 0.76)))
                    for layer in 0..<3 {
                        let base = size.height * (0.61 + Double(layer) * 0.15)
                        let shift = drift * Double(layer + 1) * 2
                        var hill = Path()
                        hill.move(to: CGPoint(x: 0, y: size.height))
                        for step in 0...80 {
                            let x = size.width * Double(step) / 80
                            let y = base + sin((x + shift) / (110 - Double(layer) * 20)) * (13 - Double(layer) * 3)
                            hill.addLine(to: CGPoint(x: x, y: y))
                        }
                        hill.addLine(to: CGPoint(x: size.width, y: size.height)); hill.closeSubpath()
                        context.fill(hill, with: .color(field.opacity(0.45 + Double(layer) * 0.25)))
                    }
                    let cycle = size.width + 80
                    for index in 0..<5 {
                        let offset = (Double(index) * cycle / 4 - drift * 13).truncatingRemainder(dividingBy: cycle)
                        let x = offset < -30 ? offset + cycle : offset
                        let y = size.height * 0.86
                        var trunk = Path(); trunk.move(to: CGPoint(x: x, y: y)); trunk.addLine(to: CGPoint(x: x, y: y - 30))
                        context.stroke(trunk, with: .color(field.opacity(0.9)), lineWidth: 3)
                        context.fill(Path(ellipseIn: CGRect(x: x - 12, y: y - 48, width: 24, height: 30)), with: .color(field.opacity(0.95)))
                    }
                }
                LinearGradient(colors: [.white.opacity(0.1), .clear, .black.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }.frame(width: geometry.size.width, height: geometry.size.height)
        }
    }
}
