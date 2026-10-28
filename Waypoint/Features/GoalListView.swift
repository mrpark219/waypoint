import SwiftUI
import SwiftData

struct GoalListView: View {
    @Query(sort: [SortDescriptor(\Goal.sortOrder), SortDescriptor(\Goal.createdAt)]) private var goals: [Goal]
    @Query private var sessions: [FocusSession]
    @Environment(\.modelContext) private var context
    @Environment(FocusCoordinator.self) private var coordinator
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var creating = false
    @State private var deleting: Goal?
    @State private var editing: Goal?
    @State private var preparing: Goal?
    @State private var showingTimer = false
    @State private var startAfterPreparation = false
    @State private var showingInfo = false
    @State private var notificationGoal: Goal?
    private var nextGoal: Goal? { goals.first { !$0.isComplete && $0.boardingStation != nil } }
    private var todaySeconds: Double { sessions.reduce(0) { $0 + $1.focusedSeconds(on: coordinator.now, at: coordinator.now) } }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    heading
                    if let session = coordinator.active { activeJourney(session) }
                    else if let goal = nextGoal { nextJourney(goal) }
                    else if goals.isEmpty { emptyState }
                    summary
                    if !goals.isEmpty {
                        if typeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 12) { goalSectionTitle; addGoalButton }
                        } else {
                            HStack { goalSectionTitle; Spacer(); addGoalButton }
                        }
                        ForEach(goals) { goal in goalCard(goal) }
                    }
                }.padding(20).padding(.bottom, 16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Waypoint").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("앱 안내", systemImage: "info.circle") { showingInfo = true } }
                ToolbarItem(placement: .topBarTrailing) { Button("목표 추가", systemImage: "plus") { creating = true }.accessibilityIdentifier("addGoal") }
            }
            .navigationDestination(item: $notificationGoal) { JourneyDetailView(goal: $0) }
            .onChange(of: GoalNavigation.shared.requestedGoalID, initial: true) { _, id in
                guard let id else { return }
                if let goal = goals.first(where: { $0.id == id }) {
                    notificationGoal = goal
                    if let activeGoal = coordinator.active?.station?.goal, activeGoal.id != goal.id {
                        GoalNavigation.shared.focusNotice = "\(goal.title)의 시작 알림을 받았어요. 현재 \(activeGoal.title)의 집중을 종료한 뒤 이 목표를 확인할 수 있습니다."
                    }
                } else { coordinator.errorMessage = "알림의 목표가 삭제되었거나 현재 저장소에서 찾을 수 없습니다." }
                GoalNavigation.shared.requestedGoalID = nil
            }
            .sheet(isPresented: $creating) { GoalEditorView(goal: nil, nextOrder: goals.count) }
            .sheet(item: $editing) { GoalEditorView(goal: $0) }
            .sheet(item: $preparing, onDismiss: {
                if startAfterPreparation { startAfterPreparation = false; showingTimer = true }
            }) { FocusPreparationView(goal: $0, onStarted: { startAfterPreparation = true }) }
            .fullScreenCover(isPresented: $showingTimer) { NavigationStack { FocusTimerView() } }
            .sheet(isPresented: $showingInfo) { appInfo }
            .confirmationDialog("이 여정과 모든 집중 기록을 삭제할까요?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
                Button("여정 삭제", role: .destructive) {
                    if let goal = deleting, coordinator.save({ context.delete(goal) }) { coordinator.publish() }
                    deleting = nil
                }
            }
        }
    }
    private var goalSectionTitle: some View { KoreanText("나의 목표와 여정", style: .title3, weight: .bold) }
    private var addGoalButton: some View {
        Button("추가", systemImage: "plus") { creating = true }.font(.subheadline.weight(.semibold))
    }
    private var heading: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("STAY ON TRACK.").font(.caption.weight(.bold)).tracking(2.5).foregroundStyle(.blue)
            KoreanText(WaypointBrand.motto, style: .largeTitle, weight: .bold)
            KoreanText(WaypointBrand.promise, style: .subheadline, color: .secondaryLabel)
        }.padding(.top, 12)
    }
    private var emptyState: some View {
        JourneyCard {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "tram.fill").font(.largeTitle).foregroundStyle(.blue)
                KoreanText("첫 목표부터, 오래 함께", style: .title2, weight: .bold)
                KoreanText("지금 마음에 둔 목표 하나면 충분해요.\n목표가 생길 때마다 새로운 노선을 이어가세요.", color: .secondaryLabel)
                JourneyPrimaryButton(title: "첫 여정 만들기", symbol: "plus") { creating = true }.accessibilityIdentifier("createGoal")
            }
        }
    }
    private var summary: some View {
        JourneyCard {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 20) { todaySummary; Divider(); arrivalSummary }
            } else {
                HStack(alignment: .top, spacing: 16) { todaySummary; Divider(); arrivalSummary }
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.accessibilityIdentifier("focusSummary")
    }
    private var todaySummary: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "sun.max").foregroundStyle(.secondary)
                KoreanText("오늘의 집중", style: .caption1, color: .secondaryLabel)
            }
            Text(FocusFormat.duration(todaySeconds)).font(.title2.bold()).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var arrivalSummary: some View {
        VStack(alignment: .leading, spacing: 6) {
            KoreanText("도착한 역", style: .caption1, color: .secondaryLabel)
            Text("\(goals.flatMap(\.stations).filter { $0.state == .arrived || $0.state == .completed }.count)개")
                .font(.title2.bold()).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func nextJourney(_ goal: Goal) -> some View {
        JourneyCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack { Label("다음 여정", systemImage: "ticket.fill").foregroundStyle(.blue); Spacer(); Text("출발 준비").font(.caption).foregroundStyle(.secondary) }
                KoreanText(goal.title, style: .title2, weight: .bold)
                if let station = goal.boardingStation {
                    KoreanText("\(goal.origin(for: station)) → \(station.name)", style: .headline)
                    KoreanText("도착까지 \(FocusFormat.duration(station.remaining(at: coordinator.now))) · 전체 \(Int(goal.progress(at: coordinator.now) * 100))%", style: .subheadline, color: .secondaryLabel)
                }
                JourneyPrimaryButton(title: "집중 준비", symbol: "play.fill") { preparing = goal }.accessibilityIdentifier("prepareFocus")
            }
        }
    }
    private func activeJourney(_ session: FocusSession) -> some View {
        let state = coordinator.content(for: session, at: coordinator.now)
        return Button { showingTimer = true } label: {
            VStack(alignment: .leading, spacing: 16) {
                HStack { Label(state.paused ? "잠시 정차 중" : "집중 운행 중", systemImage: state.paused ? "pause.fill" : "tram.fill"); Spacer(); Image(systemName: "arrow.up.right") }
                    .font(.subheadline.weight(.semibold))
                KoreanText(state.goal, style: .title2, weight: .bold, color: .white)
                HStack(alignment: .firstTextBaseline) {
                    Text(FocusFormat.clock(state.remainingSeconds)).font(.system(.largeTitle, design: .rounded).bold()).monospacedDigit()
                    Spacer()
                    Text("집중으로 돌아가기").font(.subheadline)
                }
                Text(state.segment).font(.caption).opacity(0.8)
            }.foregroundStyle(.white).padding(22).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.blue, in: RoundedRectangle(cornerRadius: 24))
        }.buttonStyle(.plain).accessibilityIdentifier("activeSession")
    }
    private func goalCard(_ goal: Goal) -> some View {
        JourneyCard {
            VStack(alignment: .leading, spacing: 14) {
                NavigationLink { JourneyDetailView(goal: goal) } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            KoreanText(goal.title, style: .headline)
                            Spacer()
                            Image(systemName: goal.isComplete ? "checkmark.seal.fill" : "chevron.right").foregroundStyle(goal.isComplete ? .blue : .secondary)
                        }
                        Text(goal.isComplete ? "모든 역에 도착했어요" : goal.boardingStation.map { "다음 역 · \($0.name)" } ?? "여정을 확인하세요")
                            .font(.subheadline).foregroundStyle(.secondary)
                        GoalStartLabel(goal: goal)
                        ProgressView(value: goal.progress(at: coordinator.now))
                        HStack {
                            Text(FocusFormat.duration(goal.focusedSeconds(at: coordinator.now)))
                            Spacer()
                            Text("\(Int(goal.progress(at: coordinator.now) * 100))%")
                        }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("goalDetails")
                HStack {
                    if !goal.isComplete {
                        Button("집중 준비", systemImage: "play.fill") { preparing = goal }.font(.subheadline.weight(.semibold)).disabled(coordinator.active != nil)
                    }
                    Spacer()
                    Menu {
                        Button("여정 편집", systemImage: "pencil") { editing = goal }.disabled(coordinator.active?.station?.goal?.id == goal.id)
                        Button("여정 삭제", systemImage: "trash", role: .destructive) { deleting = goal }.disabled(coordinator.active?.station?.goal?.id == goal.id)
                    } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .accessibilityLabel("\(goal.title) 관리")
                }
            }
        }
    }
    private var appInfo: some View {
        NavigationStack {
            Form {
                Section("Stay on Track.") {
                    KoreanText(WaypointBrand.motto, style: .title2, weight: .bold)
                    KoreanText(WaypointBrand.promise)
                }
                Section("기차를 닮은 집중") {
                    KoreanText(WaypointBrand.philosophy)
                    Label("방향과 시간은 출발 전에 정합니다", systemImage: "clock")
                    Label("잠시 정차해도 쌓인 시간은 그대로입니다", systemImage: "pause.circle")
                    Label("완료한 목표도 나의 여정으로 남습니다", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                    Text("여러 목표를 함께 관리할 수 있지만, 집중은 한 번에 하나만 실행됩니다. 일시정지한 운행도 종료한 뒤 다른 목표로 이동합니다.")
                }
                Section("화면을 잠가도 괜찮아요") {
                    Text("집중 시간은 실제 시각으로 계산합니다. 홈으로 나가거나 화면을 잠가도 운행은 계속되며 앱을 다시 열면 복원됩니다.")
                }
                Section("홈 화면 위젯") {
                    Label(SnapshotStore.sharedURL == nil ? "데이터 공유 설정이 필요합니다" : "데이터 공유가 연결되었습니다", systemImage: "square.grid.2x2")
                    Text("실시간 현황은 집중 시작 시 표시됩니다. 일반 위젯의 여정 기록 공유에는 앱과 위젯의 App Groups 설정이 필요합니다.").font(.footnote).foregroundStyle(.secondary)
                }
            }.navigationTitle("Waypoint 안내").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("완료") { showingInfo = false } } }
        }
    }
}
