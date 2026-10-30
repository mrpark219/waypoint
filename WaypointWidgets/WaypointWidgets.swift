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
        let entries = WidgetMinuteTimeline.dates(for: entry.snapshot, from: entry.date).map { date in
            SnapshotEntry(date: date, snapshot: entry.snapshot, shared: entry.shared, failed: entry.failed)
        }
        completion(Timeline(entries: entries, policy: .after(entry.date.addingTimeInterval(3600))))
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
            SnapshotWidgetView(entry: entry, today: false).containerBackground(WaypointStyle.widgetBackground, for: .widget)
        }.configurationDisplayName("집중 기록").description("집중 시간과 목표 진행률")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WaypointToday", provider: JourneyProvider()) { entry in
            SnapshotWidgetView(entry: entry, today: true).containerBackground(WaypointStyle.widgetBackground, for: .widget)
        }.configurationDisplayName("오늘 집중").description("오늘 집중 시간 · 홈 화면 및 StandBy")
            .supportedFamilies([.systemSmall])
    }
}
struct SnapshotWidgetView: View {
    let entry: SnapshotEntry
    let today: Bool
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    var body: some View {
        Group {
            if !showsBackground {
                StandbyFocusWidgetContent(snapshot: entry.snapshot, date: entry.date, available: available)
            } else if today {
                TodayFocusWidgetContent(seconds: available ? currentToday : nil)
            } else {
                JourneyFocusWidgetContent(snapshot: entry.snapshot, available: available, date: entry.date)
            }
        }.widgetURL(URL(string: "waypoint://start"))
    }
    private var available: Bool { entry.shared && !entry.failed }
    private var currentToday: Double {
        entry.snapshot.today(at: entry.date)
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
        LockFocusWidgetContent(family: family, seconds: entry.shared && !entry.failed ? (entry.snapshot.today(at: entry.date)) : nil)
            .containerBackground(WaypointStyle.widgetBackground, for: .widget)
            .widgetURL(URL(string: "waypoint://start"))
    }
}

struct FocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusAttributes.self) { context in
            FocusLiveActivitySurface(state: context.state, stale: context.isStale)
                .widgetURL(URL(string: "waypoint://focus/\(context.attributes.sessionID.uuidString)"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    LiveStatusLabel(state: context.state, stale: context.isStale).font(.caption.weight(.semibold)).lineLimit(1)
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
                    .font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7).frame(width: 52, alignment: .trailing)
            } minimal: {
                LiveStatusSymbol(state: context.state, stale: context.isStale)
            }
            .widgetURL(URL(string: "waypoint://focus/\(context.attributes.sessionID.uuidString)"))
            .keylineTint(WaypointStyle.accentOnDark)
        }
    }
}
