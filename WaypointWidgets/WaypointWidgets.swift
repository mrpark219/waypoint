import SwiftUI
import WidgetKit
import ActivityKit

@main struct WaypointWidgetBundle: WidgetBundle {
    var body: some Widget { JourneyWidget(); TodayWidget(); LockFocusWidget(); FocusLiveActivity() }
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
        }.configurationDisplayName("집중 기록").description("집중 시간과 목표 진행률")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WaypointToday", provider: JourneyProvider()) { entry in
            SnapshotWidgetView(entry: entry, today: true).containerBackground(.fill.tertiary, for: .widget)
        }.configurationDisplayName("오늘 집중").description("오늘 집중 시간 · 홈 화면 및 StandBy")
            .supportedFamilies([.systemSmall])
    }
}
struct SnapshotWidgetView: View {
    let entry: SnapshotEntry
    let today: Bool
    var body: some View {
        Group {
            if today {
                TodayFocusWidgetContent(seconds: available ? currentToday : nil)
            } else {
                JourneyFocusWidgetContent(snapshot: entry.snapshot, available: available)
            }
        }.widgetURL(URL(string: "waypoint://start"))
    }
    private var available: Bool { entry.shared && !entry.failed }
    private var currentToday: Double {
        Calendar.current.isDate(entry.snapshot.generatedAt, inSameDayAs: entry.date) ? entry.snapshot.todaySeconds : 0
    }
}

struct LockFocusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WaypointLockFocus", provider: JourneyProvider()) { entry in
            LockWidgetEntryView(entry: entry)
        }.configurationDisplayName("오늘 집중").description("잠금 화면의 집중 시간")
            .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
private struct LockWidgetEntryView: View {
    let entry: SnapshotEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        LockFocusWidgetContent(family: family, seconds: entry.shared && !entry.failed ? (Calendar.current.isDate(entry.snapshot.generatedAt, inSameDayAs: entry.date) ? entry.snapshot.todaySeconds : 0) : nil)
            .containerBackground(.fill.tertiary, for: .widget)
            .widgetURL(URL(string: "waypoint://start"))
    }
}

struct FocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusAttributes.self) { context in
            LiveJourneyView(state: context.state, stale: context.isStale)
                .activityBackgroundTint(WaypointStyle.liveBackground)
                .activitySystemActionForegroundColor(.white)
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
            .keylineTint(WaypointStyle.mint)
        }
    }
}
