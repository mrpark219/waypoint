import SwiftUI

struct JourneyDetailView: View {
    let goal: Goal
    @Environment(FocusCoordinator.self) private var coordinator
    @State private var editing = false
    @State private var deleting = false
    @State private var completing = false
    @State private var completingStation: Station?
    @Environment(\.dismiss) private var dismiss
    @State private var preparing = false
    @State private var startAfterPreparation = false
    @State private var showHistory = false
    @State private var revisitingStation: Station?
    @State private var timeExtension: StationTimeExtensionRequest?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                overview
                JourneyCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("나의 노선", systemImage: "point.topleft.down.to.point.bottomright.curvepath").font(.headline)
                        JourneyRouteView(goal: goal, date: coordinator.now, compact: true)
                    }
                }
                VStack(alignment: .leading, spacing: 18) {
                    HStack { Text("정차역").font(.title3.bold()); Spacer(); Text("\(goal.stations.count)개 역").font(.subheadline).foregroundStyle(.secondary) }
                    ForEach(Array(goal.orderedStations.enumerated()), id: \.element.id) { index, station in
                        stationRow(station, index: index)
                    }
                }
                if !goal.notes.isEmpty {
                    JourneyCard { VStack(alignment: .leading, spacing: 8) { Text("메모").font(.headline); KoreanText(goal.notes, color: .secondaryLabel) } }
                }
                history
            }.padding(20)
        }
        .background(Color(.systemBackground))
        .toolbar(.visible, for: .navigationBar)
        .navigationTitle(goal.title).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Button("편집", systemImage: "pencil") { editing = true }
                    .disabled(coordinator.active?.station?.goal?.id == goal.id)
                if !goal.isComplete { Button("목표 완료", systemImage: "checkmark.circle") { completing = true }.accessibilityIdentifier("requestGoalCompletion").disabled(coordinator.active != nil) }
                Button("목표 삭제", systemImage: "trash", role: .destructive) { deleting = true }
                    .disabled(coordinator.active?.station?.goal?.id == goal.id)
            } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                .accessibilityLabel("목표 관리").accessibilityIdentifier("goalManagement")
        }
        .safeAreaInset(edge: .bottom) { bottomAction }
        .sheet(isPresented: $editing) { GoalEditorView(goal: goal) }
        .sheet(isPresented: $preparing, onDismiss: showPreparedTimer) { FocusPreparationView(goal: goal, onStarted: { startAfterPreparation = true }) }
        .sheet(item: $revisitingStation, onDismiss: showPreparedTimer) { station in
            FocusPreparationView(goal: goal, stationOverride: station, revisiting: true, onStarted: { startAfterPreparation = true })
        }
        .confirmationDialog("목표를 삭제할까요?", isPresented: $deleting, titleVisibility: .visible) {
            Button("목표 삭제", role: .destructive) { if coordinator.deleteGoal(goal) { dismiss() } }.accessibilityIdentifier("confirmGoalDeletion")
        } message: { Text("집중 기록은 남습니다.") }
        .confirmationDialog("목표를 완료할까요?", isPresented: $completing, titleVisibility: .visible) {
            Button("목표 완료") { _ = coordinator.completeGoal(goal) }.accessibilityIdentifier("confirmGoalCompletion")
        } message: { Text("남은 단계도 완료됩니다. 실제 집중 시간은 그대로 남습니다.") }
        .confirmationDialog("이 단계를 완료할까요?", isPresented: Binding(get: { completingStation != nil }, set: { if !$0 { completingStation = nil } }), titleVisibility: .visible, presenting: completingStation) { station in
            Button("단계 완료") {
                _ = coordinator.completeStation(station)
                completingStation = nil
            }
        } message: { _ in Text("예상 시간을 채우지 않아도 다음 단계로 넘어갑니다.") }
        .confirmStationTimeExtension($timeExtension, coordinator: coordinator)
        .alert("변경하지 못했습니다", isPresented: Binding(get: { coordinator.errorMessage != nil && !coordinator.isTimerPresented && !editing && !preparing && revisitingStation == nil }, set: { if !$0 { coordinator.errorMessage = nil } })) {
            Button("확인") { coordinator.errorMessage = nil }
        } message: { Text(coordinator.errorMessage ?? "") }
    }
    private func showPreparedTimer() {
        if startAfterPreparation { startAfterPreparation = false; coordinator.isTimerPresented = true }
    }
    private var overview: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(goal.isComplete ? "완료" : "진행", systemImage: goal.isComplete ? "checkmark.seal.fill" : "ticket.fill")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Color.accentColor)
            HStack(spacing: 12) {
                Image(systemName: GoalIcons.valid(goal.iconName)).font(.title2).foregroundStyle(.tint)
                KoreanText(goal.title, style: .title2, weight: .bold)
            }
            TagLabels(tags: goal.tags)
            if let station = goal.boardingStation {
                KoreanText("\(goal.origin(for: station)) → \(station.name)", style: .headline, color: .secondaryLabel)
                KoreanText("남은 시간 \(FocusFormat.duration(station.remaining(at: coordinator.now)))", style: .subheadline, color: .secondaryLabel)
            }
            GoalStartLabel(goal: goal)
            ProgressView(value: goal.progress(at: coordinator.now))
            HStack {
                Text("전체 \(Int(goal.progress(at: coordinator.now) * 100))%")
                Spacer()
                Text("\(FocusFormat.duration(goal.focusedSeconds(at: coordinator.now))) 집중")
            }.font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
        }.padding(.vertical, 12)
    }
    private func stationRow(_ station: Station, index: Int) -> some View {
        let reached = station.state == .arrived || station.state == .completed
        let current = goal.boardingStation?.id == station.id
        return HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle().fill(reached || current ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.08)).frame(width: 40, height: 40)
                if reached { Image(systemName: "checkmark").foregroundStyle(Color.accentColor).fontWeight(.semibold) }
                else { Text(String(format: "%02d", index + 1)).font(.caption.bold().monospacedDigit()).foregroundStyle(current ? Color.accentColor : Color.secondary) }
            }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                KoreanText(station.name, style: .headline)
                Text(station.completedEarly
                     ? "실제 \(FocusFormat.duration(station.focusedSeconds(at: coordinator.now))) · 예상 \(FocusFormat.duration(station.targetSeconds))"
                     : "\(FocusFormat.duration(station.focusedSeconds(at: coordinator.now))) / \(FocusFormat.duration(station.targetSeconds))")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 8) {
                Text(station.state.title).font(.caption.weight(.semibold)).foregroundStyle(reached ? Color.accentColor : Color.secondary).fixedSize(horizontal: true, vertical: false)
                if reached || current {
                    Menu {
                        if current && !reached {
                            Button("단계 완료", systemImage: "checkmark.circle") { completingStation = station }
                        }
                        if reached {
                            Button("한 번 더 집중", systemImage: "repeat") { revisitingStation = station }
                            ForEach([5, 15, 25], id: \.self) { minutes in
                                Button("목표에 \(minutes)분 추가") { requestStationTimeExtension(station, minutes: minutes, coordinator: coordinator, request: $timeExtension) }
                                .disabled(station.targetSeconds + Double(minutes) * 60 > 28800)
                        }
                        }
                    } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                        .accessibilityLabel("\(station.name) 관리").disabled(coordinator.active != nil)
                }
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
            .accessibilityElement(children: .contain)
    }
    @ViewBuilder private var bottomAction: some View {
        if coordinator.active != nil {
            JourneyPrimaryButton(title: "집중으로 돌아가기", symbol: "timer") { coordinator.isTimerPresented = true }
                .padding(.horizontal, 20).padding(.vertical, 12).background(.bar)
        } else if goal.boardingStation != nil {
            JourneyPrimaryButton(title: "집중", symbol: "play.fill") { preparing = true }
                .accessibilityIdentifier("prepareFocus").padding(.horizontal, 20).padding(.vertical, 12).background(.bar)
        }
    }
    @ViewBuilder private var history: some View {
        let sessions = goal.stations.flatMap(\.sessions).sorted { $0.startedAt > $1.startedAt }
        if !sessions.isEmpty {
            JourneyCard {
                DisclosureGroup("기록 \(sessions.count)개", isExpanded: $showHistory) {
                    VStack(spacing: 16) {
                        ForEach(sessions) { session in
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(session.station?.name ?? "역").font(.subheadline.weight(.semibold))
                                    Text(session.startedAt, format: .dateTime.month().day().hour().minute()).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(session.state == .cancelled ? "취소" : FocusFormat.duration(session.elapsed(at: coordinator.now))).font(.subheadline.monospacedDigit())
                            }
                        }
                    }.padding(.top, 16)
                }.font(.headline)
            }
        }
    }
}
