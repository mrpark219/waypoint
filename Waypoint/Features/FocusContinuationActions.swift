import SwiftUI

struct FocusContinuationActions: View {
    let session: FocusSession
    let prepare: (Station, Bool) -> Void
    @Environment(FocusCoordinator.self) private var coordinator
    @State private var timeExtension: StationTimeExtensionRequest?
    var body: some View {
        if let station = session.station, let goal = station.goal {
            VStack(spacing: 14) {
                if let next = goal.boardingStation {
                    JourneyPrimaryButton(title: next.id == station.id ? "이어서" : "다음 역", symbol: "play.fill") { prepare(next, false) }
                        .accessibilityIdentifier("continueFocus")
                }
                if station.state == .arrived || station.state == .completed {
                    Button("한 번 더", systemImage: "repeat") { prepare(station, true) }
                        .buttonStyle(.bordered).controlSize(.large).accessibilityIdentifier("repeatStationFocus")
                }
                Menu {
                    ForEach([5, 15, 25], id: \.self) { minutes in
                        Button("역 목표에 \(minutes)분 추가") { requestStationTimeExtension(station, minutes: minutes, coordinator: coordinator, request: $timeExtension) }
                            .disabled(station.targetSeconds + Double(minutes) * 60 > 28800)
                    }
                } label: { Label("목표 시간 추가", systemImage: "plus.circle") }
                    .accessibilityIdentifier("addStationTime")

            }.frame(maxWidth: .infinity)
                .confirmStationTimeExtension($timeExtension, coordinator: coordinator)
        }
    }
}
