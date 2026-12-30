import Testing
import SwiftData
import Foundation
import CoreGraphics
import UserNotifications
import AVFoundation
@testable import Waypoint

@Suite(.serialized) @MainActor
struct WaypointTests {
    private let base = Date(timeIntervalSince1970: 1_700_000_000)
    private func container(url: URL? = nil) throws -> ModelContainer {
        let schema = Schema([Item.self, Goal.self, Station.self, FocusSession.self])
        let config: ModelConfiguration
        if let url { config = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none) }
        else { config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none) }
        return try ModelContainer(for: schema, configurations: config)
    }
    private func journey(_ context: ModelContext) -> (Goal, Station, Station) {
        let goal = Goal(title: "Swift 배우기")
        let first = Station(name: "기초", targetSeconds: 120, sortOrder: 0)
        let second = Station(name: "완성", targetSeconds: 180, sortOrder: 1)
        context.insert(goal); context.insert(first); context.insert(second)
        goal.stations = [first, second]; first.goal = goal; second.goal = goal
        return (goal, first, second)
    }
    @Test func goalAndRelationshipsPersist() throws {
        let store = try container(); let context = store.mainContext
        let (goal, first, _) = journey(context)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<Goal>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<Station>()) == 2)
        #expect(first.goal?.id == goal.id)
        #expect(goal.targetSeconds == 300)
    }
    @Test func elapsedExcludesRepeatedPauses() throws {
        let station = Station(name: "역", targetSeconds: 1000)
        let session = FocusSession(station: station, duration: 1000, at: base)
        session.pause(at: base.addingTimeInterval(30))
        #expect(session.elapsed(at: base.addingTimeInterval(300)) == 30)
        session.pause(at: base.addingTimeInterval(400))
        session.resume(at: base.addingTimeInterval(500))
        session.resume(at: base.addingTimeInterval(505))
        session.finish(at: base.addingTimeInterval(520))
        #expect(session.elapsed() == 50)
        #expect(session.state == .stopped)
    }
    @Test func recoveryCapsAtScheduledEnd() throws {
        let store = try container(); let context = store.mainContext
        let (_, first, _) = journey(context); first.state = .traveling
        let session = FocusSession(station: first, duration: 120, at: base)
        context.insert(session); try context.save()
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        coordinator.recover(at: base.addingTimeInterval(1000))
        #expect(coordinator.active == nil)
        #expect(session.elapsed() == 120)
        #expect(session.endedAt == base.addingTimeInterval(120))
        #expect(session.state == .completed)
        #expect(first.state == .arrived)
    }
    @Test func recoveryPreservesPausedSession() throws {
        let store = try container(); let context = store.mainContext
        let (_, first, _) = journey(context); first.state = .traveling
        let session = FocusSession(station: first, duration: 600, at: base)
        context.insert(session); session.pause(at: base.addingTimeInterval(40)); try context.save()
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        coordinator.recover(at: base.addingTimeInterval(10000))
        #expect(coordinator.active?.id == session.id)
        #expect(session.elapsed() == 40)
        #expect(session.state == .paused)
    }
    @Test func finishIsIdempotentAndCancellationCreditsNothing() {
        let station = Station(name: "역", targetSeconds: 120)
        let session = FocusSession(station: station, duration: 120, at: base)
        session.finish(at: base.addingTimeInterval(70))
        session.finish(at: base.addingTimeInterval(100))
        #expect(session.elapsed() == 70)
        let cancelled = FocusSession(station: station, duration: 120, at: base)
        cancelled.finish(at: base.addingTimeInterval(60), cancelled: true)
        #expect(cancelled.elapsed() == 0)
        #expect(cancelled.state == .cancelled)
    }
    @Test func overtimeStaysAtItsStationAndRequiresManualDeparture() throws {
        let store = try container(); let context = store.mainContext
        let (goal, first, second) = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        coordinator.depart(second)
        #expect(second.state == .waiting)
        coordinator.depart(first)
        coordinator.start(station: first, duration: 180, at: base)
        coordinator.tick(at: base.addingTimeInterval(180))
        #expect(first.focusedSeconds() == 180)
        #expect(first.state == .arrived)
        #expect(second.state == .waiting)
        #expect(second.focusedSeconds() == 0)
        #expect(abs(goal.progress() - 0.4) < 0.001)
        coordinator.depart(second)
        #expect(first.state == .completed)
        #expect(second.state == .traveling)
    }
    @Test func cancellingRestoredOvertimeRevokesProvisionalArrival() throws {
        let store = try container(); let context = store.mainContext
        let (goal, first, _) = journey(context)
        first.state = .traveling
        let session = FocusSession(station: first, duration: 300, at: base)
        context.insert(session); try context.save()
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        coordinator.recover(at: base.addingTimeInterval(150))
        #expect(first.state == .arrived)
        coordinator.finish(cancelled: true, at: base.addingTimeInterval(151))
        #expect(first.state == .traveling)
        #expect(goal.progress() == 0)
        #expect(first.focusedSeconds() == 0)
    }
    @Test func boardingStartsAtomicallyAndNextStationWaitsForConsent() throws {
        let store = try container(); let context = store.mainContext
        let (_, first, second) = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(!coordinator.board(station: second, duration: 120, at: base))
        #expect(!coordinator.board(station: first, duration: -60, at: base))
        #expect(first.state == .waiting)
        #expect(coordinator.board(station: first, duration: 120, at: base))
        #expect(first.state == .traveling)
        #expect(!coordinator.board(station: first, duration: 120, at: base))
        #expect(try context.fetchCount(FetchDescriptor<FocusSession>()) == 1)
        coordinator.finish(at: base.addingTimeInterval(120))
        #expect(second.state == .waiting)
        #expect(coordinator.lastSession?.station?.id == first.id)
        #expect(coordinator.board(station: second, duration: 120, at: base.addingTimeInterval(180)))
        #expect(first.state == .completed)
        #expect(second.state == .traveling)
    }
    @Test func backgroundCompletionProducesArrivalReceipt() throws {
        let store = try container(); let context = store.mainContext
        let (_, first, _) = journey(context)
        let session = FocusSession(station: first, duration: 120, at: base)
        context.insert(session); try context.save()
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        coordinator.recover(at: base.addingTimeInterval(500))
        #expect(coordinator.active == nil)
        #expect(coordinator.lastSession?.id == session.id)
        #expect(coordinator.lastSession?.station?.state == .arrived)
    }
    @Test func oneActiveSessionAcrossGoals() throws {
        let store = try container(); let context = store.mainContext
        let (_, first, second) = journey(context)
        first.state = .traveling; second.state = .traveling
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        coordinator.start(station: first, duration: 120, at: base)
        let id = coordinator.active?.id
        coordinator.start(station: second, duration: 120, at: base)
        #expect(coordinator.active?.id == id)
        #expect(try context.fetchCount(FetchDescriptor<FocusSession>()) == 1)
    }
    @Test func conflictingSessionsRecoverDeterministically() throws {
        let store = try container(); let context = store.mainContext
        let (_, first, _) = journey(context)
        let a = FocusSession(station: first, duration: 600, at: base)
        let b = FocusSession(station: first, duration: 600, at: base.addingTimeInterval(1))
        context.insert(a); context.insert(b); try context.save()
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        coordinator.recover(at: base.addingTimeInterval(20))
        #expect(coordinator.active?.id == a.id)
        #expect(b.state == .cancelled)
    }
    @Test func deletionCascadesToSessions() throws {
        let store = try container(); let context = store.mainContext
        let (goal, first, _) = journey(context)
        context.insert(FocusSession(station: first, duration: 120, at: base)); try context.save()
        context.delete(goal); try context.save()
        #expect(try context.fetchCount(FetchDescriptor<Station>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<FocusSession>()) == 0)
    }
    @Test func stationEditAndOrderingKeepRecords() throws {
        let store = try container(); let context = store.mainContext
        let (goal, first, second) = journey(context)
        let session = FocusSession(station: first, duration: 120, at: base)
        context.insert(session); session.finish(at: base.addingTimeInterval(90))
        first.name = "기본기"; first.targetSeconds = 240; first.sortOrder = 1; second.sortOrder = 0
        try context.save()
        #expect(goal.orderedStations.first?.id == second.id)
        #expect(first.focusedSeconds() == 90)
        #expect(first.remaining() == 150)
    }
    @Test func diskStoreRestoresActiveSession() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("store")
        defer {
            for suffix in ["", "-shm", "-wal"] { try? FileManager.default.removeItem(atPath: url.path + suffix) }
        }
        let id: UUID
        do {
            let store = try container(url: url); let context = store.mainContext
            let (_, first, _) = journey(context)
            let session = FocusSession(station: first, duration: 600, at: base)
            context.insert(session); id = session.id; try context.save()
        }
        let reopened = try container(url: url)
        let coordinator = FocusCoordinator(context: reopened.mainContext, externalIntegration: false)
        coordinator.recover(at: base.addingTimeInterval(45))
        #expect(coordinator.active?.id == id)
        #expect(coordinator.active?.elapsed(at: base.addingTimeInterval(45)) == 45)
    }
    @Test func reminderAndExtraFocusSurviveDiskReopen() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("store")
        defer {
            for suffix in ["", "-shm", "-wal"] { try? FileManager.default.removeItem(atPath: url.path + suffix) }
        }
        let start = base.addingTimeInterval(3600)
        do {
            let store = try container(url: url)
            let (goal, station, _) = journey(store.mainContext)
            goal.plannedStartAt = start; goal.startReminderEnabled = true; goal.reminderState = .scheduled
            let session = FocusSession(station: station, duration: 60, at: base)
            session.isExtraFocus = true; session.finish(at: base.addingTimeInterval(45))
            store.mainContext.insert(session); try store.mainContext.save()
        }
        let reopened = try container(url: url)
        let goal = try #require(reopened.mainContext.fetch(FetchDescriptor<Goal>()).first)
        let session = try #require(reopened.mainContext.fetch(FetchDescriptor<FocusSession>()).first)
        #expect(goal.plannedStartAt == start)
        #expect(goal.startReminderEnabled && goal.reminderState == .scheduled)
        #expect(session.isExtraFocus && session.elapsed() == 45)
        #expect(session.station?.goal?.id == goal.id)
    }
    @Test func calendarTotalsSplitMidnightAndExcludePause() {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let midnight = calendar.startOfDay(for: base)
        let station = Station(name: "역", targetSeconds: 600)
        let session = FocusSession(station: station, duration: 600, at: midnight.addingTimeInterval(-60))
        session.pause(at: midnight.addingTimeInterval(30))
        session.resume(at: midnight.addingTimeInterval(90))
        session.finish(at: midnight.addingTimeInterval(120))
        #expect(session.focusedSeconds(on: midnight.addingTimeInterval(-1), calendar: calendar) == 60)
        #expect(session.focusedSeconds(on: midnight, calendar: calendar) == 60)
        #expect(session.elapsed() == 120)
    }
    @Test func activityPayloadAndSnapshotUseRealData() throws {
        let store = try container(); let context = store.mainContext
        let (_, first, _) = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        coordinator.depart(first); coordinator.start(station: first, duration: 120, at: base)
        let active = try #require(coordinator.active)
        let state = coordinator.content(for: active, at: base.addingTimeInterval(30))
        #expect(state.station == "기초")
        #expect(state.remainingSeconds == 90)
        #expect(state.timerEnd == base.addingTimeInterval(120))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(FocusAttributes.ContentState.self, from: data) == state)
        let snapshot = try coordinator.snapshot(at: base.addingTimeInterval(30))
        #expect(snapshot.sessionID == active.id && snapshot.station == state.station)
        #expect(snapshot.focusedSeconds == 30)
        #expect(snapshot.progress == 0.1)
    }
    @Test func emptyAndCorruptSnapshot() throws {
        let store = try container()
        let coordinator = FocusCoordinator(context: store.mainContext, externalIntegration: false)
        #expect(try coordinator.snapshot().progress == 0)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let snapshot = try coordinator.snapshot()
        try SnapshotStore.write(snapshot, to: url)
        #expect(try SnapshotStore.read(from: url) == snapshot)
        try Data("invalid".utf8).write(to: url)
        #expect(throws: (any Error).self) { try SnapshotStore.read(from: url) }
    }
    @Test func routeEndpointsAndContinuity() {
        let route = RouteGeometry(count: 5, size: CGSize(width: 320, height: 600))
        for index in 0..<5 {
            #expect(route.point(segment: index, fraction: 0) == route.anchor(index))
            #expect(route.point(segment: index, fraction: 1) == route.anchor(index + 1))
            let middle = route.point(segment: index, fraction: 0.5)
            #expect(middle.y > route.anchor(index).y && middle.y < route.anchor(index + 1).y)
        }
        #expect(route.point(segment: 0, fraction: -1) == route.anchor(0))
        #expect(RouteGeometry(count: 0, size: .zero).point(segment: 0, fraction: 0.5).x.isFinite)
    }
    @Test func earlyClockAndMultipleCreditsNeverGoNegative() {
        let station = Station(name: "역", targetSeconds: 120)
        let session = FocusSession(station: station, duration: 120, at: base)
        #expect(session.elapsed(at: base.addingTimeInterval(-10)) == 0)
        #expect(session.remaining(at: base.addingTimeInterval(-10)) == 120)
        session.finish(at: base.addingTimeInterval(500))
        #expect(session.elapsed() == 120)
        #expect(session.endedAt == base.addingTimeInterval(120))
    }
    @Test func liveProgressRetainsSessionMeaningAcrossPauseAndFinalStates() throws {
        let store = try container(); let context = store.mainContext
        let (_, first, _) = journey(context)
        first.targetSeconds = 600
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.board(station: first, duration: 120, at: base))
        let session = try #require(coordinator.active)
        let running = coordinator.content(for: session, at: base.addingTimeInterval(60))
        coordinator.pause(at: base.addingTimeInterval(60))
        let paused = coordinator.content(for: session, at: base.addingTimeInterval(200))
        #expect(running.savedSessionProgress == 0.5)
        #expect(paused.savedSessionProgress == 0.5)
        #expect(paused.progress == 0.1)
        #expect(paused.phase(stale: true) == .paused)
        coordinator.finish(cancelled: true, at: base.addingTimeInterval(210))
        #expect(coordinator.content(for: session).phase(stale: false) == .cancelled)
    }
    @Test func oldLivePayloadRemainsDecodable() throws {
        let state = FocusAttributes.ContentState(goal: "목표", segment: "출발 → 도착", station: "도착", remainingSeconds: 60,
            timerStart: base, timerEnd: base.addingTimeInterval(120), paused: false, finished: false, progress: 0.1)
        let payload = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(FocusAttributes.ContentState.self, from: payload)
        #expect(decoded.sessionProgress == nil)
        #expect(decoded.savedSessionProgress == 0.5)
        #expect(decoded.phase(stale: true) == .expired)
    }
    @Test func pairedRailsRemainContinuousAndKeepTrainCentered() {
        let route = RouteGeometry(count: 3, size: CGSize(width: 320, height: 400))
        for segment in 0..<3 {
            let curve = route.curve(segment)
            for t in [0.0, 0.25, 0.5, 0.75, 1.0] {
                let left = curve.point(at: t, offset: -6)
                let right = curve.point(at: t, offset: 6)
                let train = curve.point(at: t)
                #expect(abs(hypot(right.x - left.x, right.y - left.y) - 12) < 0.0001)
                #expect(abs((left.x + right.x) / 2 - train.x) < 0.0001)
                #expect(abs((left.y + right.y) / 2 - train.y) < 0.0001)
            }
            if segment < 2 {
                #expect(curve.point(at: 1, offset: 6) == route.curve(segment + 1).point(at: 0, offset: 6))
            }
        }
    }
    @Test func parallelGoalsAllowOnlyOneRunningOrPausedSession() throws {
        let store = try container(); let context = store.mainContext
        let (a, firstA, _) = journey(context)
        let (b, firstB, _) = journey(context); b.title = "두 번째 프로젝트"
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.board(station: firstA, duration: 120, at: base))
        #expect(!coordinator.board(station: firstB, duration: 120, at: base))
        coordinator.pause(at: base.addingTimeInterval(30))
        #expect(!coordinator.board(station: firstB, duration: 120, at: base.addingTimeInterval(40)))
        coordinator.finish(at: base.addingTimeInterval(50))
        #expect(coordinator.board(station: firstB, duration: 120, at: base.addingTimeInterval(60)))
        #expect(a.focusedSeconds(at: base.addingTimeInterval(80)) == 30)
        #expect(b.focusedSeconds(at: base.addingTimeInterval(80)) == 20)
        #expect(try context.fetch(FetchDescriptor<FocusSession>()).filter { $0.state.isActive }.count == 1)
    }
    @Test func repeatStationCreatesNewRecordWithoutAdvancingRoute() throws {
        let store = try container(); let context = store.mainContext
        let (goal, first, next) = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.board(station: first, duration: 120, at: base))
        let original = try #require(coordinator.active?.id)
        coordinator.finish(at: base.addingTimeInterval(120))
        #expect(coordinator.board(station: first, duration: 60, revisiting: true, at: base.addingTimeInterval(180)))
        #expect(first.state == .arrived)
        #expect(next.state == .waiting)
        #expect(coordinator.active?.id != original)
        coordinator.finish(at: base.addingTimeInterval(240))
        #expect(first.focusedSeconds() == 180)
        #expect(abs(goal.progress() - 0.4) < 0.0001)
        #expect(coordinator.lastSession?.isExtraFocus == true)
        #expect(next.state == .waiting)
        #expect(coordinator.board(station: next, duration: 180, at: base.addingTimeInterval(300)))
        #expect(first.state == .completed)
        #expect(try context.fetchCount(FetchDescriptor<FocusSession>()) == 3)
    }
    @Test func repeatingReachedStationAfterEarlierGoalIsExtended() throws {
        let store = try container(); let context = store.mainContext
        let (_, first, second) = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.board(station: first, duration: 120, at: base))
        coordinator.finish(at: base.addingTimeInterval(120))
        #expect(coordinator.board(station: second, duration: 180, at: base.addingTimeInterval(180)))
        coordinator.finish(at: base.addingTimeInterval(360))
        #expect(coordinator.addStationTime(first, minutes: 5))
        #expect(first.state == .waiting)
        #expect(second.state == .arrived)
        #expect(coordinator.board(station: second, duration: 60, revisiting: true, at: base.addingTimeInterval(420)))
        #expect(coordinator.active?.station?.id == second.id)
        #expect(coordinator.active?.isExtraFocus == true)
        #expect(first.state == .waiting)
    }
    @Test func extendingRunningAndPausedSessionsNeverCreditsExtraTime() throws {
        let store = try container(); let context = store.mainContext
        let (_, first, _) = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.board(station: first, duration: 120, at: base))
        let session = try #require(coordinator.active)
        #expect(coordinator.extendActive(minutes: 5, at: base.addingTimeInterval(30)))
        #expect(session.plannedSeconds == 420)
        #expect(session.elapsed(at: base.addingTimeInterval(30)) == 30)
        coordinator.pause(at: base.addingTimeInterval(40))
        #expect(coordinator.extendActive(minutes: 10, at: base.addingTimeInterval(1000)))
        #expect(session.state == .paused)
        #expect(session.elapsed() == 40)
        #expect(session.remaining() == 980)
        coordinator.resume(at: base.addingTimeInterval(1100))
        coordinator.finish(at: base.addingTimeInterval(1130))
        #expect(session.elapsed() == 70)
        #expect(first.focusedSeconds() == 70)
        #expect(first.targetSeconds == 120)
    }
    @Test func extensionCannotResurrectExpiredSessionOrExceedEightHours() throws {
        let store = try container(); let context = store.mainContext
        let (_, first, _) = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.board(station: first, duration: 60, at: base))
        let session = try #require(coordinator.active)
        #expect(!coordinator.extendActive(minutes: 5, at: base.addingTimeInterval(120)))
        #expect(session.state == .completed)
        #expect(session.plannedSeconds == 60)
        #expect(session.elapsed() == 60)
        #expect(coordinator.active == nil)
        #expect(coordinator.board(station: first, duration: 28800, at: base.addingTimeInterval(180)))
        #expect(!coordinator.extendActive(minutes: 1, at: base.addingTimeInterval(181)))
        #expect(coordinator.active?.plannedSeconds == 28800)
    }
    @Test func addingStationTimeReopensItWithoutErasingRecords() throws {
        let store = try container(); let context = store.mainContext
        let (_, first, next) = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.board(station: first, duration: 120, at: base))
        coordinator.finish(at: base.addingTimeInterval(120))
        let originalIDs = first.sessions.map(\.id)
        #expect(coordinator.addStationTime(first, minutes: 15))
        #expect(first.targetSeconds == 1020)
        #expect(first.focusedSeconds() == 120)
        #expect(first.state == .waiting)
        #expect(first.sessions.map(\.id) == originalIDs)
        #expect(next.state == .waiting)
        #expect(!coordinator.board(station: next, duration: 60, at: base.addingTimeInterval(150)))
        #expect(coordinator.board(station: first, duration: 60, at: base.addingTimeInterval(180)))
    }
    @Test func reminderRequestIsOneShotAndRoutesOnlyToItsGoal() throws {
        let id = UUID(), date = Date.now.addingTimeInterval(3600)
        let plan = GoalReminderPlan(goalID: id, title: "새 프로젝트", date: date)
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let request = plan.request(calendar: calendar)
        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        #expect(!trigger.repeats)
        #expect(trigger.dateComponents.timeZone == calendar.timeZone)
        #expect(GoalReminderPlan.goalID(from: plan.url) == id)
        #expect(GoalReminderPlan.goalID(from: URL(string: "https://goal/\(id)")!) == nil)
        #expect(GoalReminderPlan.goalID(from: URL(string: "waypoint://goal/\(id)/extra")!) == nil)
        #expect(GoalReminderPlan(goalID: id, title: "수정", date: date.addingTimeInterval(60)).identifier == request.identifier)
        #expect(request.content.userInfo["goalID"] as? String == id.uuidString)
    }
    @Test func reminderReconciliationHandlesEditsDeletionAndStarting() async throws {
        let store = try container(); let context = store.mainContext
        let (goal, first, _) = journey(context)
        let (other, _, _) = journey(context); other.title = "병렬 프로젝트"
        let date = Date.now.addingTimeInterval(3600)
        goal.plannedStartAt = date; goal.startReminderEnabled = true
        other.plannedStartAt = date.addingTimeInterval(600); other.startReminderEnabled = true
        try context.save()
        let client = RecordingReminderClient()
        let coordinator = FocusCoordinator(context: context, externalIntegration: false, reminderClient: client)
        #expect(await coordinator.synchronizeReminders(requestPermission: true) == nil)
        #expect(await client.latestPlans().count == 2)
        #expect(goal.reminderState == .scheduled)
        #expect(coordinator.active == nil)
        goal.title = "수정한 제목"; goal.plannedStartAt = date.addingTimeInterval(1800)
        context.delete(other); try context.save()
        _ = await coordinator.synchronizeReminders()
        let plans = await client.latestPlans()
        #expect(plans.count == 1)
        #expect(plans.first?.title == "수정한 제목")
        #expect(plans.first?.date == date.addingTimeInterval(1800))
        #expect(coordinator.board(station: first, duration: 120))
        _ = await coordinator.synchronizeReminders()
        #expect(await client.latestPlans().isEmpty)
        #expect(!goal.startReminderEnabled)
        #expect(goal.reminderState == .off)
    }
    @Test func deniedReminderKeepsGoalAndCanRecoverAfterPermissionChanges() async throws {
        let store = try container(); let context = store.mainContext
        let (goal, _, _) = journey(context)
        goal.plannedStartAt = .now.addingTimeInterval(3600); goal.startReminderEnabled = true
        try context.save()
        let client = RecordingReminderClient(allowed: false)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false, reminderClient: client)
        #expect(await coordinator.synchronizeReminders(requestPermission: true) != nil)
        #expect(goal.reminderState == .denied)
        #expect(goal.startReminderEnabled)
        #expect(try context.fetchCount(FetchDescriptor<Goal>()) == 1)
        #expect(coordinator.active == nil)
        await client.setAllowed(true)
        _ = await coordinator.synchronizeReminders()
        #expect(goal.reminderState == .scheduled)
    }
    @Test func freeFocusHasNoSyntheticGoalAndCreditsOnlyActualTime() throws {
        let store = try container(); let context = store.mainContext
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.startFree(duration: 300, at: base))
        let session = try #require(coordinator.active)
        #expect(session.station == nil)
        #expect(try context.fetchCount(FetchDescriptor<Goal>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Station>()) == 0)
        coordinator.pause(at: base.addingTimeInterval(40))
        coordinator.resume(at: base.addingTimeInterval(140))
        #expect(coordinator.extendActive(minutes: 5, at: base.addingTimeInterval(150)))
        coordinator.finish(at: base.addingTimeInterval(180))
        #expect(session.elapsed() == 80)
        #expect(session.plannedSeconds == 600)
        #expect(session.focusedSeconds(on: base) == 80)
        #expect(coordinator.active == nil)
    }
    @Test func freeAndGoalFocusShareTheRunningAndPausedLock() throws {
        let store = try container(); let context = store.mainContext
        let (goal, station, _) = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.startFree(duration: 120, at: base))
        coordinator.pause(at: base.addingTimeInterval(30))
        #expect(!coordinator.board(station: station, duration: 120, at: base.addingTimeInterval(40)))
        #expect(!coordinator.startFree(duration: 120, at: base.addingTimeInterval(40)))
        coordinator.finish(at: base.addingTimeInterval(50))
        #expect(goal.focusedSeconds() == 0)
        #expect(coordinator.board(station: station, duration: 120, at: base.addingTimeInterval(60)))
        coordinator.pause(at: base.addingTimeInterval(70))
        #expect(!coordinator.startFree(duration: 120, at: base.addingTimeInterval(80)))
        // Also reject an unrestored active session in a second coordinator.
        let unrestored = FocusCoordinator(context: context, externalIntegration: false)
        #expect(!unrestored.startFree(duration: 120, at: base.addingTimeInterval(80)))
        #expect(try context.fetch(FetchDescriptor<FocusSession>()).filter { $0.state.isActive }.count == 1)
    }
    @Test func independentFreeRecordSurvivesGoalDeletionAndDiskReopen() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("store")
        defer { for suffix in ["", "-shm", "-wal"] { try? FileManager.default.removeItem(atPath: url.path + suffix) } }
        let id: UUID
        do {
            let store = try container(url: url); let context = store.mainContext
            let (goal, _, _) = journey(context)
            let coordinator = FocusCoordinator(context: context, externalIntegration: false)
            #expect(coordinator.startFree(duration: 120, at: base))
            id = try #require(coordinator.active?.id)
            coordinator.pause(at: base.addingTimeInterval(30))
            context.delete(goal); try context.save()
        }
        let reopened = try container(url: url)
        let coordinator = FocusCoordinator(context: reopened.mainContext, externalIntegration: false)
        coordinator.recover(at: base.addingTimeInterval(3600))
        #expect(coordinator.active?.id == id)
        #expect(coordinator.active?.state == .paused)
        #expect(coordinator.active?.station == nil)
        #expect(coordinator.active?.elapsed() == 30)
        #expect(try reopened.mainContext.fetchCount(FetchDescriptor<Goal>()) == 0)
    }
    @Test func freeRecoveryCapsAtExpiryAndCancellationDoesNotCount() throws {
        let store = try container(); let context = store.mainContext
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(!coordinator.startFree(duration: .infinity, at: base))
        #expect(!coordinator.startFree(duration: 30, at: base))
        #expect(!coordinator.startFree(duration: 28801, at: base))
        #expect(coordinator.startFree(duration: 60, at: base))
        let recovered = FocusCoordinator(context: context, externalIntegration: false)
        recovered.recover(at: base.addingTimeInterval(3600))
        #expect(recovered.active == nil)
        #expect(recovered.lastSession?.elapsed() == 60)
        #expect(recovered.startFree(duration: 120, at: base.addingTimeInterval(3700)))
        let cancelled = try #require(recovered.active)
        recovered.finish(cancelled: true, at: base.addingTimeInterval(3730))
        #expect(cancelled.focusedSeconds(on: base) == 0)
        #expect(try context.fetch(FetchDescriptor<FocusSession>()).reduce(0) { $0 + $1.focusedSeconds(on: base) } == 60)
    }
    @Test func freeActivityAndWidgetUseSessionProgressAndDailyTotals() throws {
        let store = try container(); let context = store.mainContext
        _ = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.startFree(duration: 120, at: base))
        let session = try #require(coordinator.active)
        let state = coordinator.content(for: session, at: base.addingTimeInterval(30))
        #expect(state.goal == "자유 집중" && state.station == "자유 집중")
        #expect(state.sessionProgress == 0.25 && state.progress == 0.25)
        let snapshot = try coordinator.snapshot(at: base.addingTimeInterval(30))
        #expect(snapshot.goal == "자유 집중" && snapshot.station == state.station)
        #expect(snapshot.focusedSeconds == 30 && snapshot.todaySeconds == 30)
        #expect(snapshot.progress == 0.25)
    }

    @Test func earlyCompletionKeepsRealTimeAndSurvivesRecovery() throws {
        let store = try container(); let context = store.mainContext
        let (goal, first, second) = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.board(station: first, duration: 120, at: base))
        #expect(coordinator.completeStation(first, at: base.addingTimeInterval(35)))
        #expect(coordinator.active == nil)
        #expect(first.completedEarly && first.state == .completed)
        #expect(first.focusedSeconds() == 35 && goal.focusedSeconds() == 35)
        #expect(goal.boardingStation?.id == second.id)
        #expect(abs(goal.progress() - 0.4) < 0.001)
        coordinator.recover(at: base.addingTimeInterval(500))
        #expect(first.state == .completed && first.completedEarly)
        #expect(coordinator.completeGoal(goal, at: base.addingTimeInterval(501)))
        #expect(goal.isComplete && goal.progress() == 1)
        #expect(goal.focusedSeconds() == 35)
        #expect(coordinator.addStationTime(second, minutes: 5))
        #expect(!second.completedEarly && !goal.isComplete)
    }
    @Test func goalDeletionRetainsTaggedRecordsAndTitlesOnDisk() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("store")
        defer { for suffix in ["", "-shm", "-wal"] { try? FileManager.default.removeItem(atPath: url.path + suffix) } }
        do {
            let store = try container(url: url); let context = store.mainContext
            let (goal, first, _) = journey(context)
            goal.iconName = "book.closed.fill"; goal.tags = ["공부", "개발"]
            let coordinator = FocusCoordinator(context: context, externalIntegration: false)
            #expect(coordinator.board(station: first, duration: 120, at: base))
            #expect(!coordinator.deleteGoal(goal))
            coordinator.finish(at: base.addingTimeInterval(45))
            #expect(coordinator.lastSession?.tags == ["개발", "공부"])
            #expect(coordinator.deleteGoal(goal))
        }
        let reopened = try container(url: url); let context = reopened.mainContext
        #expect(try context.fetchCount(FetchDescriptor<Goal>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Station>()) == 0)
        let record = try #require(context.fetch(FetchDescriptor<FocusSession>()).first)
        #expect(record.displayGoal == "Swift 배우기" && record.displayStation == "기초")
        #expect(record.tags == ["개발", "공부"] && record.elapsed() == 45)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.deleteRecord(record))
        #expect(try context.fetchCount(FetchDescriptor<FocusSession>()) == 0)
        #expect(try coordinator.snapshot(at: base).todaySeconds == 0)
    }
    @Test func deletingRecordRecalculatesProgressButKeepsExplicitCompletion() throws {
        let store = try container(); let context = store.mainContext
        let (goal, first, _) = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.board(station: first, duration: 120, at: base))
        let record = try #require(coordinator.active)
        #expect(!coordinator.deleteRecord(record))
        coordinator.finish(at: base.addingTimeInterval(120))
        #expect(first.state == .arrived)
        #expect(coordinator.deleteRecord(record))
        #expect(first.state == .traveling && goal.progress() == 0)
        #expect(coordinator.completeStation(first))
        goal.reconcile()
        #expect(first.state == .completed && first.focusedSeconds() == 0)
    }
    @Test func tagsNormalizeAndGoalAppearancePersists() throws {
        #expect(FocusTags.normalized([" 공부 ", "#공부", "", "DEV", "dev"]) == ["DEV", "공부"])
        let store = try container(); let context = store.mainContext
        let (goal, first, _) = journey(context)
        goal.iconName = "laptopcomputer"; goal.tags = ["공부", "개발"]
        try context.save()
        let separate = ModelContext(store)
        let restored = try #require(separate.fetch(FetchDescriptor<Goal>()).first)
        #expect(restored.iconName == "laptopcomputer" && restored.tags == ["개발", "공부"])
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.board(station: first, duration: 120, tags: ["회사 일"], at: base))
        #expect(coordinator.active?.tags == ["회사 일"])
        #expect(goal.tags == ["개발", "공부"])
    }

    @Test func wholeGoalCompletionEndsPausedFocusWithoutExtraCredit() throws {
        let store = try container(); let context = store.mainContext
        let (goal, first, second) = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.board(station: first, duration: 120, at: base))
        coordinator.pause(at: base.addingTimeInterval(20))
        #expect(coordinator.completeGoal(goal, at: base.addingTimeInterval(3600)))
        #expect(coordinator.active == nil && coordinator.lastSession?.elapsed() == 20)
        #expect(goal.isComplete && first.progress() == 1 && second.progress() == 1)
        #expect(goal.focusedSeconds() == 20 && !goal.startReminderEnabled)
        #expect(coordinator.content(for: try #require(coordinator.lastSession)).progress == 1)
    }
    @Test func earlyCompletionRejectsAnUnrelatedActiveFocus() throws {
        let store = try container(); let context = store.mainContext
        let (goal, first, _) = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.startFree(duration: 120, at: base))
        #expect(!coordinator.completeGoal(goal, at: base.addingTimeInterval(20)))
        #expect(!coordinator.completeStation(first, at: base.addingTimeInterval(20)))
        #expect(coordinator.active != nil && !goal.isComplete && !first.completedEarly)
    }

    @Test func goalStartsForExactRemainderIncludingUnderOneMinute() throws {
        let store = try container(); let context = store.mainContext
        let (_, first, _) = journey(context)
        let coordinator = FocusCoordinator(context: context, externalIntegration: false)
        #expect(coordinator.boardRemaining(station: first, at: base))
        #expect(coordinator.active?.plannedSeconds == 120)
        coordinator.finish(at: base.addingTimeInterval(95))
        #expect(first.remaining() == 25)
        #expect(coordinator.boardRemaining(station: first, at: base.addingTimeInterval(200)))
        #expect(coordinator.active?.plannedSeconds == 25)
        coordinator.tick(at: base.addingTimeInterval(225))
        #expect(coordinator.active == nil && first.focusedSeconds() == 120 && first.state == .arrived)
        #expect(!coordinator.boardRemaining(station: first, at: base.addingTimeInterval(226)))
    }
    @Test func routeDistanceReflectsEstimatedAndEarlyActualTime() throws {
        let station = Station(name: "짧은 구간", targetSeconds: 1500)
        #expect(RouteDistance.gap(seconds: 3000, compact: true) == 2 * RouteDistance.gap(seconds: 1500, compact: true))
        let estimated = RouteDistance.seconds(for: station, at: base)
        station.completedEarly = true
        let session = FocusSession(station: station, duration: 1500, at: base)
        session.finish(at: base.addingTimeInterval(600)); station.sessions = [session]
        #expect(RouteDistance.seconds(for: station, at: base) == 600)
        #expect(RouteDistance.gap(seconds: 600, compact: true) < RouteDistance.gap(seconds: estimated, compact: true))
        #expect(RouteDistance.gap(seconds: 0, compact: true) >= 24)
    }

    @Test func widgetMinuteTimelineMovesTrainAndStopsAtEnd() throws {
        var snapshot = WidgetSnapshot.empty
        snapshot.generatedAt = base; snapshot.sessionStart = base; snapshot.sessionEnd = base.addingTimeInterval(150)
        snapshot.sessionStatus = "running"; snapshot.sessionRemaining = 150; snapshot.sessionProgress = 0
        let dates = WidgetMinuteTimeline.dates(for: snapshot, from: base)
        #expect(dates == dates.sorted() && Set(dates).count == dates.count)
        #expect(dates.contains(base.addingTimeInterval(150)))
        #expect(snapshot.trainProgress(at: base.addingTimeInterval(75)) == 0.5)
        #expect(snapshot.trainProgress(at: base.addingTimeInterval(200)) == 1)
        #expect(snapshot.remaining(at: base.addingTimeInterval(200)) == 0)
        snapshot.sessionStatus = "paused"; snapshot.sessionProgress = 0.25; snapshot.sessionRemaining = 112
        #expect(snapshot.trainProgress(at: base.addingTimeInterval(200)) == 0.25)
        #expect(snapshot.remaining(at: base.addingTimeInterval(200)) == 112)
    }
    @Test func widgetProjectionSplitsMidnightWithoutCountingPausedTime() {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let midnight = calendar.startOfDay(for: base).addingTimeInterval(86400)
        var snapshot = WidgetSnapshot.empty
        snapshot.generatedAt = midnight.addingTimeInterval(-30); snapshot.todaySeconds = 300
        snapshot.sessionStart = midnight.addingTimeInterval(-30); snapshot.sessionEnd = midnight.addingTimeInterval(90)
        snapshot.sessionStatus = "running"
        #expect(snapshot.today(at: midnight.addingTimeInterval(-10), calendar: calendar) == 320)
        #expect(snapshot.today(at: midnight.addingTimeInterval(30), calendar: calendar) == 30)
        #expect(snapshot.today(at: midnight.addingTimeInterval(300), calendar: calendar) == 90)
        snapshot.sessionStatus = "paused"
        #expect(snapshot.today(at: midnight.addingTimeInterval(30), calendar: calendar) == 0)
    }
    @Test func existingWidgetSnapshotAndConfiguredSimulatorSharingRemainReadable() throws {
        let old = "{\"goal\":\"기존 목표\",\"station\":\"단계\",\"segment\":\"\",\"progress\":0.5,\"focusedSeconds\":60,\"todaySeconds\":60,\"generatedAt\":0}"
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(old.utf8))
        #expect(decoded.goal == "기존 목표" && decoded.sessionStatus == nil && decoded.sessionID == nil)
        #expect(decoded.trainProgress(at: base) == 0.5)
        #if targetEnvironment(simulator)
        let shared = try #require(SnapshotStore.sharedURL)
        let temporary = shared.deletingLastPathComponent().appendingPathComponent("test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: temporary) }
        try SnapshotStore.write(decoded, to: temporary)
        #expect(try SnapshotStore.read(from: temporary) == decoded)
        #endif
    }

    @Test func islandCompactClockKeepsSecondsWithinSixCharacters() {
        #expect(FocusFormat.compactClock(25) == "00:25")
        #expect(FocusFormat.compactClock(3600) == "60:00")
        #expect(FocusFormat.compactClock(28800) == "480:00")
        #expect(FocusFormat.compactClock(28800).count == 6)
    }

    @Test func focusEndRequestIncludesSoundAndSessionRoute() throws {
        let id = UUID()
        let plan = FocusEndAlertPlan(sessionID: id, goal: "기획", end: base.addingTimeInterval(120))
        let request = plan.request(at: base)
        #expect(request.identifier == FocusEndAlertPlan.identifier && request.content.sound != nil)
        #expect(request.content.body == "기획")
        #expect((request.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval == 120)
        #expect(request.content.userInfo["sessionID"] as? String == id.uuidString)
        #expect(Bundle.main.url(forResource: "focus-end", withExtension: "wav") != nil)
        GoalNavigation.shared.open(plan.url)
        #expect(GoalNavigation.shared.requestedFocusHome && GoalNavigation.shared.requestedSessionID == id)
        GoalNavigation.shared.requestedFocusHome = false; GoalNavigation.shared.requestedSessionID = nil
    }
    @Test func focusEndAlarmFollowsPauseResumeExtensionAndFinish() async throws {
        let store = try container(); let client = RecordingEndAlertClient()
        let coordinator = FocusCoordinator(context: store.mainContext, externalIntegration: false, endAlertClient: client)
        #expect(coordinator.startFree(duration: 120, at: base))
        _ = await coordinator.synchronizeEndAlert(at: base)
        #expect(await client.latest()?.end == base.addingTimeInterval(120))
        coordinator.pause(at: base.addingTimeInterval(30))
        _ = await coordinator.synchronizeEndAlert(at: base.addingTimeInterval(30))
        #expect(await client.latest() == nil)
        coordinator.resume(at: base.addingTimeInterval(100))
        _ = await coordinator.synchronizeEndAlert(at: base.addingTimeInterval(100))
        #expect(await client.latest()?.end == base.addingTimeInterval(190))
        #expect(coordinator.extendActive(minutes: 5, at: base.addingTimeInterval(110)))
        _ = await coordinator.synchronizeEndAlert(at: base.addingTimeInterval(110))
        #expect(await client.latest()?.end == base.addingTimeInterval(490))
        coordinator.finish(cancelled: true, at: base.addingTimeInterval(120))
        _ = await coordinator.synchronizeEndAlert(at: base.addingTimeInterval(120))
        #expect(await client.latest() == nil)
    }
    @Test func timedCompletionFeedbackDoesNotRepeatOrPlayForOldRecovery() throws {
        let store = try container(); let feedback = RecordingCompletionFeedback()
        let coordinator = FocusCoordinator(context: store.mainContext, externalIntegration: false, completionFeedback: feedback)
        #expect(coordinator.startFree(duration: 60, at: base))
        coordinator.tick(at: base.addingTimeInterval(60)); coordinator.tick(at: base.addingTimeInterval(61))
        coordinator.recover(at: base.addingTimeInterval(120))
        #expect(feedback.ids.count == 1)
        #expect(coordinator.startFree(duration: 60, at: base.addingTimeInterval(200)))
        coordinator.appIsActive = false; coordinator.tick(at: base.addingTimeInterval(260))
        #expect(feedback.ids.count == 1)
        #expect(coordinator.startFree(duration: 60, at: base.addingTimeInterval(300)))
        coordinator.appIsActive = true; coordinator.tick(at: base.addingTimeInterval(600))
        #expect(feedback.ids.count == 1)
    }
    @Test func repeatedFocusRoutesUseOnePresentationAndOneSession() throws {
        let store = try container(); let coordinator = FocusCoordinator(context: store.mainContext, externalIntegration: false)
        #expect(coordinator.startFree(duration: 600, at: .now))
        let id = try #require(coordinator.active?.id)
        coordinator.openFocus(sessionID: id); coordinator.openFocus(sessionID: id)
        #expect(coordinator.isTimerPresented)
        #expect(try store.mainContext.fetchCount(FetchDescriptor<FocusSession>()) == 1)
        coordinator.finish(); coordinator.isTimerPresented = false
        coordinator.openFocus(sessionID: id)
        #expect(coordinator.isTimerPresented && coordinator.lastSession?.id == id)
    }
    @Test func idleAndExpiredWidgetsDoNotAdvertiseRunningFocus() {
        var snapshot = WidgetSnapshot.empty
        #expect(!snapshot.isFocusing(at: base))
        snapshot.sessionStatus = "running"; snapshot.sessionEnd = base.addingTimeInterval(60)
        #expect(snapshot.isFocusing(at: base))
        #expect(!snapshot.isFocusing(at: base.addingTimeInterval(60)))
        snapshot.sessionStatus = "paused"
        #expect(snapshot.isFocusing(at: base.addingTimeInterval(100)))
    }

    @Test func unchangedPastReminderDoesNotBlockGoalEditing() {
        let past = base.addingTimeInterval(-60)
        #expect(GoalScheduleValidation.canSave(start: past, reminderEnabled: true, existingStart: past, existingReminderEnabled: true, at: base))
        #expect(!GoalScheduleValidation.canSave(start: past, reminderEnabled: true, existingStart: nil, existingReminderEnabled: false, at: base))
        #expect(!GoalScheduleValidation.canSave(start: past.addingTimeInterval(-60), reminderEnabled: true, existingStart: past, existingReminderEnabled: true, at: base))
        #expect(!GoalScheduleValidation.canSave(start: past, reminderEnabled: true, existingStart: past, existingReminderEnabled: false, at: base))
        #expect(GoalScheduleValidation.canSave(start: base.addingTimeInterval(60), reminderEnabled: true, existingStart: past, existingReminderEnabled: true, at: base))
        #expect(GoalScheduleValidation.canSave(start: past, reminderEnabled: false, existingStart: nil, existingReminderEnabled: false, at: base))
    }

    @Test func completionSoundAndHapticPreferencesAreIndependentAndPersistent() throws {
        let name = "waypoint-feedback-test-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(FocusAlertPreferences.load(defaults: defaults) == .init(sound: true, haptic: true, backgroundSound: true))
        var sounds = 0, haptics = 0
        let feedback = FocusCompletionFeedback(defaults: defaults, playHaptic: { haptics += 1 }, playSound: { sounds += 1 })
        defaults.set(false, forKey: FocusAlertPreferences.soundKey)
        let first = UUID(); feedback.notify(sessionID: first); feedback.notify(sessionID: first)
        #expect(sounds == 0 && haptics == 1)
        defaults.set(true, forKey: FocusAlertPreferences.soundKey)
        defaults.set(false, forKey: FocusAlertPreferences.hapticKey)
        feedback.notify(sessionID: UUID())
        #expect(sounds == 1 && haptics == 1)
        defaults.set(false, forKey: FocusAlertPreferences.soundKey)
        feedback.notify(sessionID: UUID()); feedback.preview()
        #expect(sounds == 1 && haptics == 1)
        let reopened = try #require(UserDefaults(suiteName: name))
        #expect(FocusAlertPreferences.load(defaults: reopened) == .init(sound: false, haptic: false, backgroundSound: true))
    }
    @Test func backgroundNotificationCanBeSilentWithoutRemovingItsRoute() {
        let plan = FocusEndAlertPlan(sessionID: UUID(), goal: "집중", end: base.addingTimeInterval(60))
        let silent = plan.request(at: base, soundEnabled: false)
        #expect(silent.content.sound == nil)
        #expect(silent.content.userInfo["soundEnabled"] as? Bool == false)
        #expect(silent.content.userInfo["url"] as? String == plan.url.absoluteString)
        #expect(plan.request(at: base).content.sound != nil)
    }

    @Test func arrivalSoundIsDecodableAndFitsNotificationLimits() throws {
        let url = try #require(Bundle.main.url(forResource: "focus-end", withExtension: "wav"))
        let file = try AVAudioFile(forReading: url)
        let duration = Double(file.length) / file.processingFormat.sampleRate
        #expect(duration > 0 && duration < 30)
        #expect(file.processingFormat.channelCount == 1)
    }

}

private actor RecordingReminderClient: GoalReminderClient {
    private var plans: [GoalReminderPlan] = []
    private var allowed: Bool
    init(allowed: Bool = true) { self.allowed = allowed }
    func setAllowed(_ value: Bool) { allowed = value }
    func latestPlans() -> [GoalReminderPlan] { plans }
    func synchronize(plans: [GoalReminderPlan], requestPermission: Bool, at date: Date) async -> GoalReminderOutcome {
        self.plans = plans
        let values = Dictionary(uniqueKeysWithValues: plans.map { ($0.goalID, $0.date <= date ? GoalReminderState.past : allowed ? .scheduled : .denied) })
        return .init(states: values, notice: allowed ? nil : "알림 권한이 없습니다")
    }

}

private actor RecordingEndAlertClient: FocusEndAlertClient {
    private var plan: FocusEndAlertPlan?
    func synchronize(plan: FocusEndAlertPlan?, requestPermission: Bool, at date: Date) async -> String? {
        self.plan = plan; return nil
    }
    func latest() -> FocusEndAlertPlan? { plan }
}
@MainActor private final class RecordingCompletionFeedback: FocusCompletionFeedbackClient {
    var ids: [UUID] = []
    func notify(sessionID: UUID) { if !ids.contains(sessionID) { ids.append(sessionID) } }
}
