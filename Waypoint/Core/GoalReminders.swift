import Foundation
import Observation
@preconcurrency import UserNotifications

enum GoalReminderState: String, Sendable {
    case off, pending, scheduled, permissionNeeded, denied, past, failed
    var title: String {
        switch self {
        case .off: "알림 꺼짐"
        case .pending: "알림 설정 중"
        case .scheduled: "시작 알림 예약됨"
        case .permissionNeeded: "알림 권한 필요"
        case .denied: "설정에서 알림 허용 필요"
        case .past: "시작 시각 지남"
        case .failed: "알림 예약 실패"
        }
    }
}

enum GoalScheduleValidation {
    /// An unchanged reminder may already have fired while the rest of a goal is edited.
    static func canSave(start: Date?, reminderEnabled: Bool, existingStart: Date?, existingReminderEnabled: Bool, at date: Date = .now) -> Bool {
        guard reminderEnabled, let start else { return true }
        return start > date || (existingReminderEnabled && start == existingStart)
    }
}

struct GoalReminderPlan: Sendable, Equatable {
    let goalID: UUID
    let title: String
    let date: Date
    static let prefix = "waypoint.goal-start."
    var identifier: String { Self.prefix + goalID.uuidString }
    var url: URL { URL(string: "waypoint://goal/\(goalID.uuidString)")! }
    func request(calendar: Calendar = .current) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "시작 알림"
        content.body = title
        content.sound = .default
        content.threadIdentifier = "waypoint.goals"
        content.userInfo = ["goalID": goalID.uuidString, "url": url.absoluteString, "scheduledAt": date.timeIntervalSince1970]
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        components.timeZone = calendar.timeZone
        return UNNotificationRequest(identifier: identifier, content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
    }
    static func goalID(from url: URL) -> UUID? {
        guard url.scheme == "waypoint", url.host == "goal", url.pathComponents.count == 2 else { return nil }
        return UUID(uuidString: url.lastPathComponent)
    }
}
struct GoalReminderOutcome: Sendable {
    var states: [UUID: GoalReminderState]
    var notice: String?
}
protocol GoalReminderClient: Sendable {
    func synchronize(plans: [GoalReminderPlan], requestPermission: Bool, at date: Date) async -> GoalReminderOutcome
}

struct SystemGoalReminderClient: GoalReminderClient {
    // Notification objects stay inside this task; only Sendable plans/results cross actors.
    @concurrent func synchronize(plans: [GoalReminderPlan], requestPermission: Bool, at date: Date) async -> GoalReminderOutcome {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let delivered = await center.deliveredNotifications()
        let future = plans.filter { $0.date > date }.sorted { $0.date < $1.date }
        let wanted = Set(future.map(\.identifier)), retained = Set(plans.map(\.identifier))
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(GoalReminderPlan.prefix) && !wanted.contains($0) })
        center.removeDeliveredNotifications(withIdentifiers: delivered.map { $0.request.identifier }.filter { $0.hasPrefix(GoalReminderPlan.prefix) && !retained.contains($0) })
        var states = Dictionary(uniqueKeysWithValues: plans.filter { $0.date <= date }.map { ($0.goalID, GoalReminderState.past) })
        guard !future.isEmpty else { return .init(states: states) }
        var authorization = await center.notificationSettings().authorizationStatus
        if authorization == .notDetermined && requestPermission {
            do { _ = try await center.requestAuthorization(options: [.alert, .sound]) }
            catch {
                for plan in future { states[plan.goalID] = .failed }
                return .init(states: states, notice: "목표는 저장했지만 알림 권한을 확인하지 못했습니다. \(error.localizedDescription)")
            }
            authorization = await center.notificationSettings().authorizationStatus
        }
        guard authorization == .authorized || authorization == .provisional || authorization == .ephemeral else {
            for plan in future { states[plan.goalID] = authorization == .denied ? .denied : .permissionNeeded }
            center.removePendingNotificationRequests(withIdentifiers: Array(wanted))
            return .init(states: states, notice: "목표와 시작 시각은 저장했습니다. 시작 알림을 받으려면 iPhone 설정에서 Waypoint의 알림을 허용해 주세요.")
        }
        var failed = false
        for plan in future {
            if let existing = pending.first(where: { $0.identifier == plan.identifier }),
               existing.content.userInfo["scheduledAt"] as? Double == plan.date.timeIntervalSince1970,
               existing.content.body == plan.title { continue }
            do { try await center.add(plan.request()) }
            catch { states[plan.goalID] = .failed; failed = true }
        }
        let confirmed = Set(await center.pendingNotificationRequests().map(\.identifier))
        for plan in future {
            if states[plan.goalID] != .failed { states[plan.goalID] = confirmed.contains(plan.identifier) ? .scheduled : .failed }
            if states[plan.goalID] == .failed { failed = true }
        }
        return .init(states: states, notice: failed ? "목표는 저장했지만 일부 시작 알림을 예약하지 못했습니다. 알림 설정과 예약 개수를 확인한 뒤 다시 저장해 주세요." : nil)
    }
}

@MainActor @Observable final class GoalNavigation {
    static let shared = GoalNavigation()
    var requestedGoalID: UUID?
    var requestedFocusHome = false
    var requestedSessionID: UUID?
    var focusNotice: String?
    func open(_ url: URL) {
        if url.scheme == "waypoint", url.host == "start" { requestedSessionID = nil; requestedFocusHome = true; return }
        if url.scheme == "waypoint", url.host == "focus", let id = UUID(uuidString: url.lastPathComponent) {
            requestedSessionID = id; requestedFocusHome = true; return
        }
        if let id = GoalReminderPlan.goalID(from: url) { requestedGoalID = id }
    }
}

final class GoalNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = GoalNotificationDelegate()
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        if notification.request.identifier == FocusEndAlertPlan.identifier,
           let raw = notification.request.content.userInfo["sessionID"] as? String, let id = UUID(uuidString: raw) {
            await MainActor.run { FocusCompletionFeedback.shared.notify(sessionID: id) }
            return [.banner, .list]
        }
        return [.banner, .list, .sound]
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let raw = response.notification.request.content.userInfo["url"] as? String,
              let url = URL(string: raw), url.scheme == "waypoint",
              GoalReminderPlan.goalID(from: url) != nil || (url.host == "focus" && UUID(uuidString: url.lastPathComponent) != nil) else { return }
        await MainActor.run { GoalNavigation.shared.open(url) }
    }
}
