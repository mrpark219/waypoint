import SwiftUI

struct FocusContinuationActions: View {
    let session: FocusSession
    let prepare: (Station, Bool) -> Void
    @Environment(FocusCoordinator.self) private var coordinator
    var body: some View {
        if let station = session.station, let goal = station.goal {
            VStack(spacing: 14) {
                if let next = goal.boardingStation {
                    JourneyPrimaryButton(title: next.id == station.id ? "이어서 집중" : "다음 역으로 출발", symbol: "play.fill") { prepare(next, false) }
                        .accessibilityIdentifier("continueFocus")
                }
                if station.state == .arrived || station.state == .completed {
                    Button("이 역에서 한 번 더 집중", systemImage: "repeat") { prepare(station, true) }
                        .buttonStyle(.bordered).controlSize(.large).accessibilityIdentifier("repeatStationFocus")
                }
                Menu {
                    ForEach([5, 15, 25], id: \.self) { minutes in
                        Button("역 목표에 \(minutes)분 추가") { _ = coordinator.addStationTime(station, minutes: minutes) }
                            .disabled(station.targetSeconds + Double(minutes) * 60 > 28800)
                    }
                } label: { Label("이 역의 목표 시간 추가", systemImage: "plus.circle") }
                    .accessibilityIdentifier("addStationTime")
                Text("쌓인 기록은 그대로 유지됩니다. 한 번 더 집중해도 이전 운행을 덮어쓰지 않아요.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity)
        }
    }
}
