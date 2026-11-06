import SwiftUI

struct StationTimeExtensionRequest {
    let station: Station
    let minutes: Int
}

extension View {
    func confirmStationTimeExtension(_ request: Binding<StationTimeExtensionRequest?>, coordinator: FocusCoordinator) -> some View {
        background {
            Color.clear.alert("완료한 역을 다시 진행할까요?", isPresented: Binding(
            get: { request.wrappedValue != nil },
            set: { if !$0 { request.wrappedValue = nil } }
        ), presenting: request.wrappedValue) { pending in
            Button("시간 추가") { _ = coordinator.addStationTime(pending.station, minutes: pending.minutes) }
            Button("취소", role: .cancel) { }
        } message: { pending in
            let remaining = pending.station.remaining()
            Text("남아 있던 \(stationExtensionDuration(remaining)) + 추가 \(pending.minutes)분, 총 \(stationExtensionDuration(remaining + Double(pending.minutes) * 60))")
        }
        }
    }
}

private func stationExtensionDuration(_ seconds: TimeInterval) -> String {
    let value = max(0, Int(ceil(seconds)))
    return value % 60 == 0 ? "\(value / 60)분" : "\(value / 60)분 \(value % 60)초"
}

@MainActor func requestStationTimeExtension(_ station: Station, minutes: Int, coordinator: FocusCoordinator, request: Binding<StationTimeExtensionRequest?>) {
    if station.completedEarly { request.wrappedValue = StationTimeExtensionRequest(station: station, minutes: minutes) }
    else { _ = coordinator.addStationTime(station, minutes: minutes) }
}
