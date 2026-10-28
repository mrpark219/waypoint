import SwiftUI

struct FocusTimerView: View {
    @Environment(FocusCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @State private var ending = false
    @ScaledMetric(relativeTo: .largeTitle) private var clockSize = 64.0
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            ScrollView {
                VStack(spacing: 24) {
                    if let session = coordinator.active {
                        let state = coordinator.content(for: session, at: timeline.date)
                        Text(state.goal).font(.title2.bold()).multilineTextAlignment(.center)
                        Label(state.segment, systemImage: "tram.fill").font(.subheadline).foregroundStyle(.secondary)
                        Text(FocusFormat.clock(session.remaining(at: timeline.date)))
                            .font(.system(size: clockSize, weight: .light, design: .rounded)).monospacedDigit()
                            .minimumScaleFactor(0.5).lineLimit(1)
                            .accessibilityLabel("남은 집중 시간 \(FocusFormat.clock(session.remaining(at: timeline.date)))")
                            .contentTransition(.numericText(countsDown: true))
                        Text(session.state == .paused ? "잠시 정차 중" : "목적지를 향해 집중 중").foregroundStyle(.blue)
                        ProgressView(value: min(1, session.elapsed(at: timeline.date) / session.plannedSeconds))
                        if let goal = session.station?.goal { JourneyRouteView(goal: goal, date: timeline.date) }
                        Button(session.state == .paused ? "다시 출발" : "일시정지", systemImage: session.state == .paused ? "play.fill" : "pause.fill") {
                            if session.state == .paused { coordinator.resume() } else { coordinator.pause() }
                        }.buttonStyle(.borderedProminent).controlSize(.large)
                        Button("집중 종료", role: .destructive) { ending = true }
                        Text("화면을 잠가도 시각을 기준으로 집중 시간을 계산합니다. 앱을 다시 열면 진행 중인 세션을 복원합니다.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    } else {
                        ContentUnavailableView("운행을 마쳤습니다", systemImage: "checkmark.circle", description: Text(coordinator.lastOutcome))
                        Button("여정으로 돌아가기") { dismiss() }.buttonStyle(.borderedProminent)
                    }
                    if let message = coordinator.activityMessage { Text(message).font(.footnote).foregroundStyle(.secondary) }
                }.padding(24)
            }
            .onChange(of: timeline.date) { _, date in coordinator.tick(at: date) }
        }
        .navigationTitle("집중 운행").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
        .confirmationDialog("집중을 종료할까요?", isPresented: $ending, titleVisibility: .visible) {
            Button("현재까지 기록하고 종료") { coordinator.finish() }
            Button("기록 없이 취소", role: .destructive) { coordinator.finish(cancelled: true) }
        }
    }
}
