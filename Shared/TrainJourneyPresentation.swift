import SwiftUI

struct FocusMinuteCountdown: View {
    let start: Date
    let end: Date
    var body: some View {
        Text(.currentDate, format: .timer(countingDownIn: start..<max(start.addingTimeInterval(0.001), end),
                                          showsHours: false, maxFieldCount: 1, maxPrecision: .seconds(60)).locale(Locale(identifier: "ko_KR")))
            .environment(\.locale, Locale(identifier: "ko_KR"))
    }
}

struct JourneyTrainTrack: View {
    let progress: Double
    var darkSurface = false
    var large = false
    var body: some View {
        GeometryReader { proxy in
            let radius: CGFloat = large ? 22 : 14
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
                Image(systemName: "tram.fill").font(.system(size: large ? 20 : 13, weight: .medium))
                    .foregroundStyle(darkSurface ? Color.black : Color.white)
                    .frame(width: radius * 2, height: radius * 2).background(accent, in: Circle())
                    .position(x: x, y: middle)
            }
        }.frame(height: large ? 48 : 32).accessibilityHidden(true)
    }
}

struct StandbyFocusWidgetContent: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let available: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(available ? snapshot.goal : "앱 열기")
                .font(.headline).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if available, snapshot.sessionStatus == "running" || snapshot.sessionStatus == "paused" {
                Group {
                    if snapshot.sessionStatus == "running", let start = snapshot.sessionStart, let end = snapshot.sessionEnd {
                        FocusMinuteCountdown(start: start, end: end)
                    } else { Text("\(max(0, Int(ceil(snapshot.remaining(at: date) / 60))))분") }
                }
                    .font(.system(size: 38, weight: .light, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                if snapshot.sessionStatus == "paused" { Text("일시정지").font(.caption).foregroundStyle(.secondary) }
            } else {
                Text("\(max(0, Int(snapshot.today(at: date) / 60)))분")
                    .font(.system(size: 38, weight: .light, design: .rounded)).monospacedDigit()
                Text("오늘 집중").font(.caption).foregroundStyle(.secondary)
            }
            JourneyTrainTrack(progress: available ? snapshot.trainProgress(at: date) : 0, darkSurface: true)
        }.foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
