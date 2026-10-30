import SwiftUI
import WidgetKit

/// Shared by the widget extension and the explicitly labeled design preview.
enum WaypointStyle {
    static let liveBackground = Color(.systemBackground)
    static let widgetBackground = Color(.systemBackground)
    static let standbyBackground = Color(red: 0.035, green: 0.065, blue: 0.11)
    static let accentOnDark = Color(red: 121 / 255, green: 191 / 255, blue: 255 / 255)
    static let accent = Color(red: 22 / 255, green: 119 / 255, blue: 210 / 255)
}

struct TodayFocusWidgetContent: View {
    let seconds: Double?
    private var minutes: String { seconds.map { String(max(0, Int($0 / 60))) } ?? "—" }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("오늘", systemImage: "timer").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text(minutes).font(.system(size: 60, weight: .light, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                .widgetAccentable()
            Text(seconds == nil ? "연결 필요" : "분 집중").font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).foregroundStyle(Color.primary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(seconds == nil ? "집중 기록 연결 필요" : "오늘 집중 \(minutes)분")
    }
}

struct JourneyFocusWidgetContent: View {
    let snapshot: WidgetSnapshot
    let available: Bool
    var date: Date = .now
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("집중", systemImage: "tram.fill").font(.caption).foregroundStyle(.secondary)
            Text(available ? snapshot.goal : "연결 필요").font(.headline).lineLimit(2)
            Spacer(minLength: 0)
            if available {
                if snapshot.sessionStatus == "running" || snapshot.sessionStatus == "paused" {
                    Group {
                        if snapshot.sessionStatus == "running", let start = snapshot.sessionStart, let end = snapshot.sessionEnd {
                            FocusMinuteCountdown(start: start, end: end)
                        } else { Text("\(Int(ceil(snapshot.remaining(at: date) / 60)))분") }
                    }.font(.title2.weight(.medium)).monospacedDigit()
                } else { Text(FocusFormat.duration(snapshot.focusedSeconds)).font(.title3.weight(.medium)).monospacedDigit() }
                JourneyTrainTrack(progress: snapshot.trainProgress(at: date))
                if snapshot.station != snapshot.goal { Text(snapshot.station).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).foregroundStyle(Color.primary)
    }
}

struct LockFocusWidgetContent: View {
    let family: WidgetFamily
    let seconds: Double?
    private var minutes: String { seconds.map { String(max(0, Int($0 / 60))) } ?? "—" }
    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Text(minutes).font(.system(size: 23, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                        Text("분").font(.system(size: 10, weight: .medium))
                    }.padding(5)
                }
            case .accessoryInline:
                Label(seconds == nil ? "기록 연결 필요" : "오늘 \(minutes)분", systemImage: "timer")
            default:
                VStack(alignment: .leading, spacing: 4) {
                    Label("오늘 집중", systemImage: "timer").font(.caption.weight(.medium))
                    Text(seconds == nil ? "—" : "\(minutes)분").font(.title2.weight(.semibold)).monospacedDigit().lineLimit(1)
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }.widgetAccentable()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(seconds == nil ? "집중 기록 연결 필요" : "오늘 집중 \(minutes)분")
    }
}
