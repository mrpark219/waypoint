import SwiftUI
import SwiftData

private struct StationDraft: Identifiable {
    var id: UUID = UUID()
    var name = ""
    var minutes = 25
}

struct GoalEditorView: View {
    let goal: Goal?
    var nextOrder = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(FocusCoordinator.self) private var coordinator
    @State private var title = ""
    @State private var notes = ""
    @State private var drafts: [StationDraft] = []
    @State private var loaded = false
    @State private var showNotes = false
    @State private var validation: String?
    @State private var pendingDeletion: Set<UUID> = []
    @State private var initialSignature = ""
    @State private var discarding = false
    private var valid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !drafts.isEmpty &&
        drafts.allSatisfy { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (1...480).contains($0.minutes) }
    }
    private var signature: String { title + "|" + notes + "|" + drafts.map { "\($0.id):\($0.name):\($0.minutes)" }.joined(separator: "|") }
    private var dirty: Bool { loaded && signature != initialSignature }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("예: 나만의 앱 완성하기", text: $title).font(.headline).accessibilityIdentifier("goalTitle")
                    DisclosureGroup("설명 추가 (선택)", isExpanded: $showNotes) {
                        TextField("이 여정이 나에게 중요한 이유", text: $notes, axis: .vertical).lineLimit(3...6)
                    }
                } header: { Text("어디까지 나아갈까요?") } footer: {
                    Text(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "목표 이름을 입력하면 여정을 저장할 수 있어요." : "완벽한 계획보다 작은 시작이 중요해요. 역은 나중에 추가할 수 있어요.")
                }
                Section {
                    ForEach($drafts) { $draft in
                        VStack(alignment: .leading, spacing: 14) {
                            TextField("역 이름", text: $draft.name).font(.headline).accessibilityIdentifier("stationName")
                            FocusDurationPicker(minutes: $draft.minutes)
                            if draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text("역 이름을 입력해 주세요.").font(.caption).foregroundStyle(.red)
                            } else if !(1...480).contains(draft.minutes) {
                                Text("집중 시간은 1~480분으로 설정해 주세요.").font(.caption).foregroundStyle(.red)
                            }
                        }.padding(.vertical, 8)
                    }
                    .onDelete(perform: removeDrafts)
                    .onMove { drafts.move(fromOffsets: $0, toOffset: $1) }
                    Button("다음 역 추가", systemImage: "plus.circle.fill") {
                        drafts.append(StationDraft(name: "\(drafts.count + 1)번째 역"))
                    }.padding(.vertical, 6)
                } header: { Text("정차역 · \(drafts.count)개") } footer: {
                    Text(drafts.isEmpty ? "여정에는 역이 하나 이상 필요해요." : "각 역까지 필요한 전체 집중 시간입니다. 한 번에 끝내지 않아도 여러 번 나누어 집중할 수 있어요.")
                }
                if let validation { Text(validation).foregroundStyle(.red) }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(goal == nil ? "새 여정" : "여정 편집")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { if dirty { discarding = true } else { dismiss() } } }
                ToolbarItem(placement: .primaryAction) { Button("저장", action: commit).fontWeight(.semibold).disabled(!valid).accessibilityIdentifier("saveGoal") }
                ToolbarItem(placement: .bottomBar) { EditButton().disabled(drafts.isEmpty) }
            }
            .interactiveDismissDisabled(dirty)
            .confirmationDialog("이 역과 집중 기록을 삭제할까요?", isPresented: Binding(get: { !pendingDeletion.isEmpty }, set: { if !$0 { pendingDeletion = [] } }), titleVisibility: .visible) {
                Button("역과 기록 삭제", role: .destructive) { drafts.removeAll { pendingDeletion.contains($0.id) }; pendingDeletion = [] }
            } message: { Text("여정을 저장하면 이 역의 집중 기록도 영구 삭제됩니다. 다른 역의 기록은 유지됩니다.") }
            .confirmationDialog("변경 내용을 저장하지 않고 닫을까요?", isPresented: $discarding, titleVisibility: .visible) {
                Button("변경 내용 버리기", role: .destructive) { dismiss() }
            }
            .alert("저장하지 못했습니다", isPresented: Binding(get: { coordinator.errorMessage != nil }, set: { if !$0 { coordinator.errorMessage = nil } })) {
                Button("확인") { coordinator.errorMessage = nil }
            } message: { Text(coordinator.errorMessage ?? "") }
            .onAppear {
                guard !loaded else { return }
                title = goal?.title ?? ""; notes = goal?.notes ?? ""; showNotes = !notes.isEmpty
                drafts = goal?.orderedStations.map { StationDraft(id: $0.id, name: $0.name, minutes: Int($0.targetSeconds / 60)) } ?? [StationDraft(name: "첫 번째 역")]
                loaded = true; initialSignature = signature
            }
        }
    }
    private func removeDrafts(_ offsets: IndexSet) {
        let ids = Set(offsets.map { drafts[$0].id })
        let recorded = goal?.stations.filter { ids.contains($0.id) && !$0.sessions.isEmpty } ?? []
        if recorded.isEmpty { drafts.removeAll { ids.contains($0.id) } }
        else { pendingDeletion = ids }
    }
    private func commit() {
        guard valid else { return }
        guard coordinator.active?.station?.goal?.id != goal?.id || goal == nil else {
            validation = "집중을 종료한 뒤 여정을 편집해 주세요."; return
        }
        if coordinator.save({
            let model = goal ?? Goal(title: title, sortOrder: nextOrder)
            if goal == nil { context.insert(model) }
            model.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            model.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            let existing = model.stations
            for station in existing where !drafts.contains(where: { $0.id == station.id }) { context.delete(station) }
            var result: [Station] = []
            for (index, draft) in drafts.enumerated() {
                let station = existing.first { $0.id == draft.id } ?? Station(name: draft.name, targetSeconds: Double(draft.minutes * 60))
                if station.modelContext == nil { context.insert(station) }
                station.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
                station.sortOrder = index; station.targetSeconds = Double(draft.minutes * 60); station.goal = model
                station.state = station.remaining() <= 0 ? .arrived : .waiting
                result.append(station)
            }
            model.stations = result
            model.reconcile()
        }) { coordinator.publish(); dismiss() }
    }
}
