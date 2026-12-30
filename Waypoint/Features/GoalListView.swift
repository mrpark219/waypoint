import SwiftUI
import SwiftData

private enum WorkspaceTab: Hashable { case focus, goals, records }

struct GoalListView: View {
    @Query(sort: [SortDescriptor(\Goal.sortOrder), SortDescriptor(\Goal.createdAt)]) private var goals: [Goal]
    @Query(sort: \FocusSession.startedAt, order: .reverse) private var sessions: [FocusSession]
    @Environment(\.modelContext) private var context
    @Environment(FocusCoordinator.self) private var coordinator
    @State private var tab: WorkspaceTab = .focus
    @State private var path: [UUID] = []
    @State private var creating = false
    @State private var alertSettings = false
    @State private var deleting: Goal?
    @State private var editing: Goal?
    @State private var preparing: Goal?
    @State private var startAfterPreparation = false
    @State private var minutes = 25
    @State private var focusTags: [String] = []
    @State private var deletingRecord: FocusSession?
    @State private var editingRecord: FocusSession?
    @State private var tagFilter: String?
    private var todaySeconds: Double { sessions.reduce(0) { $0 + $1.focusedSeconds(on: coordinator.now, at: coordinator.now) } }
    private var recordedSessions: [FocusSession] { sessions.filter { !$0.state.isActive && $0.state != .cancelled } }
    private var savedSessions: [FocusSession] { recordedSessions.filter { session in
        guard let tagFilter else { return true }
        return session.tags.contains { FocusTags.matches($0, tagFilter) }
    } }

    var body: some View {
        NavigationStack(path: $path) {
            TabView(selection: $tab) {
                Group { if coordinator.isTimerPresented { Color(.systemBackground) } else { focusPage } }.tabItem { Label("집중", systemImage: "timer") }.tag(WorkspaceTab.focus)
                Group { if coordinator.isTimerPresented { Color(.systemBackground) } else { goalsPage } }.tabItem { Label("목표", systemImage: "point.topleft.down.to.point.bottomright.curvepath") }.tag(WorkspaceTab.goals)
                Group { if coordinator.isTimerPresented { Color(.systemBackground) } else { recordsPage } }.tabItem { Label("기록", systemImage: "chart.bar.xaxis") }.tag(WorkspaceTab.records)
            }
            .accessibilityHidden(coordinator.isTimerPresented || creating || editing != nil || preparing != nil)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                if let goal = goals.first(where: { $0.id == id }) { JourneyDetailView(goal: goal) }
                else { ContentUnavailableView("목표 없음", systemImage: "flag") }
            }
            .onChange(of: GoalNavigation.shared.requestedGoalID, initial: true) { _, id in
                guard let id else { return }
                if let goal = goals.first(where: { $0.id == id }) {
                    tab = .goals; path = [goal.id]
                    if let session = coordinator.active {
                        GoalNavigation.shared.focusNotice = "\(goal.title) 시작 알림 · 현재 집중 종료 후 확인"
                        if session.station?.goal?.id == goal.id { GoalNavigation.shared.focusNotice = nil }
                    }
                } else { coordinator.errorMessage = "삭제된 목표입니다." }
                GoalNavigation.shared.requestedGoalID = nil
            }
            .onChange(of: GoalNavigation.shared.requestedFocusHome, initial: true) { _, requested in
                guard requested else { return }
                tab = .focus; path = []
                coordinator.openFocus(sessionID: GoalNavigation.shared.requestedSessionID)
                GoalNavigation.shared.requestedSessionID = nil
                GoalNavigation.shared.requestedFocusHome = false
            }
            .sheet(isPresented: $alertSettings) { FocusAlertSettingsView() }
            .sheet(isPresented: $creating) { GoalEditorView(goal: nil, nextOrder: goals.count) }
            .sheet(item: $editing) { GoalEditorView(goal: $0) }
            .sheet(item: $preparing, onDismiss: {
                if startAfterPreparation { startAfterPreparation = false; coordinator.isTimerPresented = true }
            }) { FocusPreparationView(goal: $0, onStarted: { startAfterPreparation = true }) }
            .confirmationDialog("목표를 삭제할까요?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { goal in
                Button("삭제", role: .destructive) {
                    _ = coordinator.deleteGoal(goal)
                    deleting = nil
                }
            } message: { _ in Text("집중 기록은 남습니다.") }
            .confirmationDialog("이 기록을 삭제할까요?", isPresented: Binding(get: { deletingRecord != nil }, set: { if !$0 { deletingRecord = nil } }), titleVisibility: .visible, presenting: deletingRecord) { session in
                Button("기록 삭제", role: .destructive) {
                    _ = coordinator.deleteRecord(session)
                    deletingRecord = nil
                }.accessibilityIdentifier("confirmRecordDeletion")
            } message: { _ in Text("집중 시간 합계에서도 제외됩니다.") }
            .sheet(item: $editingRecord) { session in RecordTagsEditor(session: session) }
            .alert("변경하지 못했습니다", isPresented: Binding(get: { coordinator.errorMessage != nil && !coordinator.isTimerPresented && !creating && !alertSettings && editing == nil && editingRecord == nil && preparing == nil && path.isEmpty }, set: { if !$0 { coordinator.errorMessage = nil } })) {
                Button("확인") { coordinator.errorMessage = nil }
            } message: { Text(coordinator.errorMessage ?? "") }
        }
    }
    private var focusPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                HStack {
                    pageTitle("집중")
                    Spacer()
                    Button { alertSettings = true } label: { Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44) }
                        .accessibilityLabel("종료 알림 설정").accessibilityIdentifier("focusAlertSettings")
                }
                if let session = coordinator.active {
                    activeFocus(session)
                } else {
                    FreeFocusSetup(minutes: $minutes, showsStartButton: false) {
                        if coordinator.startFree(duration: Double(minutes) * 60, tags: focusTags) { coordinator.isTimerPresented = true }
                    }
                }
                if coordinator.active == nil { TagSelectionButton(tags: $focusTags) }
                HStack {
                    Text("오늘").foregroundStyle(.secondary)
                    Spacer()
                    Text(FocusFormat.duration(todaySeconds)).monospacedDigit().fontWeight(.semibold)
                }.font(.subheadline).padding(.horizontal, 4).accessibilityIdentifier("todayFocus")
                if let goal = goals.first(where: { !$0.isComplete }), let station = goal.boardingStation {
                    Button { preparing = goal } label: {
                        HStack(spacing: 14) {
                            Image(systemName: GoalIcons.valid(goal.iconName)).foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 5) {
                                KoreanText(goal.title, style: .subheadline, weight: .semibold)
                                Text(station.name).font(.caption).foregroundStyle(.secondary)
                            }
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }.padding(20).background(.background, in: RoundedRectangle(cornerRadius: 20))
                    }.buttonStyle(.plain).disabled(coordinator.active != nil).accessibilityIdentifier("prepareFocus")
                }
            }.padding(24)
        }.background(Color(.systemBackground))
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if coordinator.active == nil {
                    VStack(spacing: 8) {
                        FocusBackgroundNotice()
                        JourneyPrimaryButton(title: "시작", symbol: "play.fill") {
                            if coordinator.startFree(duration: Double(minutes) * 60, tags: focusTags) { coordinator.isTimerPresented = true }
                        }.accessibilityIdentifier("startFreeFocus")
                    }.padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 16).background(.bar)
                }
            }
    }
    private var goalsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                pageTitle("목표")
                Button { creating = true } label: {
                    Label("새 목표", systemImage: "plus").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 10)
                }.buttonStyle(.bordered).controlSize(.large).accessibilityIdentifier("createGoal")
                if goals.isEmpty { Text("목표 없음").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 48) }
                ForEach(goals) { goal in goalCard(goal) }
            }.padding(24)
        }.background(Color(.systemBackground))
    }
    private var recordsPage: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                pageTitle("기록")
                HStack(alignment: .firstTextBaseline) {
                    Text(tagFilter == nil ? "오늘" : "오늘 전체").foregroundStyle(.secondary)
                    Spacer()
                    Text(FocusFormat.duration(todaySeconds)).font(.title.bold()).monospacedDigit()
                }.padding(.vertical, 16)
                Menu {
                    Button("전체") { tagFilter = nil }
                    ForEach(FocusTags.normalized(recordedSessions.flatMap(\.tags)), id: \.self) { tag in
                        Button(tag) { tagFilter = tag }
                    }
                } label: { Label(tagFilter ?? "모든 태그", systemImage: "line.3.horizontal.decrease") }
                    .accessibilityIdentifier("recordTagFilter")
                if savedSessions.isEmpty {
                    VStack(spacing: 12) {
                        Text(tagFilter == nil ? "기록 없음" : "이 태그의 기록이 없습니다").foregroundStyle(.secondary)
                        if tagFilter != nil {
                            Button("전체 보기") { tagFilter = nil }
                                .accessibilityIdentifier("clearRecordTagFilter")
                        }
                    }.frame(maxWidth: .infinity).padding(.vertical, 48)
                }
                ForEach(savedSessions) { session in
                    HStack(alignment: .top, spacing: 16) {
                        Group {
                            if session.station == nil && session.goalTitle.isEmpty {
                                Image(systemName: "timer")
                            } else {
                                ExpressTrainIcon(width: 17)
                            }
                        }
                        .frame(width: 19, height: 18)
                        .foregroundStyle(.secondary)
                        .padding(.top, 3)
                        VStack(alignment: .leading, spacing: 6) {
                            KoreanText(session.displayGoal, style: .headline)
                            if !session.displayStation.isEmpty { Text(session.displayStation).font(.caption).foregroundStyle(.secondary) }
                            TagLabels(tags: session.tags)
                            Text(session.startedAt, format: .dateTime.month().day().hour().minute()).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(FocusFormat.clock(session.elapsed())).font(.subheadline.monospacedDigit()).fixedSize()
                            Menu {
                                Button("태그 편집", systemImage: "tag") { editingRecord = session }
                                Button("기록 삭제", systemImage: "trash", role: .destructive) { deletingRecord = session }
                            } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                                .accessibilityLabel("기록 관리").accessibilityIdentifier("recordMenu")
                        }
                    }.padding(.vertical, 18).overlay(alignment: .bottom) { Divider() }
                        .accessibilityElement(children: .contain).accessibilityIdentifier("focusRecord")
                }
            }.padding(24)
        }.background(Color(.systemBackground))
    }
    private func pageTitle(_ title: String) -> some View {
        Text(title).font(.system(.largeTitle).weight(.semibold)).padding(.top, 8)
    }
    private func activeFocus(_ session: FocusSession) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(session.state == .paused ? "일시정지" : "집중 중").font(.subheadline).foregroundStyle(.secondary)
            KoreanText(session.displayGoal, style: .title2, weight: .semibold)
            Text(FocusFormat.clock(session.remaining(at: coordinator.now))).font(.system(size: 64, weight: .light, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            JourneyPrimaryButton(title: "계속", symbol: "play.fill") { coordinator.isTimerPresented = true }.accessibilityIdentifier("activeSession")
        }.padding(24).background(.background, in: RoundedRectangle(cornerRadius: 28))
    }
    private func goalCard(_ goal: Goal) -> some View {
        JourneyCard {
            VStack(alignment: .leading, spacing: 18) {
                NavigationLink(value: goal.id) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: GoalIcons.valid(goal.iconName)).foregroundStyle(.tint)
                            KoreanText(goal.title, style: .headline)
                            Image(systemName: goal.isComplete ? "checkmark.circle.fill" : "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }
                        if let station = goal.boardingStation { Text(station.name).font(.subheadline).foregroundStyle(.secondary) }
                        TagLabels(tags: goal.tags)
                        GoalStartLabel(goal: goal)
                        ProgressView(value: goal.progress(at: coordinator.now))
                        HStack {
                            Text(FocusFormat.duration(goal.focusedSeconds(at: coordinator.now)))
                            Spacer(); Text("\(Int(goal.progress(at: coordinator.now) * 100))%")
                        }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("goalDetails")
                HStack {
                    if !goal.isComplete {
                        Button("집중", systemImage: "play.fill") { preparing = goal }.font(.subheadline.weight(.semibold))
                            .disabled(coordinator.active != nil).accessibilityIdentifier("prepareFocus")
                    }
                    Spacer()
                    Menu {
                        Button("편집", systemImage: "pencil") { editing = goal }.disabled(coordinator.active?.station?.goal?.id == goal.id)
                        Button("삭제", systemImage: "trash", role: .destructive) { deleting = goal }.disabled(coordinator.active?.station?.goal?.id == goal.id)
                    } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .accessibilityLabel("\(goal.title) 관리")
                }
            }
        }
    }
}
