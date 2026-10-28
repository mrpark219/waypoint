import SwiftUI
import WidgetKit
import ActivityKit

@main struct WaypointWidgetBundle: WidgetBundle {
    var body: some Widget { JourneyWidget(); TodayWidget(); FocusLiveActivity() }
}

struct SnapshotEntry: TimelineEntry {
    var date: Date
    var snapshot: WidgetSnapshot
    var shared: Bool
    var failed: Bool = false
}
struct JourneyProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry { .init(date: .now, snapshot: .empty, shared: true) }
    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) { completion(load()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let entry = load()
        var entries = [entry]
        if let nextDay = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: entry.date)) {
            var midnight = entry
            midnight.date = nextDay
            midnight.snapshot.todaySeconds = 0
            entries.append(midnight)
        }
        completion(Timeline(entries: entries, policy: .after(.now.addingTimeInterval(30 * 60))))
    }
    func load() -> SnapshotEntry {
        guard let url = SnapshotStore.sharedURL else { return .init(date: .now, snapshot: .empty, shared: false) }
        do { return .init(date: .now, snapshot: try SnapshotStore.read(from: url), shared: true) }
        catch {
            return .init(date: .now, snapshot: .empty, shared: true, failed: true)
        }
    }
}
struct JourneyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WaypointJourney", provider: JourneyProvider()) { entry in
            SnapshotWidgetView(entry: entry, today: false).containerBackground(.fill.tertiary, for: .widget)
        }.configurationDisplayName("나의 여정").description("목표 진행률과 다음 도착역을 확인하세요.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WaypointToday", provider: JourneyProvider()) { entry in
            SnapshotWidgetView(entry: entry, today: true).containerBackground(.fill.tertiary, for: .widget)
        }.configurationDisplayName("오늘의 집중").description("오늘의 집중 기록을 홈 화면과 스탠바이에서 확인하세요.")
            .supportedFamilies([.systemSmall])
    }
}
struct SnapshotWidgetView: View {
    let entry: SnapshotEntry
    let today: Bool
    @Environment(\.widgetFamily) private var family
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(today ? "오늘의 집중" : "Waypoint", systemImage: "tram.fill").font(.caption.bold()).foregroundStyle(.blue)
            if !entry.shared {
                Text("데이터 공유 설정 필요").font(.headline)
                Text("앱과 위젯의 App Groups를 설정하세요.").font(.caption).foregroundStyle(.secondary)
            } else if entry.failed {
                Text("앱에서 여정을 열어 주세요").font(.headline)
                Text("아직 공유 기록을 읽지 못했습니다.").font(.caption).foregroundStyle(.secondary)
            } else {
                Text(entry.snapshot.goal).font(.headline).lineLimit(2)
                if today {
                    Text(FocusFormat.duration(Calendar.current.isDate(entry.snapshot.generatedAt, inSameDayAs: entry.date) ? entry.snapshot.todaySeconds : 0)).font(.title2.bold())
                } else { Text(FocusFormat.duration(entry.snapshot.focusedSeconds)).font(.caption).foregroundStyle(.secondary) }
                ProgressView(value: entry.snapshot.progress).tint(.blue)
                if family == .systemMedium {
                    HStack {
                        Image(systemName: "circle.fill").font(.system(size: 6))
                        Rectangle().frame(height: 2).foregroundStyle(.blue.opacity(0.3))
                        Image(systemName: "tram.fill").foregroundStyle(.blue)
                        Rectangle().frame(height: 2).foregroundStyle(.blue.opacity(0.3))
                        Image(systemName: "mappin.circle.fill")
                    }
                    Text("\(entry.snapshot.segment) · 다음 역 \(entry.snapshot.station)").font(.caption).lineLimit(1)
                } else { Text(entry.snapshot.station).font(.caption).lineLimit(1) }
                Text("\(Int(entry.snapshot.progress * 100))% · \(entry.snapshot.generatedAt.formatted(date: .omitted, time: .shortened)) 기준")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(URL(string: "waypoint://journeys"))
    }
}

struct FocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusAttributes.self) { context in
            LiveJourneyView(state: context.state, stale: context.isStale)
                .activityBackgroundTint(Color(red: 0.035, green: 0.09, blue: 0.18))
                .activitySystemActionForegroundColor(.cyan)
                .widgetURL(URL(string: "waypoint://focus/\(context.attributes.sessionID.uuidString)"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    LiveStatusLabel(state: context.state, stale: context.isStale).font(.caption.weight(.semibold))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    LiveCountdown(state: context.state, stale: context.isStale, compact: true)
                        .font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    LiveExpandedDetails(state: context.state, stale: context.isStale)
                }
            } compactLeading: {
                LiveStatusSymbol(state: context.state, stale: context.isStale)
            } compactTrailing: {
                LiveCountdown(state: context.state, stale: context.isStale, compact: true)
                    .font(.caption2.weight(.semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7).frame(width: 52)
            } minimal: {
                LiveStatusSymbol(state: context.state, stale: context.isStale)
            }
            .widgetURL(URL(string: "waypoint://focus/\(context.attributes.sessionID.uuidString)"))
            .keylineTint(.cyan)
        }
    }
}
