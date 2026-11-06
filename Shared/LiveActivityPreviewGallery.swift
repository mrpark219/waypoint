#if DEBUG
import SwiftUI
import Foundation
import WidgetKit

/// Only opened by the explicit UI-test argument; never substitutes for real system ActivityKit UI.
struct LiveActivityPreviewGallery: View {
    private var key: String {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-live-preview-state"), args.indices.contains(i + 1) else { return "running" }
        return args[i + 1]
    }
    private var sample: FocusAttributes.ContentState {
        .init(goal: "나만의 집중 관리 앱을 완성하는 여정", segment: "도심 중앙역 → 바닷가의 작은 등대역", station: "바닷가의 작은 등대역",
              remainingSeconds: key == "long" ? 28800 : 750,
              timerStart: .now.addingTimeInterval(key == "long" ? 0 : -750), timerEnd: .now.addingTimeInterval(key == "long" ? 28800 : 750),
              paused: key == "paused", finished: ["completed", "stopped", "cancelled"].contains(key), progress: 0.125,
              sessionProgress: key == "completed" ? 1 : 0.5, sessionStatus: key, focusedSeconds: 750)
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("실시간 현황 디자인 검증").font(.headline)
                Text("테스트용 미리보기 · \(key)").font(.caption).foregroundStyle(.secondary)
                HStack {
                    Text("Compact").font(.caption)
                    Spacer()
                    HStack {
                        LiveStatusSymbol(state: sample, stale: key == "expired")
                        Spacer().frame(width: 64)
                        LiveCountdown(state: sample, stale: key == "expired", compact: true)
                            .font(.caption2.weight(.semibold)).monospacedDigit().lineLimit(1).frame(width: 52)
                    }.foregroundStyle(.white).padding(12).background(.black, in: Capsule())
                    LiveStatusSymbol(state: sample, stale: key == "expired").padding(12).background(.black, in: Circle())
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        LiveIslandStatusText(state: sample, stale: key == "expired").font(.caption)
                        Spacer()
                        LiveCountdown(state: sample, stale: key == "expired", compact: true).font(.title3.monospacedDigit())
                    }
                    LiveExpandedDetails(state: sample, stale: key == "expired")
                }.foregroundStyle(.white).padding(16).background(.black, in: RoundedRectangle(cornerRadius: 28))
                Text("잠금 화면").font(.caption).foregroundStyle(.secondary)
                LiveJourneyView(state: sample, stale: key == "expired")
                    .background(WaypointStyle.liveBackground, in: RoundedRectangle(cornerRadius: 24))
                Text("StandBy 전체 화면 구성").font(.caption).foregroundStyle(.secondary)
                Color.clear.aspectRatio(740.0 / 260, contentMode: .fit)
                    .overlay {
                        GeometryReader { geometry in
                            LiveJourneyView(state: sample, stale: key == "expired", previewFullscreen: true)
                                .frame(width: 740, height: 260)
                                .background(WaypointStyle.standbyBackground, in: RoundedRectangle(cornerRadius: 24))
                                .scaleEffect(geometry.size.width / 740)
                                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                        }
                    }
            }.padding(20)
        }.background(Color(.systemGroupedBackground)).accessibilityIdentifier("livePreviewGallery")
    }
}
#endif
