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
    static var empty: Self { .init(goal: "아직 여정이 없습니다", station: "목표를 만들어 출발하세요", segment: "Stay on Track.", progress: 0, focusedSeconds: 0, todaySeconds: 0, generatedAt: .now) }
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
