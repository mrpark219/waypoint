import Foundation
import ActivityKit

struct FocusAttributes: ActivityAttributes, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        var goal: String
        var segment: String
        var station: String
        var remainingSeconds: Double
        var timerStart: Date
        var timerEnd: Date
        var paused: Bool
        var finished: Bool
        var progress: Double
        // Optional additions keep existing ActivityKit payloads decodable after an app update.
        var sessionProgress: Double? = nil
        var sessionStatus: String? = nil
        var focusedSeconds: Double? = nil
    }
    var sessionID: UUID
}

struct WidgetSnapshot: Codable, Equatable, Sendable {
    var goal: String
    var station: String
    var segment: String
    var progress: Double
    var focusedSeconds: Double
    var todaySeconds: Double
    var generatedAt: Date
    var sessionStart: Date? = nil
    var sessionEnd: Date? = nil
    var sessionStatus: String? = nil
    var sessionProgress: Double? = nil
    var sessionRemaining: Double? = nil
    var sessionID: UUID? = nil
    static var empty: Self { .init(goal: "기록 없음", station: "자유 집중", segment: "", progress: 0, focusedSeconds: 0, todaySeconds: 0, generatedAt: .now) }
}

extension WidgetSnapshot {
    func isFocusing(at date: Date) -> Bool {
        sessionStatus == "paused" || (sessionStatus == "running" && (sessionEnd ?? .distantPast) > date)
    }
    func remaining(at date: Date) -> Double {
        if sessionStatus == "running", let sessionEnd { return max(0, sessionEnd.timeIntervalSince(date)) }
        return max(0, sessionRemaining ?? 0)
    }
    func trainProgress(at date: Date) -> Double {
        if sessionStatus == "running", let sessionStart, let sessionEnd {
            return min(1, max(0, date.timeIntervalSince(sessionStart) / max(0.001, sessionEnd.timeIntervalSince(sessionStart))))
        }
        return min(1, max(0, sessionProgress ?? progress))
    }
    func today(at date: Date, calendar: Calendar = .current) -> Double {
        let base = calendar.isDate(generatedAt, inSameDayAs: date) ? todaySeconds : 0
        guard sessionStatus == "running", let sessionEnd else { return base }
        let start = max(generatedAt, calendar.startOfDay(for: date))
        return base + max(0, min(date, sessionEnd).timeIntervalSince(start))
    }
}

enum WidgetMinuteTimeline {
    static func dates(for snapshot: WidgetSnapshot, from date: Date, calendar: Calendar = .current) -> [Date] {
        var dates = [date]
        if snapshot.sessionStatus == "running", let end = snapshot.sessionEnd {
            let limit = min(end, date.addingTimeInterval(3600))
            var next = Date(timeIntervalSince1970: (floor(date.timeIntervalSince1970 / 60) + 1) * 60)
            while next <= limit { dates.append(next); next = next.addingTimeInterval(60) }
            if end <= date.addingTimeInterval(3600), end > date { dates.append(end) }
        }
        if let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) { dates.append(midnight) }
        return Set(dates).sorted()
    }
}

enum SnapshotStore {
    static var groupIdentifier: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "WaypointAppGroupIdentifier") as? String,
              value.hasPrefix("group."), !value.contains("$(") else { return nil }
        return value
    }
    static var sharedURL: URL? {
        guard let id = groupIdentifier else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)?.appendingPathComponent("waypoint-snapshot.json")
    }
    static func write(_ snapshot: WidgetSnapshot, to url: URL) throws {
        try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
    }
    static func read(from url: URL) throws -> WidgetSnapshot {
        try JSONDecoder().decode(WidgetSnapshot.self, from: Data(contentsOf: url))
    }
}

enum FocusFormat {
    static func minutes(_ seconds: Double) -> String { "\(Int(ceil(max(0, seconds) / 60)))분" }

    static func compactClock(_ seconds: Double) -> String {
        let value = max(0, Int(ceil(seconds)))
        return String(format: "%02d:%02d", value / 60, value % 60)
    }
    static func clock(_ seconds: Double) -> String {
        let value = max(0, Int(ceil(seconds)))
        return value >= 3600 ? String(format: "%d:%02d:%02d", value / 3600, value / 60 % 60, value % 60)
            : String(format: "%02d:%02d", value / 60, value % 60)
    }
    static func duration(_ seconds: Double) -> String {
        let minutes = max(0, Int(seconds / 60))
        return minutes >= 60 ? "\(minutes / 60)시간 \(minutes % 60)분" : "\(minutes)분"
    }
}
