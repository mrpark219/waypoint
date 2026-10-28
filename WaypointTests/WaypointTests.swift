import Testing
import SwiftData
import Foundation
import CoreGraphics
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
        #expect(coordinator.lastOutcome.contains("이번 역에 도착"))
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
}
