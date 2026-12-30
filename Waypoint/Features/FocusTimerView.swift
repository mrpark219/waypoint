import SwiftUI
import UIKit

struct FocusTimerView: View {
    @Environment(FocusCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @State private var ending = false
    @State private var alertSettings = false
    @State private var preparingStation: Station?
    @State private var revisiting = false
    @State private var repeatingFree = false
    @State private var repeatMinutes = 25
    @State private var repeatTags: [String] = []
    @AppStorage("keepFocusScreenAwake") private var keepScreenAwake = true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
                        TagLabels(tags: session.tags)
                        sessionTimetable(session)
                        FocusWindowView(progress: progress, paused: session.state == .paused,
                                        elapsed: session.elapsed(at: timeline.date), date: timeline.date)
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
                        #if DEBUG
                        if ProcessInfo.processInfo.arguments.contains("-completion-alert-testing") {
                            Text(coordinator.completionAlertDiagnostics).font(.caption2).accessibilityIdentifier("endAlertDiagnostics")
                        }
                        #endif
                        if let notice = coordinator.completionAlertMessage {
                            KoreanText(notice, style: .footnote, color: .secondaryLabel, alignment: .center)
                        }
                        if let message = coordinator.activityMessage {
                            KoreanText(message, style: .footnote, color: .secondaryLabel, alignment: .center)
                        }
                    }
                    .frame(maxWidth: 520)
                    .padding([.horizontal, .bottom], 24)
                    .padding(.top, 16)
                    .frame(maxWidth: .infinity)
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
                                    repeatMinutes = Int(session.plannedSeconds / 60); repeatTags = session.tags; repeatingFree = true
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
            .background(Color(.systemBackground))
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let session = coordinator.active {
                    Group {
                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(spacing: 8) {
                                pauseControl(session)
                                extendControl(session)
                                finishControl
                            }
                        } else {
                            HStack(spacing: 8) {
                                extendControl(session)
                                pauseControl(session)
                                finishControl
                            }
                        }
                    }
                    .padding(10)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 28))
                    .overlay(RoundedRectangle(cornerRadius: 28).stroke(Color.primary.opacity(0.06), lineWidth: 1))
                    .frame(maxWidth: 520)
                    .padding(.horizontal, 20).padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("집중 제어")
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
                        Button("종료 알림") { alertSettings = true }
                            .accessibilityIdentifier("focusAlertSettings")
                    } label: {
                        Image(systemName: keepScreenAwake ? "sun.max.fill" : "moon")
                    }.accessibilityLabel("집중 화면 설정")
                }
            }
        }
        .sheet(isPresented: $alertSettings) { FocusAlertSettingsView() }
        .sheet(item: $preparingStation) { station in
            if let goal = station.goal {
                FocusPreparationView(goal: goal, stationOverride: station, revisiting: revisiting, onStarted: {})
            }
        }
        .sheet(isPresented: $repeatingFree) {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 24) {
                        FreeFocusSetup(minutes: $repeatMinutes) {
                            if coordinator.startFree(duration: Double(repeatMinutes) * 60, tags: repeatTags) { repeatingFree = false }
                        }
                        TagSelectionButton(tags: $repeatTags)
                    }.padding(24)
                }.background(Color(.systemBackground))
                    .navigationTitle("자유 집중").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { repeatingFree = false } } }
                    .alert("시작하지 못했습니다", isPresented: Binding(get: { coordinator.errorMessage != nil }, set: { if !$0 { coordinator.errorMessage = nil } })) {
                        Button("확인") { coordinator.errorMessage = nil }
                    } message: { Text(coordinator.errorMessage ?? "") }
            }
        }
        .alert("변경 실패", isPresented: Binding(get: { coordinator.errorMessage != nil && preparingStation == nil && !alertSettings && !repeatingFree }, set: { if !$0 { coordinator.errorMessage = nil } })) {
            Button("확인") { coordinator.errorMessage = nil }
        } message: { Text(coordinator.errorMessage ?? "") }
        .onAppear(perform: updateScreenAwake)
        .onChange(of: keepScreenAwake) { _, _ in updateScreenAwake() }
        .onChange(of: scenePhase) { _, _ in updateScreenAwake() }
        .onChange(of: coordinator.active?.id) { _, _ in updateScreenAwake() }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .confirmationDialog("집중을 종료할까요?", isPresented: $ending, titleVisibility: .visible) {
            Button("저장하고 종료") { coordinator.finish() }
            if let station = coordinator.active?.station, let goal = station.goal {
                if goal.boardingStation?.id == station.id {
                    Button("단계 완료하고 종료") { _ = coordinator.completeStation(station) }
                }
                Button("목표 완료하고 종료") { _ = coordinator.completeGoal(goal) }
            }
            Button("기록 취소", role: .destructive) { coordinator.finish(cancelled: true) }
        }
    }
    private func pauseControl(_ session: FocusSession) -> some View {
        Button {
            if session.state == .paused { coordinator.resume() } else { coordinator.pause() }
        } label: {
            controlLabel(session.state == .paused ? "계속" : "일시정지",
                         symbol: session.state == .paused ? "play.fill" : "pause.fill")
                .foregroundStyle(Color(.systemBackground))
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(session.state == .paused ? "resumeFocus" : "pauseFocus")
        .transaction { $0.animation = nil; $0.disablesAnimations = true }
    }
    private func extendControl(_ session: FocusSession) -> some View {
        Menu {
            ForEach([5, 10, 25], id: \.self) { minutes in
                Button("이번 집중에 \(minutes)분 추가") { _ = coordinator.extendActive(minutes: minutes) }
                    .disabled(session.plannedSeconds + Double(minutes) * 60 > 28800)
            }
        } label: {
            controlLabel("시간 추가", symbol: "plus")
                .foregroundStyle(Color.primary)
        }
        .accessibilityIdentifier("extendFocus")
    }
    private var finishControl: some View {
        Button { ending = true } label: {
            controlLabel("종료", symbol: "stop.fill")
                .foregroundStyle(Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("집중 종료")
        .accessibilityIdentifier("finishFocus")
    }
    private func controlLabel(_ title: String, symbol: String) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                Label(title, systemImage: symbol)
                    .font(.body.weight(.medium))
                    .padding(.horizontal, 12).padding(.vertical, 12)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: symbol).font(.system(size: 19, weight: .semibold))
                    Text(title).font(.subheadline.weight(.medium)).fixedSize()
                }.padding(.vertical, 14)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .contentShape(RoundedRectangle(cornerRadius: 20))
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
