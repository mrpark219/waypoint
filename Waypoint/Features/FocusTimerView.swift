import SwiftUI
import UIKit

struct FocusTimerView: View {
    @Environment(FocusCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @State private var ending = false
    @State private var preparingStation: Station?
    @State private var revisiting = false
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
                            Text(session.state == .paused ? "잠시 정차 중" : "선로 위에서 집중 중")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(.blue)
                            KoreanText(state.goal, style: .title2, weight: .bold, alignment: .center)
                            Label(state.segment, systemImage: "tram.fill")
                                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        VStack(spacing: 12) {
                            Text(FocusFormat.clock(session.remaining(at: timeline.date)))
                                .font(.system(size: clockSize, weight: .light, design: .rounded))
                                .monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                                .accessibilityIdentifier("focusCountdown")
                                .accessibilityLabel("남은 집중 시간 \(FocusFormat.clock(session.remaining(at: timeline.date)))")
                                .contentTransition(.numericText(countsDown: true))
                            ProgressView(value: progress)
                                .accessibilityLabel("이번 집중 진행률")
                                .accessibilityValue("\(Int(progress * 100))퍼센트")
                        }
                        sessionTimetable(session)
                        FocusSegmentView(progress: state.progress, paused: session.state == .paused)
                        KoreanText(session.state == .paused ? "잠시 정차해도 괜찮아요. 준비되면 같은 선로에서 이어가세요." : "방향은 정해졌어요. 지금은 눈앞의 할 일에 집중하세요.", style: .footnote, color: .secondaryLabel, alignment: .center)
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
                        Image(systemName: "tram.fill")
                            .font(.largeTitle).foregroundStyle(.white).padding(24)
                            .background(.blue.gradient, in: Circle())
                        KoreanText("운행을 마쳤습니다", style: .title2, weight: .bold, alignment: .center)
                        KoreanText(coordinator.lastOutcome, color: .secondaryLabel, alignment: .center)
                        if let session = coordinator.lastSession {
                            VStack(spacing: 8) {
                                if let station = session.station {
                                    KoreanText(station.name, style: .headline, alignment: .center)
                                    if let goal = station.goal { KoreanText(goal.title, style: .subheadline, color: .secondaryLabel, alignment: .center) }
                                }
                                if session.state != .cancelled {
                                    Text("이번 집중 \(FocusFormat.clock(session.elapsed()))")
                                        .font(.title3.weight(.semibold)).monospacedDigit()
                                }
                            }
                            .frame(maxWidth: .infinity).padding(20)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
                            FocusContinuationActions(session: session) { station, repeatVisit in
                                revisiting = repeatVisit; preparingStation = station
                            }
                        }
                        Button("여정으로 돌아가기") { dismiss() }
                            .buttonStyle(.bordered).controlSize(.large)
                    }
                    .frame(maxWidth: 520).padding(24).frame(maxWidth: .infinity)
                }
            }
            .background(Color(.systemGroupedBackground))
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let session = coordinator.active {
                    VStack(spacing: 10) {
                        Button(session.state == .paused ? "다시 출발" : "일시정지", systemImage: session.state == .paused ? "play.fill" : "pause.fill") {
                            if session.state == .paused { coordinator.resume() } else { coordinator.pause() }
                        }
                        .buttonStyle(.borderedProminent).controlSize(.large)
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
        .navigationTitle("집중 운행").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if coordinator.active == nil {
                ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            } else {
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
        .alert("운행을 변경하지 못했습니다", isPresented: Binding(get: { coordinator.errorMessage != nil }, set: { if !$0 { coordinator.errorMessage = nil } })) {
            Button("확인") { coordinator.errorMessage = nil }
        } message: { Text(coordinator.errorMessage ?? "") }
        .onAppear(perform: updateScreenAwake)
        .onChange(of: keepScreenAwake) { _, _ in updateScreenAwake() }
        .onChange(of: scenePhase) { _, _ in updateScreenAwake() }
        .onChange(of: coordinator.active?.id) { _, _ in updateScreenAwake() }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .confirmationDialog("집중을 종료할까요?", isPresented: $ending, titleVisibility: .visible) {
            Button("현재까지 기록하고 종료") { coordinator.finish() }
            Button("기록 없이 취소", role: .destructive) { coordinator.finish(cancelled: true) }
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
            Label("출발", systemImage: "clock").foregroundStyle(.secondary)
            Text(session.startedAt, style: .time)
        }.fixedSize(horizontal: true, vertical: false)
    }
    private func endTime(_ session: FocusSession) -> some View {
        HStack(spacing: 6) {
            if session.state == .paused { Text("시간표도 잠시 정차 중").foregroundStyle(.secondary) }
            else {
                Text("종료 예정").foregroundStyle(.secondary)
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
                Color(red: 0.04, green: 0.12, blue: 0.24)
                curve.sleepers(halfWidth: 10, count: 14).stroke(.white.opacity(0.2), lineWidth: 2)
                ForEach([-1.0, 1.0], id: \.self) { side in
                    curve.railPath(offset: side * 6).stroke(.white.opacity(0.4), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    curve.railPath(offset: side * 6, through: t).stroke(Color.cyan, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                }
                Circle().fill(.white.opacity(0.8)).frame(width: 10, height: 10).position(start)
                Circle().fill(.white).frame(width: 12, height: 12).position(end)
                Image(systemName: paused ? "pause.fill" : "tram.fill")
                    .font(.body.weight(.bold)).foregroundStyle(.white).padding(10)
                    .background(Color.blue, in: Circle()).position(train)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.8), value: t)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22))
        }
        .frame(height: 200)
        .accessibilityHidden(true)
    }
}
