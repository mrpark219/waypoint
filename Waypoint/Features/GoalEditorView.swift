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
    @State private var validation: String?
    private var valid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !drafts.isEmpty &&
        drafts.allSatisfy { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (1...480).contains($0.minutes) }
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("목표") {
                    TextField("어디까지 나아갈까요?", text: $title).accessibilityIdentifier("goalTitle")
                    TextField("목표 설명", text: $notes, axis: .vertical).lineLimit(3...6)
                }
                Section {
                    ForEach($drafts) { $draft in
                        VStack(alignment: .leading, spacing: 10) {
                            TextField("역 이름", text: $draft.name).accessibilityIdentifier("stationName")
                            Stepper("집중 시간 \(draft.minutes)분", value: $draft.minutes, in: 1...480, step: 1)
                        }.padding(.vertical, 4)
                    }
                    .onDelete { drafts.remove(atOffsets: $0) }
                    .onMove { drafts.move(fromOffsets: $0, toOffset: $1) }
                    Button("역 추가", systemImage: "plus.circle") { drafts.append(StationDraft()) }
                } header: { Text("정차역") } footer: { Text("편집 버튼으로 역의 순서를 변경할 수 있습니다. 각 역은 1~480분으로 설정할 수 있습니다. 기록이 있는 역을 삭제하면 해당 집중 기록도 삭제됩니다.") }
                if let validation { Text(validation).foregroundStyle(.red) }
            }
            .navigationTitle(goal == nil ? "새 여정" : "여정 편집")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button("저장", action: commit).disabled(!valid).accessibilityIdentifier("saveGoal") }
                ToolbarItem(placement: .bottomBar) { EditButton() }
            }
            .onAppear {
                guard !loaded else { return }; loaded = true
                title = goal?.title ?? ""; notes = goal?.notes ?? ""
                drafts = goal?.orderedStations.map { StationDraft(id: $0.id, name: $0.name, minutes: Int($0.targetSeconds / 60)) } ?? [StationDraft()]
            }
        }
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
                // Editing restages the route in its new order while keeping all retained records.
                station.state = station.remaining() <= 0 ? .arrived : .waiting
                result.append(station)
            }
            model.stations = result
            model.reconcile()
        }) { coordinator.publish(); dismiss() }
    }
}
