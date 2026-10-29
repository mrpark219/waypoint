import Foundation
import SwiftData

enum StationState: String, Codable, CaseIterable {
    case waiting, traveling, arrived, completed
    var title: String {
        switch self {
        case .waiting: "대기"
        case .traveling: "진행 중"
        case .arrived: "도착"
        case .completed: "완료"
        }
    }
}

enum SessionState: String, Codable {
    case running, paused, completed, stopped, cancelled
    var isActive: Bool { self == .running || self == .paused }
}

@Model final class Goal {
    var id: UUID = UUID()
    var title: String = ""
    var notes: String = ""
    var iconName: String = "flag.fill"
    var tagsData: Data = Data()
    var createdAt: Date = Date()
    var sortOrder: Int = 0
    var status: String = "active"
    var plannedStartAt: Date?
    var startReminderEnabled: Bool = false
    var reminderStateRaw: String = "off"
    @Relationship(deleteRule: .cascade, inverse: \Station.goal)
    var stations: [Station] = []

    init(title: String, notes: String = "", sortOrder: Int = 0) {
        self.title = title
        self.notes = notes
        self.sortOrder = sortOrder
    }
    var tags: [String] {
        get { FocusTags.decode(tagsData) }
        set { tagsData = FocusTags.encode(newValue) }
    }
    var reminderState: GoalReminderState {
        get { GoalReminderState(rawValue: reminderStateRaw) ?? .off }
        set { reminderStateRaw = newValue.rawValue }
    }
    var orderedStations: [Station] { stations.sorted { $0.sortOrder < $1.sortOrder } }
    var targetSeconds: TimeInterval { stations.reduce(0) { $0 + $1.targetSeconds } }
    func focusedSeconds(at date: Date = .now) -> TimeInterval {
        stations.reduce(0) { $0 + $1.focusedSeconds(at: date) }
    }
    func progress(at date: Date = .now) -> Double {
        guard targetSeconds > 0 else { return 0 }
        return min(1, stations.reduce(0) { $0 + ($1.completedEarly ? $1.targetSeconds : min($1.targetSeconds, $1.focusedSeconds(at: date))) } / targetSeconds)
    }
    var currentStation: Station? { orderedStations.first { $0.state != .completed } }
    var isComplete: Bool { !stations.isEmpty && stations.allSatisfy { $0.state == .completed || $0.state == .arrived } }
    func reconcile(at date: Date = .now) {
        for station in stations {
            if station.completedEarly { station.state = .completed; continue }
            if station.focusedSeconds(at: date) >= station.targetSeconds {
                if station.state != .completed { station.state = .arrived }
            } else if station.state == .arrived || station.state == .completed {
                // Cancelling a restored overtime session may remove its provisional arrival credit.
                station.state = .traveling
            }
        }
        status = isComplete ? "completed" : "active"
    }
}

@Model final class Station {
    var id: UUID = UUID()
    var name: String = ""
    var sortOrder: Int = 0
    var targetSeconds: TimeInterval = 1500
    var stateRaw: String = StationState.waiting.rawValue
    var completedEarly: Bool = false
    var goal: Goal?
    @Relationship(deleteRule: .cascade, inverse: \FocusSession.station)
    var sessions: [FocusSession] = []

    init(name: String, targetSeconds: TimeInterval, sortOrder: Int = 0) {
        self.name = name
        self.targetSeconds = max(60, targetSeconds)
        self.sortOrder = sortOrder
    }
    var state: StationState {
        get { StationState(rawValue: stateRaw) ?? .waiting }
        set { stateRaw = newValue.rawValue }
    }
    func focusedSeconds(at date: Date = .now) -> TimeInterval {
        sessions.reduce(0) { $0 + ($1.state == .cancelled ? 0 : $1.elapsed(at: date)) }
    }
    func progress(at date: Date = .now) -> Double { completedEarly ? 1 : min(1, focusedSeconds(at: date) / targetSeconds) }
    func remaining(at date: Date = .now) -> TimeInterval { max(0, targetSeconds - focusedSeconds(at: date)) }
}

struct FocusSpan: Codable {
    var start: Date
    var end: Date
}

@Model final class FocusSession {
    var id: UUID = UUID()
    var station: Station?
    var goalTitle: String = ""
    var stationTitle: String = ""
    var tagsData: Data = Data()
    var startedAt: Date = Date()
    var endedAt: Date?
    var activeSince: Date?
    var accumulatedSeconds: TimeInterval = 0
    var spansData: Data = Data()
    var plannedSeconds: TimeInterval = 1500
    var isExtraFocus: Bool = false
    var stateRaw: String = SessionState.running.rawValue

    init(station: Station? = nil, duration: TimeInterval, at date: Date = .now) {
        self.station = station
        self.goalTitle = station?.goal?.title ?? ""
        self.stationTitle = station?.name ?? ""
        self.tags = station?.goal?.tags ?? []
        self.plannedSeconds = min(8 * 3600, max(station == nil ? 60 : 0.001, duration))
        self.startedAt = date
        self.activeSince = date
    }
    var tags: [String] {
        get { FocusTags.decode(tagsData) }
        set { tagsData = FocusTags.encode(newValue) }
    }
    var displayGoal: String { station?.goal?.title ?? (goalTitle.isEmpty ? "자유 집중" : goalTitle) }
    var displayStation: String { station?.name ?? stationTitle }
    var state: SessionState {
        get { SessionState(rawValue: stateRaw) ?? .cancelled }
        set { stateRaw = newValue.rawValue }
    }
    func elapsed(at date: Date = .now) -> TimeInterval {
        guard state != .cancelled else { return 0 }
        let running = state == .running ? max(0, date.timeIntervalSince(activeSince ?? date)) : 0
        return min(plannedSeconds, max(0, accumulatedSeconds + running))
    }
    func remaining(at date: Date = .now) -> TimeInterval { max(0, plannedSeconds - elapsed(at: date)) }
    func projectedEnd(at date: Date = .now) -> Date {
        if state == .running, let activeSince { return activeSince.addingTimeInterval(max(0, plannedSeconds - accumulatedSeconds)) }
        return date.addingTimeInterval(remaining(at: date))
    }
    private func recordSpan(at date: Date) {
        guard let activeSince else { return }
        let end = max(activeSince, min(date, projectedEnd(at: date)))
        var spans = (try? JSONDecoder().decode([FocusSpan].self, from: spansData)) ?? []
        spans.append(FocusSpan(start: activeSince, end: end))
        spansData = (try? JSONEncoder().encode(spans)) ?? spansData
    }
    func pause(at date: Date = .now) {
        guard state == .running else { return }
        recordSpan(at: date)
        accumulatedSeconds = elapsed(at: date)
        activeSince = nil
        state = .paused
    }
    func resume(at date: Date = .now) {
        guard state == .paused else { return }
        activeSince = date
        state = .running
    }
    // A final session is immutable: repeated finish calls cannot credit time twice.
    func finish(at date: Date = .now, cancelled: Bool = false) {
        guard state.isActive else { return }
        let seconds = elapsed(at: date)
        let effectiveEnd = state == .running && seconds >= plannedSeconds ? projectedEnd(at: date) : date
        if !cancelled { recordSpan(at: date) }
        accumulatedSeconds = cancelled ? 0 : seconds
        activeSince = nil
        endedAt = effectiveEnd
        state = cancelled ? .cancelled : (seconds >= plannedSeconds ? .completed : .stopped)
    }
    func focusedSeconds(on day: Date, calendar: Calendar = .current, at date: Date = .now) -> TimeInterval {
        guard state != .cancelled, let interval = calendar.dateInterval(of: .day, for: day) else { return 0 }
        var spans = (try? JSONDecoder().decode([FocusSpan].self, from: spansData)) ?? []
        if state == .running, let activeSince {
            spans.append(.init(start: activeSince, end: max(activeSince, min(date, projectedEnd(at: date)))))
        }
        return spans.reduce(0) { total, span in
            total + max(0, min(span.end, interval.end).timeIntervalSince(max(span.start, interval.start)))
        }
    }
}
