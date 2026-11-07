import Foundation
import SwiftData
import Observation
import ActivityKit
import WidgetKit
import UserNotifications

@MainActor @Observable final class FocusCoordinator {
    private let context: ModelContext
    private let externalIntegration: Bool
    var isTimerPresented = false
    var active: FocusSession?
    var lastSession: FocusSession?
    var now: Date = .now
    var lastOutcome = ""
    var errorMessage: String?
    var activityMessage: String?
    var completionAlertMessage: String?
    #if DEBUG
    var completionAlertDiagnostics = ""
    #endif
    var appIsActive = true
    var liveActivityCount = 0
    private var publishedMinute: Int?
    private var lastActivityUpdate: Date?
    private var activityTask: Task<Void, Never>?
    private var reminderTask: Task<String?, Never>?
    private let reminderClient: any GoalReminderClient
    private let reminderIntegration: Bool
    private let endAlertClient: any FocusEndAlertClient
    private let endAlertIntegration: Bool
    private let completionFeedback: (any FocusCompletionFeedbackClient)?
    private var endAlertTask: Task<String?, Never>?
    private var endAlertRevision = 0

    init(context: ModelContext, externalIntegration: Bool = true, reminderClient: (any GoalReminderClient)? = nil, endAlertClient: (any FocusEndAlertClient)? = nil, completionFeedback: (any FocusCompletionFeedbackClient)? = nil) {
        self.context = context; self.externalIntegration = externalIntegration
        self.reminderClient = reminderClient ?? SystemGoalReminderClient()
        self.reminderIntegration = externalIntegration || reminderClient != nil
        self.endAlertClient = endAlertClient ?? SystemFocusEndAlertClient()
        self.endAlertIntegration = externalIntegration || endAlertClient != nil
        self.completionFeedback = completionFeedback ?? (externalIntegration ? FocusCompletionFeedback.shared : nil)
        #if DEBUG
        completionAlertDiagnostics = "integration:\(endAlertIntegration)"
        #endif
    }

    @discardableResult
    func save(_ action: () -> Void) -> Bool {
        action()
        do { try context.save(); return true }
        catch { context.rollback(); errorMessage = "저장하지 못했습니다. 다시 시도해 주세요. \(error.localizedDescription)"; return false }
    }
    func recover(at date: Date = .now) {
        now = date
        do {
            let sessions = try context.fetch(FetchDescriptor<FocusSession>(sortBy: [SortDescriptor(\.startedAt)]))
            let pending = sessions.filter { $0.state.isActive }
            guard save({
                // Keep only the earliest session if a previous interruption left conflicting sessions.
                for session in pending.dropFirst() { session.finish(at: session.startedAt, cancelled: true) }
                if let first = pending.first, first.remaining(at: date) <= 0 { first.finish(at: date) }
                for goal in (try? context.fetch(FetchDescriptor<Goal>())) ?? [] { goal.reconcile(at: date) }
            }) else { return }
            active = pending.first.flatMap { $0.state.isActive ? $0 : nil }
            let expired = pending.first.flatMap { $0.state.isActive ? nil : $0 }
            if let expired { recordOutcome(expired) }
            publish(at: date, ending: expired)
        } catch { errorMessage = "집중 기록을 복원하지 못했습니다: \(error.localizedDescription)" }
    }
    func openFocus(sessionID: UUID? = nil) {
        recover()
        if active != nil { isTimerPresented = true; return }
        guard let sessionID else { return }
        do {
            if let session = try context.fetch(FetchDescriptor<FocusSession>()).first(where: { $0.id == sessionID }) {
                recordOutcome(session); isTimerPresented = true
            }
        } catch { errorMessage = "집중 기록을 열지 못했습니다." }
    }
    func depart(_ station: Station) {
        guard active == nil, let goal = station.goal else { return }
        let ordered = goal.orderedStations
        guard let index = ordered.firstIndex(where: { $0.id == station.id }),
              ordered.prefix(index).allSatisfy({ $0.state == .arrived || $0.state == .completed }),
              station.state == .waiting else { return }
        if save({
            for previous in ordered.prefix(index) { previous.state = .completed }
            station.state = .traveling
            goal.reconcile()
        }) { publish() }
    }
    private func canStart() -> Bool {
        guard active == nil else { errorMessage = "현재 집중을 종료한 후 시작할 수 있습니다."; return false }
        do {
            guard try !context.fetch(FetchDescriptor<FocusSession>()).contains(where: { $0.state.isActive }) else {
                errorMessage = "진행 중인 집중이 있습니다."; return false
            }
            return true
        } catch { errorMessage = "기록을 확인하지 못했습니다. \(error.localizedDescription)"; return false }
    }
    @discardableResult
    func startFree(duration: TimeInterval, tags: [String] = [], at date: Date = .now) -> Bool {
        guard duration.isFinite, (60...28800).contains(duration) else {
            errorMessage = "집중 시간은 1~480분입니다."; return false
        }
        guard canStart() else { return false }
        let session = FocusSession(duration: duration, at: date)
        session.tags = tags
        guard save({ context.insert(session) }) else { return false }
        GoalNavigation.shared.focusNotice = nil
        now = date; active = session; lastSession = nil; publish(at: date, requestCompletionPermission: true)
        return true
    }
    /// The explicit boarding action departs and starts a session in one save.
    @discardableResult
    func board(station: Station, duration: TimeInterval, revisiting: Bool = false, tags: [String]? = nil, at date: Date = .now) -> Bool {
        guard canStart() else { return false }
        guard let goal = station.goal, duration.isFinite, duration > 0, duration <= 28800 else { return false }
        let exactRemainder = abs(duration - station.remaining(at: date)) < 0.000001
        guard duration >= 60 || (!revisiting && exactRemainder) else { return false }
        let reached = station.state == .arrived || station.state == .completed
        guard revisiting ? reached : (station.state == .waiting || station.state == .traveling) else { return false }
        let ordered = goal.orderedStations
        guard let index = ordered.firstIndex(where: { $0.id == station.id }),
              ordered.prefix(index).allSatisfy({ $0.state == .arrived || $0.state == .completed }) else { return false }
        let session = FocusSession(station: station, duration: duration, at: date)
        session.isExtraFocus = revisiting
        session.tags = tags ?? goal.tags
        guard save({
            if !revisiting {
                for previous in ordered.prefix(index) { previous.state = .completed }
                station.state = .traveling
            }
            goal.startReminderEnabled = false
            goal.reminderState = .off
            context.insert(session)
        }) else { return false }
        GoalNavigation.shared.focusNotice = nil
        now = date; active = session; lastSession = nil; publish(at: date, requestCompletionPermission: true)
        return true
    }
    @discardableResult
    func boardRemaining(station: Station, tags: [String]? = nil, at date: Date = .now) -> Bool {
        board(station: station, duration: station.remaining(at: date), tags: tags, at: date)
    }
    func start(station: Station, duration: TimeInterval, at date: Date = .now) {
        guard station.state == .traveling else { return }
        _ = board(station: station, duration: duration, at: date)
    }
    @discardableResult
    func extendActive(minutes: Int, at date: Date = .now) -> Bool {
        guard (1...480).contains(minutes) else { return false }
        tick(at: date)
        guard let session = active, session.state.isActive else {
            errorMessage = "이미 끝난 집중은 변경하지 않습니다. 결과 화면에서 새 집중을 이어가 주세요."
            return false
        }
        let extra = Double(minutes) * 60
        guard session.plannedSeconds + extra <= 28800 else {
            errorMessage = "한 번의 집중은 최대 8시간입니다. 기록 후 새 집중을 시작해 주세요."; return false
        }
        if save({ session.plannedSeconds += extra }) { now = date; publish(at: date); return true }
        return false
    }
    @discardableResult
    func addStationTime(_ station: Station, minutes: Int) -> Bool {
        guard active == nil, (1...480).contains(minutes), station.targetSeconds + Double(minutes) * 60 <= 28800 else {
            errorMessage = "집중을 종료한 뒤 역의 목표 시간을 추가해 주세요. 한 역은 최대 480분입니다."; return false
        }
        if save({
            station.completedEarly = false
            station.targetSeconds += Double(minutes) * 60
            if station.remaining() > 0 { station.state = .waiting }
            station.goal?.reconcile()
        }) {
            if lastSession?.station?.id == station.id { lastOutcome = "목표 +\(minutes)분" }
            publish(); return true
        }
        return false
    }
    func pause(at date: Date = .now) {
        guard let active else { return }
        tick(at: date)
        guard active.state == .running else { return }
        if save({ active.pause(at: date) }) { publish(at: date) }
    }
    func resume(at date: Date = .now) {
        guard let active else { return }
        if save({ active.resume(at: date) }) { publish(at: date) }
    }
    func finish(cancelled: Bool = false, at date: Date = .now) {
        guard let session = active else { return }
        if save({
            session.finish(at: date, cancelled: cancelled)
            session.station?.goal?.reconcile(at: date)
        }) {
            recordOutcome(session)
            now = date; active = nil; publish(at: date, ending: session)
        }
    }
    @discardableResult
    func completeStation(_ station: Station, at date: Date = .now) -> Bool {
        guard let goal = station.goal, goal.boardingStation?.id == station.id else { return false }
        guard active == nil || active?.station?.id == station.id else {
            errorMessage = "현재 집중을 종료한 뒤 완료해 주세요."; return false
        }
        let session = active
        guard save({
            session?.finish(at: date)
            station.completedEarly = true; station.state = .completed
            goal.reconcile(at: date)
            if goal.isComplete { goal.startReminderEnabled = false; goal.reminderState = .off }
        }) else { return false }
        if let session { active = nil; recordOutcome(session) }
        now = date; publish(at: date, ending: session); return true
    }
    @discardableResult
    func completeGoal(_ goal: Goal, at date: Date = .now) -> Bool {
        guard active == nil || active?.station?.goal?.id == goal.id else {
            errorMessage = "현재 집중을 종료한 뒤 완료해 주세요."; return false
        }
        let session = active
        guard save({
            session?.finish(at: date)
            for station in goal.stations { station.completedEarly = true; station.state = .completed }
            goal.startReminderEnabled = false; goal.reminderState = .off
            goal.reconcile(at: date)
        }) else { return false }
        if let session { active = nil; recordOutcome(session) }
        now = date; publish(at: date, ending: session); return true
    }
    /// Preserve records by detaching them before the existing station cascade runs.
    @discardableResult
    func deleteGoal(_ goal: Goal) -> Bool {
        guard active?.station?.goal?.id != goal.id, !goal.stations.flatMap(\.sessions).contains(where: { $0.state.isActive }) else {
            errorMessage = "이 목표의 집중을 종료한 뒤 삭제해 주세요."; return false
        }
        guard save({
            for station in goal.stations {
                for session in station.sessions {
                    session.goalTitle = goal.title; session.stationTitle = station.name
                    session.station = nil
                }
                station.sessions = []
            }
            context.delete(goal)
        }) else { return false }
        publish(); return true
    }
    @discardableResult
    func deleteRecord(_ session: FocusSession) -> Bool {
        guard !session.state.isActive else { errorMessage = "진행 중인 기록은 삭제할 수 없습니다."; return false }
        let goal = session.station?.goal
        let station = session.station
        guard save({
            station?.sessions.removeAll { $0.id == session.id }
            session.station = nil
            context.delete(session)
            goal?.reconcile(at: now)
        }) else { return false }
        if lastSession?.id == session.id { lastSession = nil }
        publish(); return true
    }
    private func recordOutcome(_ session: FocusSession) {
        let cancelled = session.state == .cancelled
        lastSession = session
        if cancelled { lastOutcome = "취소됨" }
        else if session.station == nil { lastOutcome = "저장됨" }
        else if session.isExtraFocus { lastOutcome = "추가 집중 저장됨" }
        else if session.station?.goal?.isComplete == true { lastOutcome = "목표 완료" }
        else if session.station?.state == .arrived || session.station?.state == .completed { lastOutcome = "역 도착" }
        else { lastOutcome = "저장됨" }
    }
    func tick(at date: Date = .now) {
        now = date
        #if DEBUG
        if externalIntegration && ProcessInfo.processInfo.arguments.contains("-live-activity-testing") {
            liveActivityCount = Activity<FocusAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }.count
        }
        #endif
        if let active, active.state == .running {
            if active.remaining(at: date) <= 0 {
                let deadline = active.projectedEnd(at: date)
                finish(at: date)
                if active.state == .completed, appIsActive, date.timeIntervalSince(deadline) <= 2 {
                    completionFeedback?.notify(sessionID: active.id)
                }
            }
            else {
                let minute = Int(active.elapsed(at: date) / 60)
                if publishedMinute != minute {
                    publishedMinute = minute
                    publish(at: date)
                } else if externalIntegration, appIsActive, let lastActivityUpdate,
                          date.timeIntervalSince(lastActivityUpdate) >= 15 {
                    synchronizeActivity(at: date)
                }
            }
        }
    }
    func content(for session: FocusSession, at date: Date = .now) -> FocusAttributes.ContentState {
        let station = session.station
        let ordered = station?.goal?.orderedStations ?? []
        let index = ordered.firstIndex { $0.id == station?.id } ?? 0
        let origin = index > 0 ? ordered[index - 1].name : "출발지"
        let remaining = session.remaining(at: date)
        return .init(goal: station?.goal?.title ?? "자유 집중", segment: station.map { "\(origin) → \($0.name)" } ?? "\(Int(session.plannedSeconds / 60))분",
                     station: station?.name ?? "자유 집중", remainingSeconds: remaining,
                     timerStart: date.addingTimeInterval(-session.elapsed(at: date)), timerEnd: date.addingTimeInterval(remaining),
                     paused: session.state == .paused, finished: !session.state.isActive,
                     progress: station.map { $0.completedEarly ? 1 : min(1, $0.focusedSeconds(at: date) / $0.targetSeconds) } ?? min(1, session.elapsed(at: date) / session.plannedSeconds),
                     sessionProgress: min(1, session.elapsed(at: date) / session.plannedSeconds),
                     sessionStatus: session.state.rawValue, focusedSeconds: session.elapsed(at: date))
    }
    func snapshot(at date: Date = .now) throws -> WidgetSnapshot {
        var value = try baseSnapshot(at: date)
        if let session = active {
            value.sessionID = session.id
            value.sessionStart = date.addingTimeInterval(-session.elapsed(at: date))
            value.sessionEnd = session.projectedEnd(at: date)
            value.sessionStatus = session.state.rawValue
            value.sessionProgress = session.elapsed(at: date) / session.plannedSeconds
            value.sessionRemaining = session.remaining(at: date)
        }
        return value
    }
    private func baseSnapshot(at date: Date) throws -> WidgetSnapshot {
        let goals = try context.fetch(FetchDescriptor<Goal>(sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.createdAt)]))
        let sessions = try context.fetch(FetchDescriptor<FocusSession>())
        let today = sessions.reduce(0) { $0 + $1.focusedSeconds(on: date, at: date) }
        if let session = active, session.station == nil {
            return .init(goal: "자유 집중", station: "\(Int(session.plannedSeconds / 60))분", segment: session.state == .paused ? "일시정지" : "집중 중",
                         progress: session.elapsed(at: date) / session.plannedSeconds, focusedSeconds: session.elapsed(at: date), todaySeconds: today, generatedAt: date)
        }
        guard let goal = active?.station?.goal ?? goals.first(where: { !$0.isComplete }) ?? goals.first else {
            if let session = sessions.filter({ $0.station == nil && !$0.state.isActive && $0.state != .cancelled }).max(by: { $0.startedAt < $1.startedAt }) {
                return .init(goal: session.displayGoal, station: session.displayStation.isEmpty ? "\(Int(session.plannedSeconds / 60))분" : session.displayStation, segment: "저장됨", progress: session.elapsed() / session.plannedSeconds,
                             focusedSeconds: session.elapsed(), todaySeconds: today, generatedAt: date)
            }
            var value = WidgetSnapshot.empty; value.todaySeconds = today; value.generatedAt = date; return value
        }
        let station = active?.station ?? goal.currentStation
        return .init(goal: goal.title, station: station?.name ?? "목적지 도착", segment: station?.state.title ?? "완료",
                     progress: goal.progress(at: date), focusedSeconds: goal.focusedSeconds(at: date), todaySeconds: today, generatedAt: date)
    }
    func publish(at date: Date = .now, ending: FocusSession? = nil, requestCompletionPermission: Bool = false) {
        if endAlertIntegration {
            Task { @MainActor [weak self] in _ = await self?.synchronizeEndAlert(requestPermission: requestCompletionPermission, at: date) }
        }
        if reminderIntegration { Task { @MainActor [weak self] in _ = await self?.synchronizeReminders() } }
        guard externalIntegration else { return }
        if let url = SnapshotStore.sharedURL {
            do { try SnapshotStore.write(snapshot(at: date), to: url); WidgetCenter.shared.reloadAllTimelines() }
            catch { errorMessage = "위젯 데이터를 저장하지 못했습니다: \(error.localizedDescription)" }
        }
        synchronizeActivity(at: date, ending: ending)
    }

    private func synchronizeActivity(at date: Date, ending: FocusSession? = nil) {
        lastActivityUpdate = date
        // Serialize ActivityKit transitions so rapid pause/resume/finish cannot reorder updates.
        let previous = activityTask
        let sessionID = active?.id
        let state = active.map { content(for: $0, at: date) }
        let finalID = ending?.id
        let finalState = ending.map { content(for: $0, at: date) }
        activityTask = Task { @MainActor in
            await previous?.value
            self.activityMessage = await ActivityDriver.synchronize(sessionID: sessionID, state: state, finalID: finalID, finalState: finalState)
            self.liveActivityCount = Activity<FocusAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }.count
        }
    }
    @discardableResult
    func synchronizeEndAlert(requestPermission: Bool = false, at date: Date = .now) async -> String? {
        guard endAlertIntegration else { return nil }
        #if DEBUG
        completionAlertDiagnostics = "scheduling"
        #endif
        endAlertRevision += 1
        let revision = endAlertRevision
        let previous = endAlertTask
        let plan = active.flatMap { session -> FocusEndAlertPlan? in
            guard session.state == .running else { return nil }
            return .init(sessionID: session.id, goal: session.displayGoal, end: session.projectedEnd(at: date))
        }
        let client = endAlertClient
        let task = Task { @MainActor in
            _ = await previous?.value
            return await client.synchronize(plan: plan, requestPermission: requestPermission, at: date)
        }
        endAlertTask = task
        let notice = await task.value
        if endAlertRevision == revision { completionAlertMessage = notice }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-completion-alert-testing") {
            let center = UNUserNotificationCenter.current()
            let status = await center.notificationSettings().authorizationStatus.rawValue
            let pending = await center.pendingNotificationRequests().filter { $0.identifier == FocusEndAlertPlan.identifier }.count
            if endAlertRevision == revision {
                completionAlertDiagnostics = "authorization:\(status) pending:\(pending) \(notice ?? "")"
            }
        }
        #endif
        return notice
    }
    @discardableResult
    func synchronizeReminders(requestPermission: Bool = false, at date: Date = .now) async -> String? {
        guard reminderIntegration else { return requestPermission ? "목표와 시작 시각은 저장했습니다. 테스트 모드에서는 시스템 알림을 예약하지 않습니다." : nil }
        let previous = reminderTask
        let task = Task { @MainActor [weak self] () -> String? in
            _ = await previous?.value
            guard let self else { return nil }
            do {
                let goals = try self.context.fetch(FetchDescriptor<Goal>())
                let plans = goals.compactMap { goal -> GoalReminderPlan? in
                    guard goal.startReminderEnabled, let start = goal.plannedStartAt else { return nil }
                    return .init(goalID: goal.id, title: goal.title, date: start)
                }
                let outcome = await self.reminderClient.synchronize(plans: plans, requestPermission: requestPermission, at: date)
                // Re-fetch after permission dialogs: a goal may have changed or been deleted while awaiting.
                let current = try self.context.fetch(FetchDescriptor<Goal>())
                var changed = false
                for goal in current {
                    let state: GoalReminderState
                    if !goal.startReminderEnabled { state = .off }
                    else if let sent = plans.first(where: { $0.goalID == goal.id }), sent.date == goal.plannedStartAt && sent.title == goal.title {
                        state = outcome.states[goal.id] ?? .failed
                    } else { continue }
                    if goal.reminderState != state { goal.reminderState = state; changed = true }
                }
                if changed { try self.context.save() }
                return outcome.notice
            } catch { return "목표는 저장했지만 시작 알림을 갱신하지 못했습니다. \(error.localizedDescription)" }
        }
        reminderTask = task
        return await task.value
    }

}

// ActivityKit objects stay in the concurrent task; only Sendable presentation values cross actors.
private enum ActivityDriver {
    @concurrent static func synchronize(sessionID: UUID?, state: FocusAttributes.ContentState?, finalID: UUID?, finalState: FocusAttributes.ContentState?) async -> String? {
        for activity in Activity<FocusAttributes>.activities where activity.attributes.sessionID != sessionID {
            var final = activity.attributes.sessionID == finalID ? (finalState ?? activity.content.state) : activity.content.state
            final.finished = true
            await activity.end(ActivityContent(state: final, staleDate: nil), dismissalPolicy: sessionID == nil ? .after(.now.addingTimeInterval(60)) : .immediate)
        }
        guard let sessionID, let state else { return nil }
        let content = ActivityContent(state: state, staleDate: state.paused ? nil : state.timerEnd)
        let matches = Activity<FocusAttributes>.activities.filter { $0.attributes.sessionID == sessionID && $0.activityState != .ended && $0.activityState != .dismissed }
        if let existing = matches.first {
            for duplicate in matches.dropFirst() { await duplicate.end(nil, dismissalPolicy: .immediate) }
            await existing.update(content)
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            do { _ = try Activity<FocusAttributes>.request(attributes: .init(sessionID: sessionID), content: content, pushType: nil) }
            catch { return "실시간 현황을 시작하지 못했습니다: \(error.localizedDescription)" }
        } else { return "실시간 현황이 꺼져 있습니다. 설정에서 Waypoint의 실시간 현황을 허용해 주세요." }
        return nil
    }
}
