import SwiftUI

struct JourneyDetailView: View {
    let goal: Goal
    @Environment(FocusCoordinator.self) private var coordinator
    @State private var editing = false
    @State private var preparing = false
    @State private var timer = false
    @State private var startAfterPreparation = false
    @State private var showHistory = false
    @State private var revisitingStation: Station?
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
                    JourneyCard { VStack(alignment: .leading, spacing: 8) { Text("이 여정의 이유").font(.headline); KoreanText(goal.notes, color: .secondaryLabel) } }
                }
                history
            }.padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(goal.title).navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("여정 편집", systemImage: "pencil") { editing = true }.disabled(coordinator.active?.station?.goal?.id == goal.id) }
        .safeAreaInset(edge: .bottom) { bottomAction }
        .sheet(isPresented: $editing) { GoalEditorView(goal: goal) }
        .sheet(isPresented: $preparing, onDismiss: showPreparedTimer) { FocusPreparationView(goal: goal, onStarted: { startAfterPreparation = true }) }
        .sheet(item: $revisitingStation, onDismiss: showPreparedTimer) { station in
            FocusPreparationView(goal: goal, stationOverride: station, revisiting: true, onStarted: { startAfterPreparation = true })
        }
        .fullScreenCover(isPresented: $timer) { NavigationStack { FocusTimerView() } }
    }
    private func showPreparedTimer() {
        if startAfterPreparation { startAfterPreparation = false; timer = true }
    }
    private var overview: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(goal.isComplete ? "목적지 도착" : "나의 여정", systemImage: goal.isComplete ? "checkmark.seal.fill" : "ticket.fill")
                .font(.subheadline.weight(.semibold)).foregroundStyle(.blue)
            KoreanText(goal.isComplete ? "이번 목표에 도착했어요.\n다음 여정도 함께해요." : goal.boardingStation?.name ?? goal.title, style: .largeTitle, weight: .bold)
            if let station = goal.boardingStation {
                KoreanText("\(goal.origin(for: station)) → \(station.name)", style: .headline, color: .secondaryLabel)
                KoreanText("이 역까지 \(FocusFormat.duration(station.remaining(at: coordinator.now))) 남았어요", style: .subheadline, color: .secondaryLabel)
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
                Circle().fill(reached || current ? Color.blue.opacity(0.12) : Color.secondary.opacity(0.08)).frame(width: 40, height: 40)
                if reached { Image(systemName: "checkmark").foregroundStyle(.blue).fontWeight(.semibold) }
                else { Text(String(format: "%02d", index + 1)).font(.caption.bold().monospacedDigit()).foregroundStyle(current ? .blue : .secondary) }
            }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                KoreanText(station.name, style: .headline)
                Text("\(FocusFormat.duration(station.focusedSeconds(at: coordinator.now))) / \(FocusFormat.duration(station.targetSeconds))")
                    .font(.subheadline).foregroundStyle(.secondary)
                if current { Text(station.state == .waiting ? "출발을 기다리고 있어요" : "이어서 집중할 수 있어요").font(.caption).foregroundStyle(.blue) }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 8) {
                Text(station.state.title).font(.caption.weight(.semibold)).foregroundStyle(reached ? .blue : .secondary).fixedSize(horizontal: true, vertical: false)
                if reached {
                    Menu {
                        Button("한 번 더 집중", systemImage: "repeat") { revisitingStation = station }
                        ForEach([5, 15, 25], id: \.self) { minutes in
                            Button("목표에 \(minutes)분 추가") { _ = coordinator.addStationTime(station, minutes: minutes) }
                                .disabled(station.targetSeconds + Double(minutes) * 60 > 28800)
                        }
                    } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                        .accessibilityLabel("\(station.name) 추가 집중").disabled(coordinator.active != nil)
                }
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
            .accessibilityElement(children: .combine)
    }
    @ViewBuilder private var bottomAction: some View {
        if coordinator.active != nil {
            JourneyPrimaryButton(title: "집중으로 돌아가기", symbol: "timer") { timer = true }
                .padding(.horizontal, 20).padding(.vertical, 12).background(.bar)
        } else if goal.boardingStation != nil {
            JourneyPrimaryButton(title: "집중 준비", symbol: "play.fill") { preparing = true }
                .accessibilityIdentifier("prepareFocus").padding(.horizontal, 20).padding(.vertical, 12).background(.bar)
        }
    }
    @ViewBuilder private var history: some View {
        let sessions = goal.stations.flatMap(\.sessions).sorted { $0.startedAt > $1.startedAt }
        if !sessions.isEmpty {
            JourneyCard {
                DisclosureGroup("지나온 집중 \(sessions.count)회", isExpanded: $showHistory) {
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
