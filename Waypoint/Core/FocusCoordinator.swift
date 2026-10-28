import Foundation
import SwiftData
import Observation
import ActivityKit
import WidgetKit

@MainActor @Observable final class FocusCoordinator {
    private let context: ModelContext
    private let externalIntegration: Bool
    var active: FocusSession?
    var now: Date = .now
    var lastOutcome = "진행 중인 집중이 없습니다. 여정에서 새 운행을 시작하세요."
    var errorMessage: String?
    var activityMessage: String?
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
            publish(at: date, ending: pending.first(where: { !$0.state.isActive }))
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
            lastOutcome = cancelled ? "이번 세션은 취소했으며 집중 시간에 포함하지 않았습니다." : "집중 기록을 저장했습니다. 다음 역으로는 직접 출발해 주세요."
            now = date; active = nil; publish(at: date, ending: session)
        }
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
                     progress: station.map { min(1, $0.focusedSeconds(at: date) / $0.targetSeconds) } ?? 0)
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
