import SwiftUI

struct JourneyCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
    }
}

struct JourneyPrimaryButton: View {
    let title: String
    var symbol = "tram.fill"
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
        }.buttonStyle(.borderedProminent).controlSize(.large).buttonBorderShape(.roundedRectangle(radius: 18))
    }
}

struct FocusDurationPicker: View {
    @Binding var minutes: Int
    var remainingMinutes: Int?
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
                TextField("분", value: $minutes, format: .number)
                    .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    .frame(minWidth: 50, maxWidth: 80).textFieldStyle(.roundedBorder)
                    .accessibilityLabel("집중 시간, 분").accessibilityIdentifier("focusMinutes")
                Text("분")
            }
        }
    }
    private var presets: some View {
        HStack { preset(25); preset(50); preset(90)
            if let remainingMinutes, ![25, 50, 90].contains(remainingMinutes) {
                preset(remainingMinutes, title: "도착까지")
            }
        }
    }
    private func preset(_ value: Int, title: String? = nil) -> some View {
        Button { minutes = min(480, max(1, value)) } label: {
            Text(title ?? "\(value)분").font(.subheadline.weight(.semibold)).padding(.horizontal, 14).padding(.vertical, 12)
                .background(minutes == value ? Color.blue : Color.blue.opacity(0.08), in: Capsule())
                .foregroundStyle(minutes == value ? Color.white : Color.blue)
        }.buttonStyle(.plain).accessibilityAddTraits(minutes == value ? .isSelected : [])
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
    @Environment(FocusCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 25
    @State private var initialized = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    KoreanText("방향과 시간을 정하고,\n선로에 맡겨 보세요.", style: .largeTitle, weight: .bold)
                    KoreanText("출발한 뒤에는 지금의 할 일에만 집중하세요.", color: .secondaryLabel)
                    if let station = selectedStation {
                        JourneyCard {
                            VStack(alignment: .leading, spacing: 16) {
                                HStack { Label("집중 승차권", systemImage: "ticket.fill").foregroundStyle(.blue); Spacer(); Text("WAYPOINT").font(.caption.weight(.semibold)).tracking(2) }
                                KoreanText(goal.title, style: .title2, weight: .bold)
                                Divider()
                                KoreanText("\(goal.origin(for: station)) → \(station.name)", style: .headline)
                                Text(revisiting ? "이 역에서 기록을 더 쌓는 운행" : "역 도착까지 \(FocusFormat.clock(station.remaining()))").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                            }
                        }
                        VStack(alignment: .leading, spacing: 12) {
                            Text("이번 집중 시간").font(.headline)
                            FocusDurationPicker(minutes: $minutes, remainingMinutes: revisiting ? nil : min(480, max(1, Int(ceil(station.remaining() / 60)))))
                            if (1...480).contains(minutes) {
                                JourneyTimetableView(minutes: minutes)
                            }
                            if !(1...480).contains(minutes) { Text("1~480분으로 설정해 주세요.").font(.footnote).foregroundStyle(.red) }
                            if !revisiting && Double(minutes) * 60 > station.remaining() {
                                KoreanText("도착 후 남는 집중 시간도 이 역의 기록에 보관됩니다.", style: .footnote, color: .secondaryLabel)
                            }
                        }
                        Label("정한 시간만큼 운행하고, 다음 출발은 내 페이스로.", systemImage: "hand.tap").font(.footnote).foregroundStyle(.secondary)
                    }
                }.padding(24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("출발 준비").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                if let station = selectedStation {
                    JourneyPrimaryButton(title: "\(minutes)분 집중 시작", symbol: "play.fill") {
                        if coordinator.board(station: station, duration: Double(minutes) * 60, revisiting: revisiting) {
                            onStarted(); dismiss()
                        }
                    }.accessibilityIdentifier("startFocus")
                        .disabled(!(1...480).contains(minutes) || coordinator.active != nil)
                        .padding(.horizontal, 24).padding(.vertical, 12).background(.bar)
                }
            }
            .onAppear {
                guard !initialized else { return }; initialized = true
                minutes = revisiting ? 25 : min(25, max(1, Int(ceil((selectedStation?.remaining() ?? 1500) / 60))))
            }
            .alert("출발하지 못했습니다", isPresented: Binding(get: { coordinator.errorMessage != nil }, set: { if !$0 { coordinator.errorMessage = nil } })) {
                Button("확인") { coordinator.errorMessage = nil }
            } message: { Text(coordinator.errorMessage ?? "") }
        }
    }
}

/// A session timetable: the time of this focus session, not the completion time of a long-term goal.
private struct JourneyTimetableView: View {
    let minutes: Int
    private var end: Date { Date.now.addingTimeInterval(Double(minutes) * 60) }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("이번 운행 시간표").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 16) {
                    entry("출발", value: "지금")
                    Spacer(minLength: 4)
                    entry("집중", value: "\(minutes)분")
                    Spacer(minLength: 4)
                    entry("종료 예정", value: end.formatted(date: .omitted, time: .shortened))
                }
                VStack(alignment: .leading, spacing: 12) {
                    entry("출발", value: "지금")
                    entry("집중", value: "\(minutes)분")
                    entry("종료 예정", value: end.formatted(date: .omitted, time: .shortened))
                }
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.blue.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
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
                } else { Text("시작 시각 · 알림 꺼짐").foregroundStyle(.secondary) }
            }.font(.caption).accessibilityElement(children: .combine)
        }
    }
}
