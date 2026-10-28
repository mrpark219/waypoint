import Foundation
import SwiftData
import Observation
import ActivityKit
import WidgetKit

@MainActor @Observable final class FocusCoordinator {
    private let context: ModelContext
    private let externalIntegration: Bool
    var active: FocusSession?
    var lastSession: FocusSession?
    var now: Date = .now
    var lastOutcome = "진행 중인 집중이 없습니다. 여정에서 새 운행을 시작하세요."
    var errorMessage: String?
    var activityMessage: String?
    var liveActivityCount = 0
    private var activityTask: Task<Void, Never>?

    init(context: ModelContext, externalIntegration: Bool = true) { self.context = context; self.externalIntegration = externalIntegration }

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
    /// The explicit boarding action departs and starts a session in one save.
    @discardableResult
    func board(station: Station, duration: TimeInterval, at date: Date = .now) -> Bool {
        guard active == nil, let goal = station.goal,
              station.state == .waiting || station.state == .traveling,
              (60...28800).contains(duration) else { return false }
        let ordered = goal.orderedStations
        guard let index = ordered.firstIndex(where: { $0.id == station.id }),
              ordered.prefix(index).allSatisfy({ $0.state == .arrived || $0.state == .completed }) else { return false }
        do {
            if try context.fetch(FetchDescriptor<FocusSession>()).contains(where: { $0.state.isActive }) {
                errorMessage = "이미 진행 중인 집중이 있습니다. 현재 운행으로 돌아가 주세요."; return false
            }
        } catch { errorMessage = "집중 기록을 확인하지 못했습니다: \(error.localizedDescription)"; return false }
        let session = FocusSession(station: station, duration: duration, at: date)
        guard save({
            for previous in ordered.prefix(index) { previous.state = .completed }
            station.state = .traveling
            context.insert(session)
        }) else { return false }
        now = date; active = session; lastSession = nil; publish(at: date)
        return true
    }
    func start(station: Station, duration: TimeInterval, at date: Date = .now) {
        guard active == nil, station.state == .traveling else { return }
        // Check persistent storage as well as the observable pointer.
        guard let sessions = try? context.fetch(FetchDescriptor<FocusSession>()), !sessions.contains(where: { $0.state.isActive }) else {
            errorMessage = "이미 진행 중인 집중 세션이 있습니다."; return
        }
        let session = FocusSession(station: station, duration: duration, at: date)
        if save({ context.insert(session) }) { now = date; active = session; publish(at: date) }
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
    private func recordOutcome(_ session: FocusSession) {
        let cancelled = session.state == .cancelled
        lastSession = session
        if cancelled { lastOutcome = "이번 집중은 취소했습니다. 이전에 쌓은 기록은 그대로 남아 있어요." }
        else if session.station?.goal?.isComplete == true { lastOutcome = "이 목표의 모든 역에 도착했어요. 지나온 집중을 간직하고, 다음 목표도 함께 이어가요." }
        else if session.station?.state == .arrived { lastOutcome = "이번 역에 도착했어요. 잠시 쉬고, 준비되면 다음 역으로 직접 출발하세요." }
        else { lastOutcome = "목적지에 한 걸음 더 가까워졌어요. 다음 집중도 이 역에서 이어갑니다." }
    }
    func tick(at date: Date = .now) {
        if active != nil { now = date }
        if let active, active.state == .running, active.remaining(at: date) <= 0 { finish(at: date) }
    }
    func content(for session: FocusSession, at date: Date = .now) -> FocusAttributes.ContentState {
        let station = session.station
        let ordered = station?.goal?.orderedStations ?? []
        let index = ordered.firstIndex { $0.id == station?.id } ?? 0
        let origin = index > 0 ? ordered[index - 1].name : "출발지"
        let remaining = session.remaining(at: date)
        return .init(goal: station?.goal?.title ?? "Waypoint", segment: "\(origin) → \(station?.name ?? "도착역")",
                     station: station?.name ?? "도착역", remainingSeconds: remaining,
                     timerStart: date.addingTimeInterval(-session.elapsed(at: date)), timerEnd: date.addingTimeInterval(remaining),
                     paused: session.state == .paused, finished: !session.state.isActive,
                     progress: station.map { min(1, $0.focusedSeconds(at: date) / $0.targetSeconds) } ?? 0,
                     sessionProgress: min(1, session.elapsed(at: date) / session.plannedSeconds),
                     sessionStatus: session.state.rawValue, focusedSeconds: session.elapsed(at: date))
    }
    func snapshot(at date: Date = .now) throws -> WidgetSnapshot {
        let goals = try context.fetch(FetchDescriptor<Goal>(sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.createdAt)]))
        let sessions = try context.fetch(FetchDescriptor<FocusSession>())
        let today = sessions.reduce(0) { $0 + $1.focusedSeconds(on: date, at: date) }
        guard let goal = active?.station?.goal ?? goals.first(where: { !$0.isComplete }) ?? goals.first else {
            var value = WidgetSnapshot.empty; value.todaySeconds = today; value.generatedAt = date; return value
        }
        let station = goal.currentStation
        return .init(goal: goal.title, station: station?.name ?? "목적지 도착", segment: station?.state.title ?? "완료",
                     progress: goal.progress(at: date), focusedSeconds: goal.focusedSeconds(at: date), todaySeconds: today, generatedAt: date)
    }
    func publish(at date: Date = .now, ending: FocusSession? = nil) {
        guard externalIntegration else { return }
        if let url = SnapshotStore.sharedURL {
            do { try SnapshotStore.write(snapshot(at: date), to: url); WidgetCenter.shared.reloadAllTimelines() }
            catch { errorMessage = "위젯 데이터를 저장하지 못했습니다: \(error.localizedDescription)" }
        }
        // Serialize ActivityKit transitions so rapid pause/resume/finish cannot reorder updates.
        let previous = activityTask
        let sessionID = active?.id
        let state = active.map { content(for: $0, at: date) }
        let finalID = ending?.id
        let finalState = ending.map { content(for: $0, at: date) }
        activityTask = Task { @MainActor in
            await previous?.value
            self.activityMessage = await ActivityDriver.synchronize(sessionID: sessionID, state: state, finalID: finalID, finalState: finalState)
            self.liveActivityCount = Activity<FocusAttributes>.activities.count
        }
    }
}

// ActivityKit objects stay in the concurrent task; only Sendable presentation values cross actors.
private enum ActivityDriver {
    @concurrent static func synchronize(sessionID: UUID?, state: FocusAttributes.ContentState?, finalID: UUID?, finalState: FocusAttributes.ContentState?) async -> String? {
        for activity in Activity<FocusAttributes>.activities where activity.attributes.sessionID != sessionID {
            var final = activity.attributes.sessionID == finalID ? (finalState ?? activity.content.state) : activity.content.state
            final.finished = true
            await activity.end(ActivityContent(state: final, staleDate: nil), dismissalPolicy: .after(.now.addingTimeInterval(60)))
        }
        guard let sessionID, let state else { return nil }
        let content = ActivityContent(state: state, staleDate: state.paused ? nil : state.timerEnd)
        if let existing = Activity<FocusAttributes>.activities.first(where: { $0.attributes.sessionID == sessionID && $0.activityState != .ended && $0.activityState != .dismissed }) {
            await existing.update(content)
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            do { _ = try Activity<FocusAttributes>.request(attributes: .init(sessionID: sessionID), content: content, pushType: nil) }
            catch { return "실시간 현황을 시작하지 못했습니다: \(error.localizedDescription)" }
        } else { return "실시간 현황이 꺼져 있습니다. 설정에서 Waypoint의 실시간 현황을 허용해 주세요." }
        return nil
    }
}
