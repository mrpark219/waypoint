#if DEBUG
import SwiftUI

struct WidgetLayoutReview: View {
    private var mode: String {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-widget-layout-state"), args.indices.contains(index + 1) else { return "idle" }
        return args[index + 1]
    }
    private var snapshot: WidgetSnapshot {
        var value = WidgetSnapshot.empty
        value.generatedAt = .now
        if mode != "idle" {
            value.goal = "앱을 완성하고 꾸준히 개선하는 나만의 장기 목표"
            value.station = mode == "paused" ? "자료 정리와 화면 설계를 마치는 첫 번째 단계" : "외부 연동 스터디 복습"
            value.todaySeconds = 720
            value.sessionStatus = mode == "paused" ? "paused" : "running"
            value.sessionStart = .now.addingTimeInterval(-720)
            value.sessionEnd = .now.addingTimeInterval(28080)
            value.sessionRemaining = 28080
            value.sessionProgress = 0.025
        }
        return value
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("위젯 크기 검증").font(.headline)
                Text("샘플 데이터 · \(mode)").font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 14) {
                    tile(width: 158) { JourneyFocusWidgetContent(snapshot: snapshot, available: true) }
                    tile(width: 158) { TodayFocusWidgetContent(seconds: snapshot.todaySeconds) }
                }
                tile(width: 330) { JourneyFocusWidgetContent(snapshot: snapshot, available: true) }
                HStack(spacing: 14) {
                    tile(width: 130, height: 130, dark: true) {
                        JourneyFocusWidgetContent(snapshot: snapshot, available: true, darkSurface: true, currentSessionOnly: true)
                    }
                    tile(width: 130, height: 130, dark: true) {
                        StandbyFocusWidgetContent(snapshot: snapshot, date: .now, available: true)
                    }
                }
            }.padding(20)
        }.background(Color(.systemGroupedBackground))
            .accessibilityIdentifier("widgetLayoutReview")
    }
    private func tile<Content: View>(width: CGFloat, height: CGFloat = 158, dark: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        content().padding(16).frame(width: width, height: height)
            .background(dark ? WaypointStyle.standbyBackground : Color(.systemBackground), in: RoundedRectangle(cornerRadius: 24))
    }
}
#endif
