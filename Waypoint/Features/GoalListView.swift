import SwiftUI
import SwiftData

struct GoalListView: View {
    @Query(sort: [SortDescriptor(\Goal.sortOrder), SortDescriptor(\Goal.createdAt)]) private var goals: [Goal]
    @Environment(\.modelContext) private var context
    @Environment(FocusCoordinator.self) private var coordinator
    @State private var creating = false
    @State private var deleting: Goal?
    @State private var showingTimer = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Stay on Track.", systemImage: "tram.fill").font(.title2.bold()).foregroundStyle(.blue)
                        Text("작은 역을 지나, 나의 목적지까지.").foregroundStyle(.secondary)
                    }.padding(.vertical, 14).listRowBackground(Color.clear)
                }
                if coordinator.active != nil {
                    Section {
                        Button { showingTimer = true } label: {
                            Label("진행 중인 집중으로 돌아가기", systemImage: "timer").fontWeight(.semibold)
                        }.accessibilityIdentifier("activeSession")
                    }
                }
                if goals.isEmpty {
                    ContentUnavailableView("첫 여정을 시작하세요", systemImage: "point.topleft.down.to.point.bottomright.curvepath",
                                           description: Text("목표를 역으로 나누고, 집중하는 만큼 나아가세요."))
                        .listRowBackground(Color.clear)
                    Button("새 목표 만들기", systemImage: "plus") { creating = true }.accessibilityIdentifier("createGoal")
                } else {
                    Section("나의 여정") {
                        ForEach(goals) { goal in
                            NavigationLink { JourneyDetailView(goal: goal) } label: {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        Text(goal.title).font(.headline)
                                        Spacer()
                                        if goal.isComplete { Image(systemName: "checkmark.seal.fill").foregroundStyle(.blue) }
                                    }
                                    Text(goal.currentStation.map { "\($0.name) · \($0.state.title)" } ?? "목적지 도착").font(.subheadline).foregroundStyle(.secondary)
                                    ProgressView(value: goal.progress(at: coordinator.now))
                                    HStack {
                                        Text(FocusFormat.duration(goal.focusedSeconds(at: coordinator.now)))
                                        Spacer()
                                        Text("\(Int(goal.progress(at: coordinator.now) * 100))%")
                                    }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                }.padding(.vertical, 8)
                            }
                            .swipeActions {
                                Button("삭제", role: .destructive) {
                                    if coordinator.active?.station?.goal?.id == goal.id { coordinator.errorMessage = "진행 중인 집중을 종료한 뒤 여정을 삭제해 주세요." }
                                    else { deleting = goal }
                                }
                            }
                        }
                    }
                }
                if SnapshotStore.sharedURL == nil {
                    Section {
                        Label("위젯 데이터 공유는 App Groups 설정 후 사용할 수 있습니다.", systemImage: "square.grid.2x2")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Waypoint")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("목표 추가", systemImage: "plus") { creating = true }.accessibilityIdentifier("addGoal") } }
            .sheet(isPresented: $creating) { GoalEditorView(goal: nil, nextOrder: goals.count) }
            .sheet(isPresented: $showingTimer) { NavigationStack { FocusTimerView() } }
            .confirmationDialog("이 여정과 모든 집중 기록을 삭제할까요?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
                Button("여정 삭제", role: .destructive) {
                    if let goal = deleting, coordinator.save({ context.delete(goal) }) { coordinator.publish() }
                    deleting = nil
                }
            }
        }
    }
}
