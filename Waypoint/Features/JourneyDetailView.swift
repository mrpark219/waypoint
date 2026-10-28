import SwiftUI

struct JourneyDetailView: View {
    let goal: Goal
    @Environment(FocusCoordinator.self) private var coordinator
    @State private var editing = false
    @State private var timer = false
    @State private var minutes = 25
    private var nextStation: Station? {
        goal.orderedStations.first { $0.state == .waiting || $0.state == .traveling }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(goal.isComplete ? "목적지에 도착했습니다" : "오늘도 선로 위에서").font(.subheadline.weight(.semibold)).foregroundStyle(.blue)
                    if !goal.notes.isEmpty { Text(goal.notes).foregroundStyle(.secondary) }
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(Int(goal.progress(at: coordinator.now) * 100))%").font(.system(.largeTitle, design: .rounded).bold())
                        Spacer()
                        Text("\(FocusFormat.duration(goal.focusedSeconds(at: coordinator.now))) / \(FocusFormat.duration(goal.targetSeconds))").font(.subheadline).foregroundStyle(.secondary)
                    }
                    ProgressView(value: goal.progress(at: coordinator.now))
                }
                JourneyRouteView(goal: goal, date: coordinator.now).padding(.horizontal, 4)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
                if let station = nextStation {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(station.state == .waiting ? "다음 출발을 기다리고 있어요" : "다음 도착역").font(.caption).foregroundStyle(.secondary)
                        Text(station.name).font(.title2.bold())
                        let ordered = goal.orderedStations
                        let index = ordered.firstIndex(where: { $0.id == station.id }) ?? 0
                        Text("현재 구간 · \(index > 0 ? ordered[index - 1].name : "출발지") → \(station.name)")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Text("도착까지 \(FocusFormat.duration(station.remaining()))").foregroundStyle(.secondary)
                        if station.state == .waiting {
                            Button("이 역으로 출발", systemImage: "tram.fill") { coordinator.depart(station) }
                                .buttonStyle(.borderedProminent).disabled(coordinator.active != nil)
                        } else {
                            Stepper("이번 집중 \(minutes)분", value: $minutes, in: 1...480)
                            Button("집중 운행 시작", systemImage: "play.fill") {
                                coordinator.start(station: station, duration: Double(minutes * 60))
                                if coordinator.active != nil { timer = true }
                            }.buttonStyle(.borderedProminent).disabled(coordinator.active != nil)
                        }
                        Text("도착 후에는 직접 다음 역으로 출발합니다. 초과 집중 시간은 현재 역에 보존됩니다.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
                } else if goal.isComplete {
                    Label("모든 역을 지나왔어요. 수고하셨습니다!", systemImage: "checkmark.seal.fill").foregroundStyle(.blue)
                }
                VStack(alignment: .leading, spacing: 18) {
                    Text("정차역").font(.headline)
                    ForEach(goal.orderedStations) { station in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: station.remaining() <= 0 ? "checkmark.circle.fill" : "circle.dotted").foregroundStyle(.blue)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(station.name).fontWeight(.medium)
                                Text("\(FocusFormat.duration(station.focusedSeconds())) / \(FocusFormat.duration(station.targetSeconds))").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(station.state.title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        }
                    }
                }
                let sessions = goal.stations.flatMap(\.sessions).sorted { $0.startedAt > $1.startedAt }
                if !sessions.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("집중 기록").font(.headline)
                        ForEach(sessions) { session in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(session.station?.name ?? "역")
                                    Text(session.startedAt, format: .dateTime.month().day().hour().minute()).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(session.state == .cancelled ? "취소" : FocusFormat.duration(session.elapsed())).font(.subheadline.monospacedDigit())
                            }
                        }
                    }
                }
            }.padding(24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(goal.title).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("여정 편집", systemImage: "pencil") { editing = true }.disabled(coordinator.active?.station?.goal?.id == goal.id)
            if coordinator.active != nil { Button("집중 화면", systemImage: "timer") { timer = true } }
        }
        .sheet(isPresented: $editing) { GoalEditorView(goal: goal) }
        .sheet(isPresented: $timer) { NavigationStack { FocusTimerView() } }
        .onAppear { minutes = min(480, max(1, Int(ceil((nextStation?.remaining() ?? 1500) / 60)))) }
    }
}
