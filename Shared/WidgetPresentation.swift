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
        GeometryReader { proxy in
            VStack(alignment: .leading, spacing: 6) {
                Text("오늘 집중").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
                Text(minutes).font(.system(size: min(56, proxy.size.height * 0.43), weight: .light, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).widgetAccentable()
                if seconds == nil { Text("앱 열어 연결").font(.system(size: 11)).foregroundStyle(.secondary) }
                else if seconds == 0 { Label("집중 시작", systemImage: "play.fill").font(.system(size: 12, weight: .medium)).foregroundStyle(WaypointStyle.accent) }
                else { Text("분").font(.system(size: 12)).foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }.foregroundStyle(Color.primary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(seconds == nil ? "앱을 열어 위젯 연결" : "오늘 집중 \(minutes)분. 집중 시작")
    }
}

struct JourneyFocusWidgetContent: View {
    let snapshot: WidgetSnapshot
    let available: Bool
    var date: Date = .now
    var darkSurface = false
    var currentSessionOnly = false
    private var primary: Color { darkSurface ? .white : .primary }
    private var secondary: Color { darkSurface ? .white.opacity(0.6) : .secondary }
    private var accent: Color { darkSurface ? WaypointStyle.accentOnDark : WaypointStyle.accent }
    var body: some View {
        GeometryReader { proxy in
            let active = available && snapshot.isFocusing(at: date)
            let wide = proxy.size.width > 220
            let compactHeight = proxy.size.height < 120
            let distinctStation = snapshot.station != snapshot.goal && !snapshot.station.isEmpty
            let showStationFirst = distinctStation && (currentSessionOnly || darkSurface || !wide)
            let paused = snapshot.sessionStatus == "paused"
            VStack(alignment: .leading, spacing: compactHeight ? 4 : 6) {
                if active {
                    HStack(spacing: 5) {
                        Group {
                            if !showStationFirst && paused {
                                Image(systemName: "pause.fill")
                            } else if !showStationFirst && !currentSessionOnly {
                                ExpressTrainIcon(width: 17)
                            }
                        }.foregroundStyle(accent)
                        Text(showStationFirst ? snapshot.station : snapshot.goal)
                            .lineLimit(wide || showStationFirst ? 2 : 1)
                            .minimumScaleFactor(showStationFirst ? 0.75 : 1)
                            .fixedSize(horizontal: false, vertical: showStationFirst)
                            .truncationMode(.tail)
                    }.font(.system(size: 13, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 5) {
                        if showStationFirst && paused {
                            Image(systemName: "pause.fill")
                                .font(.system(size: 12, weight: .semibold)).foregroundStyle(accent)
                        }
                        if snapshot.sessionStatus == "running", let start = snapshot.sessionStart, let end = snapshot.sessionEnd {
                            FocusMinuteCountdown(start: start, end: end)
                        } else { Text(FocusFormat.minutes(snapshot.remaining(at: date))) }
                    }.font(.system(size: min(darkSurface ? 28 : 34, proxy.size.height * (compactHeight ? 0.22 : 0.28)),
                                   weight: .light, design: .rounded))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).layoutPriority(1)
                    Spacer(minLength: 0)
                    if currentSessionOnly {
                        LiveTrainProgress(timerRange: timerRange, progress: snapshot.trainProgress(at: date), darkSurface: darkSurface)
                    } else {
                        JourneyTrainTrack(progress: snapshot.trainProgress(at: date), darkSurface: darkSurface)
                    }
                    if distinctStation && !compactHeight && (!wide || proxy.size.height >= 145) {
                        Text(showStationFirst ? snapshot.goal : snapshot.station)
                            .font(.system(size: 11)).foregroundStyle(secondary).lineLimit(1)
                    }
                } else if currentSessionOnly && available {
                    Text("현재 집중").font(.system(size: 12, weight: .medium)).foregroundStyle(secondary)
                    Spacer(minLength: 0)
                    Text("진행 중인 집중 없음").font(.system(size: 15, weight: .semibold)).lineLimit(2)
                    Spacer(minLength: 0)
                    Label("집중 시작", systemImage: "play.fill")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(accent)
                } else {
                    Text(available ? "오늘 집중" : "위젯 연결").font(.system(size: 12, weight: .medium)).foregroundStyle(secondary).lineLimit(1)
                    Spacer(minLength: 0)
                    if available {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\(max(0, Int(snapshot.today(at: date) / 60)))")
                                .font(.system(size: min(42, proxy.size.height * 0.36), weight: .light, design: .rounded)).monospacedDigit()
                                .lineLimit(1).minimumScaleFactor(0.5)
                            Text("분").font(.system(size: 12)).foregroundStyle(secondary)
                        }
                    }
                    Spacer(minLength: 0)
                    Label(available ? "집중 시작" : "앱 열기", systemImage: "play.fill")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(accent).lineLimit(1)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }.foregroundStyle(primary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(available && snapshot.isFocusing(at: date)
                                ? "\(snapshot.sessionStatus == "paused" ? "일시정지, " : "")\(snapshot.goal), \(snapshot.station), 남은 시간 \(FocusFormat.minutes(snapshot.remaining(at: date)))"
                                : available ? (currentSessionOnly ? "진행 중인 집중 없음, 집중 시작" : "오늘 집중 \(Int(snapshot.today(at: date) / 60))분, 집중 시작") : "앱을 열어 위젯 연결")
    }

    private var timerRange: ClosedRange<Date>? {
        guard snapshot.sessionStatus == "running", let start = snapshot.sessionStart,
              let end = snapshot.sessionEnd, start < end else { return nil }
        return start...end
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
