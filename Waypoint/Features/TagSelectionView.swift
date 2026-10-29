import SwiftUI
import SwiftData

struct TagSelectionButton: View {
    @Binding var tags: [String]
    @State private var selecting = false
    var body: some View {
        Button { selecting = true } label: {
            HStack(spacing: 10) {
                Label("태그", systemImage: "tag")
                Spacer(minLength: 8)
                Text(tags.isEmpty ? "선택" : tags.joined(separator: ", "))
                    .foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("selectTags")
            .sheet(isPresented: $selecting) { TagSelectionView(tags: $tags) }
    }
}

struct TagSelectionView: View {
    @Binding var tags: [String]
    @Environment(\.dismiss) private var dismiss
    @Query private var goals: [Goal]
    @Query private var sessions: [FocusSession]
    @State private var name = ""
    private var choices: [String] { FocusTags.normalized(["공부", "개발", "회사 일", "개인 작업"] + goals.flatMap(\.tags) + sessions.flatMap(\.tags) + tags) }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("새 태그", text: $name).submitLabel(.done).onSubmit(add)
                            .accessibilityIdentifier("newTagName")
                        Button("추가", action: add).disabled(FocusTags.normalized([name]).isEmpty)
                            .accessibilityIdentifier("addTag")
                    }
                }
                Section {
                    ForEach(choices, id: \.self) { tag in
                        Button {
                            if tags.contains(where: { FocusTags.matches($0, tag) }) { tags.removeAll { FocusTags.matches($0, tag) } }
                            else { tags = FocusTags.normalized(tags + [tag]) }
                        } label: {
                            HStack {
                                Text(tag).foregroundStyle(.primary)
                                Spacer()
                                if tags.contains(where: { FocusTags.matches($0, tag) }) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }.frame(minHeight: 32).contentShape(Rectangle())
                        }.accessibilityIdentifier("tag_\(tag)")
                            .accessibilityAddTraits(tags.contains(where: { FocusTags.matches($0, tag) }) ? .isSelected : [])
                    }
                }
            }.navigationTitle("태그").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("완료") { dismiss() } } }
        }
    }
    private func add() {
        tags = FocusTags.normalized(tags + [name]); name = ""
    }
}

struct TagLabels: View {
    let tags: [String]
    var body: some View {
        if !tags.isEmpty {
            ViewThatFits(in: .horizontal) {
                Text(tags.map { "#\($0)" }.joined(separator: "  ")).fixedSize()
                Text(tags.map { "#\($0)" }.joined(separator: "  ")).fixedSize(horizontal: false, vertical: true)
            }.font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct RecordTagsEditor: View {
    let session: FocusSession
    @Environment(FocusCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @State private var tags: [String] = []
    @State private var loaded = false
    var body: some View {
        NavigationStack {
            Form { TagSelectionButton(tags: $tags) }
                .navigationTitle("기록 태그").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("저장") {
                        if coordinator.save({ session.tags = tags }) { coordinator.publish(); dismiss() }
                    } }
                }.onAppear { if !loaded { tags = session.tags; loaded = true } }
                .alert("저장하지 못했습니다", isPresented: Binding(get: { coordinator.errorMessage != nil }, set: { if !$0 { coordinator.errorMessage = nil } })) {
                    Button("확인") { coordinator.errorMessage = nil }
                } message: { Text(coordinator.errorMessage ?? "") }
        }
    }
}
