import SwiftUI
import SwiftData
import UIKit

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
    @State private var iconName = "flag.fill"
    @State private var tags: [String] = []
    @State private var drafts: [StationDraft] = []
    @State private var loaded = false
    @State private var showNotes = false
    @State private var validation: String?
    @State private var pendingDeletion: Set<UUID> = []
    @State private var initialSignature = ""
    @State private var discarding = false
    @State private var hasPlannedStart = false
    @State private var plannedStart = Date.now.addingTimeInterval(3600)
    @State private var wantsReminder = false
    @State private var saving = false
    @State private var savedSuccessfully = false
    @State private var reminderNotice: String?
    private var valid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !drafts.isEmpty &&
        drafts.allSatisfy { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (1...480).contains($0.minutes) } &&
        scheduleIsValid
    }
    private var scheduleIsValid: Bool {
        GoalScheduleValidation.canSave(start: hasPlannedStart ? roundedStart : nil, reminderEnabled: wantsReminder,
                                       existingStart: goal?.plannedStartAt, existingReminderEnabled: goal?.startReminderEnabled ?? false)
    }
    private var roundedStart: Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: plannedStart)) ?? plannedStart
    }
    private var signature: String {
        title + "|" + notes + "|" + iconName + "|" + tags.joined(separator: ",") + "|\(hasPlannedStart)|\(wantsReminder)|\(Int(plannedStart.timeIntervalSince1970))|" + drafts.map { "\($0.id):\($0.name):\($0.minutes)" }.joined(separator: "|")
    }
    private var dirty: Bool { loaded && signature != initialSignature }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("목표 이름", text: $title).font(.headline).accessibilityIdentifier("goalTitle")
                    DisclosureGroup("메모", isExpanded: $showNotes) {
                        TextField("메모", text: $notes, axis: .vertical).lineLimit(3...6)
                    }
                } header: { Text("목표") }
                Section("아이콘") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 48))], spacing: 8) {
                        ForEach(GoalIcons.all, id: \.self) { symbol in
                            Button { iconName = symbol } label: {
                                Image(systemName: symbol).font(.title3)
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .foregroundStyle(iconName == symbol ? Color.accentColor : Color.secondary)
                                    .background(iconName == symbol ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                            }.buttonStyle(.plain).accessibilityLabel(GoalIcons.labels[symbol] ?? "아이콘")
                                .accessibilityIdentifier("goalIcon_\(symbol)")
                                .accessibilityAddTraits(iconName == symbol ? .isSelected : [])
                        }
                    }
                }
                Section { TagSelectionButton(tags: $tags) }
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
                    Text(drafts.isEmpty ? "역을 하나 이상 추가하세요." : "역별 누적 목표 시간")
                }
                Section {
                    Toggle("시작 시간", isOn: $hasPlannedStart).accessibilityIdentifier("scheduleStart")
                    if hasPlannedStart {
                        DatePicker("목표 시작", selection: $plannedStart, displayedComponents: [.date, .hourAndMinute])
                            .accessibilityIdentifier("plannedStartDate")
                        Toggle("시작 알림 받기", isOn: $wantsReminder).accessibilityIdentifier("startReminder")
                        if wantsReminder && !scheduleIsValid {
                            KoreanText("알림 시각은 지금 이후로 설정해 주세요.", style: .caption1, color: .systemRed)
                        }
                        if wantsReminder, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                            Link("iPhone 알림 설정 열기", destination: url).font(.footnote)
                        }
                    }
                } header: { Text("일정") } footer: {
                    Text("1회 알림")
                }
                if let validation { Text(validation).foregroundStyle(.red) }
            }
            .scrollContentBackground(.hidden)
            .background(Color(.systemBackground))
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(goal == nil ? "새 목표" : "목표 편집")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { if dirty { discarding = true } else { dismiss() } }.disabled(saving) }
                ToolbarItem(placement: .primaryAction) { Button("저장", action: commit).fontWeight(.semibold).disabled(!valid || saving).accessibilityIdentifier("saveGoal") }
                ToolbarItem(placement: .bottomBar) { EditButton().disabled(drafts.isEmpty) }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("입력 완료") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }.accessibilityIdentifier("dismissGoalKeyboard")
                }
            }
            .interactiveDismissDisabled(dirty || saving)
            .confirmationDialog("역과 기록을 삭제할까요?", isPresented: Binding(get: { !pendingDeletion.isEmpty }, set: { if !$0 { pendingDeletion = [] } }), titleVisibility: .visible) {
                Button("역과 기록 삭제", role: .destructive) { drafts.removeAll { pendingDeletion.contains($0.id) }; pendingDeletion = [] }
            } message: { Text("저장 시 이 역의 기록도 삭제됩니다.") }
            .confirmationDialog("변경 내용을 저장하지 않고 닫을까요?", isPresented: $discarding, titleVisibility: .visible) {
                Button("변경 내용 버리기", role: .destructive) { dismiss() }
            }
            .alert(savedSuccessfully ? "목표 저장됨" : "저장하지 못했습니다", isPresented: Binding(
                get: { coordinator.errorMessage != nil || reminderNotice != nil },
                set: { if !$0 { coordinator.errorMessage = nil; reminderNotice = nil } }
            )) {
                Button("확인") {
                    coordinator.errorMessage = nil; reminderNotice = nil
                    if savedSuccessfully { dismiss() }
                }
            } message: { Text(reminderNotice ?? coordinator.errorMessage ?? "") }
            .onChange(of: hasPlannedStart) { _, enabled in if !enabled { wantsReminder = false } }
            .onAppear {
                guard !loaded else { return }
                title = goal?.title ?? ""; notes = goal?.notes ?? ""; showNotes = !notes.isEmpty
                iconName = GoalIcons.valid(goal?.iconName ?? "flag.fill"); tags = goal?.tags ?? []
                drafts = goal?.orderedStations.map { StationDraft(id: $0.id, name: $0.name, minutes: Int($0.targetSeconds / 60)) } ?? [StationDraft(name: "첫 번째 역")]
                hasPlannedStart = goal?.plannedStartAt != nil
                plannedStart = goal?.plannedStartAt ?? Date.now.addingTimeInterval(3600)
                wantsReminder = goal?.startReminderEnabled ?? false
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
        saving = true
        if coordinator.save({
            let model = goal ?? Goal(title: title, sortOrder: nextOrder)
            if goal == nil { context.insert(model) }
            model.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            model.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            model.iconName = iconName; model.tags = tags
            model.plannedStartAt = hasPlannedStart ? roundedStart : nil
            model.startReminderEnabled = hasPlannedStart && wantsReminder
            model.reminderState = model.startReminderEnabled ? .pending : .off
            let existing = model.stations
            for station in existing where !drafts.contains(where: { $0.id == station.id }) { context.delete(station) }
            var result: [Station] = []
            for (index, draft) in drafts.enumerated() {
                let station = existing.first { $0.id == draft.id } ?? Station(name: draft.name, targetSeconds: Double(draft.minutes * 60))
                if station.modelContext == nil { context.insert(station) }
                station.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
                station.sortOrder = index; station.targetSeconds = Double(draft.minutes * 60); station.goal = model
                if !station.completedEarly { station.state = station.remaining() <= 0 ? .arrived : .waiting }
                result.append(station)
            }
            model.stations = result
            model.reconcile()
        }) {
            savedSuccessfully = true
            coordinator.publish()
            guard hasPlannedStart && wantsReminder else {
                saving = false; dismiss(); return
            }
            Task { @MainActor in
                let notice = await coordinator.synchronizeReminders(requestPermission: hasPlannedStart && wantsReminder)
                saving = false
                if hasPlannedStart && wantsReminder, let notice { reminderNotice = notice }
                else { dismiss() }
            }
        } else { saving = false }
    }
}
