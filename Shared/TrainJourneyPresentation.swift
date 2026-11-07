import SwiftUI

/// Side profile with a long nose and inset windows, inspired by KTX.
struct ExpressTrainGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 1, y: 4))
        path.addQuadCurve(to: CGPoint(x: 4, y: 2), control: CGPoint(x: 1, y: 2))
        path.addLine(to: CGPoint(x: 16, y: 2))
        path.addCurve(to: CGPoint(x: 31, y: 11), control1: CGPoint(x: 22, y: 2), control2: CGPoint(x: 26, y: 9))
        path.addQuadCurve(to: CGPoint(x: 29, y: 14), control: CGPoint(x: 33, y: 14))
        path.addLine(to: CGPoint(x: 2, y: 14))
        path.addQuadCurve(to: CGPoint(x: 1, y: 13), control: CGPoint(x: 1, y: 14))
        path.closeSubpath()

        for x in [4.0, 9.5] {
            path.addRoundedRect(in: CGRect(x: x, y: 5, width: 3.5, height: 3), cornerSize: CGSize(width: 0.8, height: 0.8))
        }
        path.move(to: CGPoint(x: 16, y: 5))
        path.addQuadCurve(to: CGPoint(x: 23, y: 8.5), control: CGPoint(x: 19.5, y: 5))
        path.addLine(to: CGPoint(x: 17, y: 8.5))
        path.closeSubpath()
        return path.applying(CGAffineTransform(scaleX: rect.width / 32, y: rect.height / 16))
    }
}

struct ExpressTrainIcon: View {
    var width: CGFloat = 20

    var body: some View {
        ExpressTrainGlyph().fill(.foreground, style: FillStyle(eoFill: true))
            .frame(width: width, height: width / 2)
            .accessibilityHidden(true)
    }
}

struct FocusMinuteCountdown: View {
    let start: Date
    let end: Date
    var body: some View {
        // The system drops seconds. Shift the display boundary so a partial minute still reads as one.
        let displayEnd = end.addingTimeInterval(59.999)
        Text(.currentDate, format: .timer(countingDownIn: start..<max(start.addingTimeInterval(0.001), displayEnd),
                                          showsHours: false, maxFieldCount: 1, maxPrecision: .seconds(60)).locale(Locale(identifier: "ko_KR")))
            .environment(\.locale, Locale(identifier: "ko_KR"))
    }
}

/// A date-based fill that the system can advance while Waypoint is suspended.
struct LiveTrainProgress: View {
    var timerRange: ClosedRange<Date>?
    var progress: Double
    var darkSurface = false
    var movesTrain = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var luminanceReduced

    var body: some View {
        let trainWidth: CGFloat = 24
        Group {
            if movesTrain {
                GeometryReader { geometry in
                    let travel = max(0, geometry.size.width - trainWidth)
                    progressBar
                        .frame(width: travel)
                        .position(x: geometry.size.width / 2, y: 17)

                    ExpressTrainIcon(width: trainWidth)
                        .position(x: trainWidth / 2 + travel * min(1, max(0, progress)), y: 7)
                        .animation(reduceMotion || luminanceReduced ? nil : .easeInOut(duration: 0.45), value: progress)
                }
            } else {
                HStack(spacing: 8) {
                    ExpressTrainIcon(width: trainWidth)
                    progressBar.frame(maxWidth: .infinity)
                    Circle().fill(accent).frame(width: 6, height: 6).accessibilityHidden(true)
                }
            }
        }
        .frame(height: 21)
        .tint(accent)
        .foregroundStyle(accent)
    }

    private var progressBar: some View {
        Group {
            if let timerRange {
                ProgressView(timerInterval: timerRange, countsDown: false)
            } else {
                ProgressView(value: progress)
            }
        }
        .progressViewStyle(.linear)
        .labelsHidden()
        .accessibilityLabel("이번 집중 진행률")
    }

    private var accent: Color { darkSurface ? WaypointStyle.accentOnDark : WaypointStyle.accent }
}

struct JourneyTrainTrack: View {
    let progress: Double
    var darkSurface = false
    var body: some View {
        GeometryReader { proxy in
            let radius: CGFloat = 14
            let left = radius, right = max(left, proxy.size.width - radius)
            let x = left + (right - left) * min(1, max(0, progress))
            let middle = proxy.size.height / 2
            let accent = darkSurface ? WaypointStyle.accentOnDark : WaypointStyle.accent
            ZStack(alignment: .topLeading) {
                Path { path in
                    for delta in [-3.0, 3.0] {
                        path.move(to: CGPoint(x: left, y: middle + delta)); path.addLine(to: CGPoint(x: right, y: middle + delta))
                    }
                    for index in 0..<16 {
                        let position = left + (right - left) * Double(index) / 15
                        path.move(to: CGPoint(x: position, y: middle - 6)); path.addLine(to: CGPoint(x: position, y: middle + 6))
                    }
                }.stroke((darkSurface ? Color.white : Color.primary).opacity(0.15), lineWidth: 1)
                Path { path in
                    for delta in [-3.0, 3.0] {
                        path.move(to: CGPoint(x: left, y: middle + delta)); path.addLine(to: CGPoint(x: x, y: middle + delta))
                    }
                }.stroke(accent, lineWidth: 1.5)
                Circle().fill(accent).frame(width: 5, height: 5).position(x: right, y: middle)
                ExpressTrainIcon(width: 21)
                    .foregroundStyle(darkSurface ? Color.black : Color.white)
                    .frame(width: radius * 2, height: radius * 2).background(accent, in: Circle())
                    .position(x: x, y: middle)
            }
        }.frame(height: 32).accessibilityHidden(true)
    }
}

struct StandbyFocusWidgetContent: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let available: Bool
    var body: some View {
        JourneyFocusWidgetContent(snapshot: snapshot, available: available, date: date, darkSurface: true)
    }
}
