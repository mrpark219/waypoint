#if DEBUG
import SwiftUI
import WidgetKit

/// A labeled rendering of production components with fixture data, never an OS screenshot.
struct SystemSurfaceReview: View {
    var surfaceOverride: String? = nil
    private var surface: String {
        if let surfaceOverride { return surfaceOverride }
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-surface-name"), args.indices.contains(index + 1) else { return "island" }
        return args[index + 1]
    }
    private var darkPreview: Bool { surface == "standby" || ProcessInfo.processInfo.arguments.contains("-surface-dark-review") }
    private var state: FocusAttributes.ContentState {
        .init(goal: "앱 출시 준비", segment: "기획 → 화면 설계", station: "화면 설계", remainingSeconds: 1472,
              timerStart: .now.addingTimeInterval(-28), timerEnd: .now.addingTimeInterval(1472), paused: false, finished: false,
              progress: 28 / 1500, sessionProgress: 28 / 1500, sessionStatus: "running", focusedSeconds: 28)
    }
    var body: some View {
        ZStack {
            if surface == "standby" {
                LinearGradient(colors: [WaypointStyle.standbyBackground, Color(red: 0.02, green: 0.035, blue: 0.065)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            } else { Color(.systemBackground).ignoresSafeArea() }
            if surface == "standby" {
                GeometryReader { geometry in
                    standby.frame(width: 740, height: 300)
                        .scaleEffect(min(1, geometry.size.width / 740, geometry.size.height / 300))
                        .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                }
            }
            else {
                VStack(spacing: 32) {
                    Label("레이아웃 미리보기", systemImage: "eye").font(.caption).foregroundStyle(.secondary)
                    if surface == "island" { island }
                    else if surface == "live" { live }
                    else if surface == "home" { home }
                    else { lock }
                    Spacer(minLength: 12)
                    Text("샘플 데이터 · 실제 시스템 캡처 아님").font(.caption2).foregroundStyle(.secondary)
                }.padding(.horizontal, 24).padding(.vertical, 16)
            }
        }.foregroundStyle(Color.primary).preferredColorScheme(darkPreview ? .dark : .light)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("systemSurfaceReview")
    }
    private var island: some View {
        VStack(spacing: 36) {
            Text("Dynamic Island").font(.title2.weight(.medium))
            HStack(spacing: 16) {
                HStack(spacing: 48) {
                    LiveStatusSymbol(state: state)
                    LiveCountdown(state: state, compact: true).font(.caption2.weight(.semibold)).frame(width: 52)
                }.foregroundStyle(.white).padding(.horizontal, 16).frame(height: 42).background(.black, in: Capsule())
                LiveStatusSymbol(state: state).frame(width: 42, height: 42).background(.black, in: Circle())
            }
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    LiveStatusLabel(state: state).font(.caption)
                    Spacer()
                    LiveCountdown(state: state, compact: true).font(.title3.weight(.medium))
                }
                LiveExpandedDetails(state: state)
            }.foregroundStyle(.white).padding(20).background(.black, in: RoundedRectangle(cornerRadius: 34))
            Text("축소 · 최소 · 확장").font(.caption).foregroundStyle(.secondary)
        }.padding(.top, 32)
    }
    private var live: some View {
        VStack(spacing: 28) {
            lockClock
            Spacer().frame(height: 42)
            LiveJourneyView(state: state)
                .background(WaypointStyle.liveBackground, in: RoundedRectangle(cornerRadius: 26))
                .overlay(RoundedRectangle(cornerRadius: 26).stroke(Color.primary.opacity(0.1), lineWidth: 1))
            Text("잠금 화면 Live Activity").font(.caption).foregroundStyle(.secondary)
        }
    }
    private var lock: some View {
        VStack(spacing: 28) {
            lockClock
            HStack(spacing: 24) {
                LockFocusWidgetContent(family: .accessoryCircular, seconds: 4320).frame(width: 66, height: 66)
                LockFocusWidgetContent(family: .accessoryRectangular, seconds: 4320).frame(width: 170, height: 66)
            }
            LockFocusWidgetContent(family: .accessoryInline, seconds: 4320).font(.caption)
            Text("잠금 화면 위젯").font(.caption).foregroundStyle(.secondary).padding(.top, 28)
        }
    }
    private var home: some View {
        VStack(spacing: 28) {
            Text("홈 화면 위젯").font(.title2.weight(.medium))
            TodayFocusWidgetContent(seconds: 4320).padding(18).frame(width: 158, height: 158)
                .background(WaypointStyle.widgetBackground, in: RoundedRectangle(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.primary.opacity(0.1), lineWidth: 1))
                .foregroundStyle(Color.primary)
            JourneyFocusWidgetContent(snapshot: .init(goal: "자유 집중", station: "25분", segment: "저장됨", progress: 0.6, focusedSeconds: 900, todaySeconds: 4320, generatedAt: .now), available: true)
                .padding(18).frame(height: 158)
                .background(WaypointStyle.widgetBackground, in: RoundedRectangle(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.primary.opacity(0.1), lineWidth: 1))
                .foregroundStyle(Color.primary)
            Text("오늘 집중 · 집중 기록").font(.caption).foregroundStyle(.secondary)
        }.padding(.top, 24)
    }
    private var lockClock: some View {
        VStack(spacing: 8) {
            Image(systemName: "lock.fill").font(.caption).padding(.bottom, 16)
            Text("10월 28일 수요일").font(.subheadline)
            Text("9:41").font(.system(size: 88, weight: .thin, design: .rounded)).monospacedDigit()
        }
    }
    private var standby: some View {
        VStack(spacing: 12) {
            Text("StandBy · 레이아웃 미리보기").font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("9:41").font(.system(size: 72, weight: .ultraLight, design: .rounded)).monospacedDigit()
                    Text("10월 28일 수요일").font(.subheadline).foregroundStyle(.secondary)
                }
                LiveJourneyView(state: state, previewFullscreen: true).frame(width: 440, height: 240)
                    .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 24))
            }
            Text("샘플 데이터 · 실제 시스템 캡처 아님").font(.caption2).foregroundStyle(.secondary)
        }.padding(24)
    }
}

/// Exports the text-only StandBy layout independently of device rotation.
/// Other surfaces use UI-test screenshots so native system progress views are preserved.
struct SystemSurfaceExport: View {
    @State private var status = "렌더링 중"
    var body: some View {
        Text(status).accessibilityIdentifier("surfaceExportStatus")
            .task {
                do {
                    let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                    let renderer = ImageRenderer(content: SystemSurfaceReview(surfaceOverride: "standby")
                        .frame(width: 844, height: 390).environment(\.colorScheme, .dark))
                    renderer.scale = 3
                    guard let data = renderer.uiImage?.pngData() else { status = "렌더링 실패"; return }
                    try data.write(to: folder.appendingPathComponent("waypoint-standby.png"), options: .atomic)
                    status = "이미지 저장됨"
                } catch { status = error.localizedDescription }
            }
    }
}
#endif
