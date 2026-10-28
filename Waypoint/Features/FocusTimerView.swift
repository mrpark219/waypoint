import SwiftUI
import UIKit

struct FocusTimerView: View {
    @Environment(FocusCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @State private var ending = false
    @State private var preparingStation: Station?
    @State private var revisiting = false
    @State private var repeatingFree = false
    @State private var repeatMinutes = 25
    @AppStorage("keepFocusScreenAwake") private var keepScreenAwake = true
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .largeTitle) private var clockSize = 64.0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            ScrollView {
                if let session = coordinator.active {
                    let state = coordinator.content(for: session, at: timeline.date)
                    let progress = min(1, session.elapsed(at: timeline.date) / session.plannedSeconds)
                    VStack(spacing: 24) {
                        VStack(spacing: 8) {
                            Text(session.state == .paused ? "일시정지" : "집중 중")
                                .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                            KoreanText(state.goal, style: .title2, weight: .bold, alignment: .center)
                            if let station = session.station {
                                KoreanText(station.name, style: .subheadline, color: .secondaryLabel, alignment: .center)
                            }
                        }
                        VStack(spacing: 12) {
                            Text(FocusFormat.clock(session.remaining(at: timeline.date)))
                                .font(.system(size: clockSize, weight: .light, design: .rounded))
                                .monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                                .accessibilityIdentifier("focusCountdown")
                                .accessibilityLabel("남은 집중 시간 \(FocusFormat.clock(session.remaining(at: timeline.date)))")
                                .contentTransition(.numericText(countsDown: true))

                        }
                        sessionTimetable(session)
                        FocusSegmentView(progress: progress, paused: session.state == .paused)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("이번 집중 진행률")
                            .accessibilityValue("\(Int(progress * 100))퍼센트")
                        #if DEBUG
                        if ProcessInfo.processInfo.arguments.contains("-live-activity-testing") {
                            Text("Live Activities: \(coordinator.liveActivityCount)").font(.caption2).accessibilityIdentifier("liveActivityCount")
                        }
                        #endif
                        if let notice = GoalNavigation.shared.focusNotice {
                            KoreanText(notice, style: .footnote, color: .secondaryLabel, alignment: .center)
                        }
                        if let message = coordinator.activityMessage {
                            KoreanText(message, style: .footnote, color: .secondaryLabel, alignment: .center)
                        }
                    }
                    .frame(maxWidth: 520).padding(24).frame(maxWidth: .infinity)
                } else {
                    VStack(spacing: 20) {
                        Image(systemName: coordinator.lastSession?.state == .cancelled ? "xmark.circle" : "checkmark.circle")
                            .font(.system(size: 26, weight: .light)).foregroundStyle(.tint)
                        Text(coordinator.lastSession?.state == .cancelled ? "취소됨" : "집중 종료")
                            .font(.title2.bold()).accessibilityIdentifier("focusResult")
                        if coordinator.lastOutcome != "저장됨" && coordinator.lastSession?.state != .cancelled {
                            Text(coordinator.lastOutcome).font(.subheadline).foregroundStyle(.secondary)
                        }
                        if let session = coordinator.lastSession {
                            VStack(spacing: 8) {
                                if let station = session.station {
                                    KoreanText(station.name, style: .headline, alignment: .center)
                                    if let goal = station.goal { KoreanText(goal.title, style: .subheadline, color: .secondaryLabel, alignment: .center) }
                                } else { Text("자유 집중").font(.headline) }
                                if session.state != .cancelled {
                                    Text(FocusFormat.clock(session.elapsed()))
                                        .font(.system(size: 56, weight: .light, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                                }
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 20)
                            if session.station == nil {
                                JourneyPrimaryButton(title: "한 번 더", symbol: "arrow.clockwise") {
                                    repeatMinutes = Int(session.plannedSeconds / 60); repeatingFree = true
                                }.accessibilityIdentifier("repeatFreeFocus")
                            } else {
                                FocusContinuationActions(session: session) { station, repeatVisit in
                                    revisiting = repeatVisit; preparingStation = station
                                }
                            }
                        }
                        Button("완료") { dismiss() }
                            .buttonStyle(.plain).foregroundStyle(.secondary).frame(minHeight: 44)
                    }
                    .frame(maxWidth: 520).padding(24).frame(maxWidth: .infinity)
                }
            }
            .background(Color(.systemGroupedBackground))
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let session = coordinator.active {
                    VStack(spacing: 10) {
                        Button(session.state == .paused ? "계속" : "일시정지", systemImage: session.state == .paused ? "play.fill" : "pause.fill") {
                            if session.state == .paused { coordinator.resume() } else { coordinator.pause() }
                        }
                        .buttonStyle(.borderedProminent).foregroundStyle(Color(.systemBackground)).controlSize(.large)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier(session.state == .paused ? "resumeFocus" : "pauseFocus")
                        HStack(spacing: 24) {
                            Menu {
                                ForEach([5, 10, 25], id: \.self) { minutes in
                                    Button("이번 집중에 \(minutes)분 추가") { _ = coordinator.extendActive(minutes: minutes) }
                                        .disabled(session.plannedSeconds + Double(minutes) * 60 > 28800)
                                }
                            } label: { Label("시간 추가", systemImage: "plus.circle") }
                                .accessibilityIdentifier("extendFocus")
                            Button("집중 종료", role: .destructive) { ending = true }
                                .accessibilityIdentifier("finishFocus")
                        }.font(.subheadline)
                    }
                    .padding(.horizontal, 24).padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial)
                }
            }
            .onChange(of: timeline.date) { _, date in coordinator.tick(at: date) }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if coordinator.active != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Toggle("화면 켜두기", isOn: $keepScreenAwake)
                    } label: {
                        Image(systemName: keepScreenAwake ? "sun.max.fill" : "moon")
                    }.accessibilityLabel("집중 화면 설정")
                }
            }
        }
        .sheet(item: $preparingStation) { station in
            if let goal = station.goal {
                FocusPreparationView(goal: goal, stationOverride: station, revisiting: revisiting, onStarted: {})
            }
        }
        .sheet(isPresented: $repeatingFree) {
            NavigationStack {
                ScrollView {
                    FreeFocusSetup(minutes: $repeatMinutes) {
                        if coordinator.startFree(duration: Double(repeatMinutes) * 60) { repeatingFree = false }
                    }.padding(24)
                }.background(Color(.systemGroupedBackground))
                    .navigationTitle("자유 집중").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { repeatingFree = false } } }
            }
        }
        .alert("변경 실패", isPresented: Binding(get: { coordinator.errorMessage != nil }, set: { if !$0 { coordinator.errorMessage = nil } })) {
            Button("확인") { coordinator.errorMessage = nil }
        } message: { Text(coordinator.errorMessage ?? "") }
        .onAppear(perform: updateScreenAwake)
        .onChange(of: keepScreenAwake) { _, _ in updateScreenAwake() }
        .onChange(of: scenePhase) { _, _ in updateScreenAwake() }
        .onChange(of: coordinator.active?.id) { _, _ in updateScreenAwake() }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .confirmationDialog("집중을 종료할까요?", isPresented: $ending, titleVisibility: .visible) {
            Button("저장하고 종료") { coordinator.finish() }
            Button("기록 취소", role: .destructive) { coordinator.finish(cancelled: true) }
        }
    }
    private func sessionTimetable(_ session: FocusSession) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { departureTime(session); Spacer(minLength: 8); endTime(session) }
                .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 8) { departureTime(session); endTime(session) }
        }
        .font(.caption).monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
    private func departureTime(_ session: FocusSession) -> some View {
        HStack(spacing: 6) {
            Label("시작", systemImage: "clock").foregroundStyle(.secondary)
            Text(session.startedAt, style: .time)
        }.fixedSize(horizontal: true, vertical: false)
    }
    private func endTime(_ session: FocusSession) -> some View {
        HStack(spacing: 6) {
            if session.state == .paused { Text("일시정지").foregroundStyle(.secondary) }
            else {
                Text("종료").foregroundStyle(.secondary)
                Text(session.projectedEnd(at: coordinator.now), style: .time)
            }
        }.fixedSize(horizontal: true, vertical: false)
    }
    private func updateScreenAwake() {
        UIApplication.shared.isIdleTimerDisabled = keepScreenAwake && coordinator.active != nil && scenePhase == .active
    }

}

/// A quiet, bounded illustration of this session rather than the entire journey.
private struct FocusSegmentView: View {
    var progress: Double
    var paused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let start = CGPoint(x: width * 0.12, y: height * 0.72)
            let end = CGPoint(x: width * 0.88, y: height * 0.34)
            let control1 = CGPoint(x: width * 0.42, y: height * 0.72)
            let control2 = CGPoint(x: width * 0.58, y: height * 0.34)
            let t = min(1, max(0, progress))
            let curve = RailCurve(start: start, control1: control1, control2: control2, end: end)
            let train = curve.point(at: t)
            ZStack {
                Color(.secondarySystemGroupedBackground)
                curve.sleepers(halfWidth: 10, count: 14).stroke(Color.primary.opacity(0.08), lineWidth: 2)
                ForEach([-1.0, 1.0], id: \.self) { side in
                    curve.railPath(offset: side * 6).stroke(Color.primary.opacity(0.12), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    curve.railPath(offset: side * 6, through: t).stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                }
                Circle().fill(Color.secondary.opacity(0.4)).frame(width: 10, height: 10).position(start)
                Circle().fill(Color.accentColor).frame(width: 12, height: 12).position(end)
                Image(systemName: paused ? "pause.fill" : "tram.fill")
                    .font(.body.weight(.bold)).foregroundStyle(.white).padding(10)
                    .background(Color.accentColor, in: Circle()).position(train)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.8), value: t)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22))
        }
        .frame(height: 136)
    }
}
