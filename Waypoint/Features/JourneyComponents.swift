import SwiftUI
import UIKit

private struct KeyboardDismissControl: ViewModifier {
    let identifier: String
    @State private var keyboardVisible = false

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardVisible = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardVisible = false }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if keyboardVisible {
                    HStack {
                        Spacer()
                        Button("입력 완료") {
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        }.accessibilityIdentifier(identifier)
                    }.padding(.horizontal, 20).padding(.vertical, 8).background(.bar)
                }
            }
    }
}

extension View {
    func keyboardDismissControl(identifier: String) -> some View {
        modifier(KeyboardDismissControl(identifier: identifier))
    }
}

struct JourneyCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 24))
    }
}

struct JourneyPrimaryButton: View {
    let title: String
    let symbol: String
    var action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    private var displayTitle: String {
        guard typeSize.isAccessibilitySize else { return title }
        return title.replacingOccurrences(of: "분 집중 시작", with: "분\n집중 시작")
            .replacingOccurrences(of: "첫 여정 만들기", with: "첫 여정\n만들기")
    }
    var body: some View {
        Button(action: action) {
            Label { Text(displayTitle).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: symbol) }
                .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 10)
                .accessibilityLabel(title)
        }.buttonStyle(.borderedProminent).foregroundStyle(Color(.systemBackground)).controlSize(.large).buttonBorderShape(.roundedRectangle(radius: 18))
    }
}

struct FocusBackgroundNotice: View {
    var body: some View {
        Text("앱을 닫아도 집중 시간은 계속 흘러요.")
            .font(.footnote).foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct FocusDurationPicker: View {
    @Binding var minutes: Int
    var remainingMinutes: Int?
    var isSelected = true
    var selectCustom: () -> Void = {}
    @State private var input = ""
    @FocusState private var editing: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                presets
                ViewThatFits(in: .horizontal) {
                    HStack { preset(25); preset(50); preset(90) }
                    VStack(alignment: .leading) { preset(25); preset(50); preset(90) }
                }
            }
            HStack {
                Text("직접 설정").foregroundStyle(.secondary)
                Spacer()
                TextField("분", text: $input)
                    .focused($editing)
                    .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    .frame(minWidth: 50, maxWidth: 80).textFieldStyle(.roundedBorder)
                    .accessibilityLabel("집중 시간, 분").accessibilityIdentifier("focusMinutes")
                Text("분")
            }
        }
        .onAppear { input = String(minutes) }
        .onChange(of: input) { _, value in
            guard editing else { return }
            let parsed = Int(value) ?? 0
            if parsed != minutes { minutes = parsed }
        }
        .onChange(of: minutes) { _, value in if !editing { input = String(value) } }
        .onChange(of: editing) { _, focused in
            if focused { selectCustom() }
            else { input = String(minutes) }
        }
        .onChange(of: isSelected) { _, selected in if !selected { editing = false } }
    }
    private var presets: some View {
        HStack { preset(25); preset(50); preset(90)
            if let remainingMinutes, ![25, 50, 90].contains(remainingMinutes) {
                preset(remainingMinutes, title: "도착까지")
            }
        }
    }
    private func preset(_ value: Int, title: String? = nil) -> some View {
        Button { editing = false; minutes = min(480, max(1, value)); selectCustom() } label: {
            Text(title ?? "\(value)분").font(.subheadline.weight(.semibold)).padding(.horizontal, 14).padding(.vertical, 12)
                .background(isSelected && minutes == value ? Color.accentColor : Color.accentColor.opacity(0.08), in: Capsule())
                .foregroundStyle(isSelected && minutes == value ? Color(.systemBackground) : Color.accentColor)
        }.buttonStyle(.plain).accessibilityIdentifier("focusPreset\(value)")
            .accessibilityAddTraits(isSelected && minutes == value ? .isSelected : [])
    }
}

extension Goal {
    var boardingStation: Station? { orderedStations.first { $0.state == .waiting || $0.state == .traveling } }
    func origin(for station: Station) -> String {
        let ordered = orderedStations
        guard let index = ordered.firstIndex(where: { $0.id == station.id }), index > 0 else { return "출발지" }
        return ordered[index - 1].name
    }
}

struct FocusPreparationView: View {
    let goal: Goal
    var stationOverride: Station? = nil
    var revisiting = false
    var onStarted: () -> Void
    private var selectedStation: Station? { stationOverride ?? goal.boardingStation }
    private var durationIsValid: Bool {
        useRemaining && !revisiting ? (selectedStation?.remaining() ?? 0) > 0 : (1...480).contains(minutes)
    }
    @Environment(FocusCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 25
    @State private var initialized = false
    @State private var tags: [String] = []
    @State private var useRemaining = true
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let station = selectedStation {
                        JourneyCard {
                            VStack(alignment: .leading, spacing: 16) {
                                Label("목표", systemImage: "point.topleft.down.to.point.bottomright.curvepath").font(.caption).foregroundStyle(.secondary)
                                KoreanText(goal.title, style: .title2, weight: .bold)
                                Divider()
                                KoreanText("\(goal.origin(for: station)) → \(station.name)", style: .headline)
                                Text(revisiting ? "추가 집중" : "남은 시간 \(FocusFormat.clock(station.remaining()))").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                            }
                        }
                        TagSelectionButton(tags: $tags)
                        VStack(alignment: .leading, spacing: 12) {
                            Text("시간").font(.headline)
                            if !revisiting {
                                Button { useRemaining = true } label: {
                                    Label("남은 시간 \(FocusFormat.clock(station.remaining()))", systemImage: useRemaining ? "checkmark.circle.fill" : "circle")
                                        .font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                        .padding(.horizontal, 12)
                                        .background(Color.accentColor.opacity(useRemaining ? 0.10 : 0.03), in: RoundedRectangle(cornerRadius: 14))
                                }.buttonStyle(.plain).foregroundStyle(useRemaining ? Color.accentColor : Color.primary)
                                    .accessibilityIdentifier("useRemainingTime")
                                    .accessibilityAddTraits(useRemaining ? .isSelected : [])
                            }
                            FocusDurationPicker(minutes: Binding(get: { minutes }, set: { minutes = $0; useRemaining = false }),
                                                isSelected: !useRemaining || revisiting, selectCustom: { useRemaining = false })
                            if durationIsValid {
                                JourneyTimetableView(seconds: useRemaining && !revisiting ? station.remaining() : Double(minutes) * 60)
                            }
                            if !durationIsValid { Text("1~480분으로 설정해 주세요.").font(.footnote).foregroundStyle(.red) }
                        }
                    }
                }.padding(24)
            }
            .background(Color(.systemBackground))
            .navigationTitle("집중").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            }
            .keyboardDismissControl(identifier: "dismissFocusKeyboard")
            .safeAreaInset(edge: .bottom) {
                if let station = selectedStation {
                    VStack(spacing: 8) {
                        FocusBackgroundNotice()
                        JourneyPrimaryButton(title: "시작", symbol: "play.fill") {
                            let started = useRemaining && !revisiting
                                ? coordinator.boardRemaining(station: station, tags: tags)
                                : coordinator.board(station: station, duration: Double(minutes) * 60, revisiting: revisiting, tags: tags)
                            if started {
                                onStarted(); dismiss()
                            }
                        }.accessibilityIdentifier("startFocus")
                        .disabled(!durationIsValid || coordinator.active != nil)
                    }.padding(.horizontal, 24).padding(.vertical, 12).background(.bar)
                }
            }
            .onAppear {
                guard !initialized else { return }; initialized = true
                tags = goal.tags
                minutes = revisiting ? 25 : min(480, max(1, Int(ceil((selectedStation?.remaining() ?? 1500) / 60))))
            }
            .alert("출발하지 못했습니다", isPresented: Binding(get: { coordinator.errorMessage != nil }, set: { if !$0 { coordinator.errorMessage = nil } })) {
                Button("확인") { coordinator.errorMessage = nil }
            } message: { Text(coordinator.errorMessage ?? "") }
        }
    }
}

/// A session timetable: the time of this focus session, not the completion time of a long-term goal.
private struct JourneyTimetableView: View {
    let seconds: TimeInterval
    private var end: Date { Date.now.addingTimeInterval(seconds) }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("예정").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 16) {
                    entry("시작", value: "지금")
                    Spacer(minLength: 4)
                    entry("집중", value: FocusFormat.clock(seconds))
                    Spacer(minLength: 4)
                    entry("종료", value: end.formatted(date: .omitted, time: .shortened))
                }
                VStack(alignment: .leading, spacing: 12) {
                    entry("시작", value: "지금")
                    entry("집중", value: FocusFormat.clock(seconds))
                    entry("종료", value: end.formatted(date: .omitted, time: .shortened))
                }
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.accentColor.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
            .accessibilityElement(children: .combine)
    }
    private func entry(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit().fixedSize(horizontal: true, vertical: false)
        }
    }
}

struct GoalStartLabel: View {
    let goal: Goal
    var body: some View {
        if let date = goal.plannedStartAt {
            VStack(alignment: .leading, spacing: 4) {
                Label { Text(date, format: .dateTime.month().day().hour().minute()) } icon: { Image(systemName: "calendar.badge.clock") }
                if goal.startReminderEnabled {
                    Text(goal.reminderState.title)
                        .foregroundStyle(goal.reminderState == .denied || goal.reminderState == .failed ? Color.orange : Color.secondary)
                } else { Text("알림 꺼짐").foregroundStyle(.secondary) }
            }.font(.caption).accessibilityElement(children: .combine)
        }
    }
}
