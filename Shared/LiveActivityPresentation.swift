import SwiftUI
import Foundation
import WidgetKit

// These views are shared with the test-only layout gallery, so screenshots exercise
// the exact content used by the extension instead of a separately drawn mockup.
enum FocusLivePhase: String {
    case running, paused, expired, completed, stopped, cancelled
    var title: String {
        switch self {
        case .running: "집중 중"
        case .paused: "일시정지"
        case .expired: "시간 종료"
        case .completed: "집중 완료"
        case .stopped: "저장됨"
        case .cancelled: "집중 취소"
        }
    }
    var symbol: String {
        switch self {
        case .running: "tram.fill"
        case .paused: "pause.fill"
        case .expired: "clock.badge.checkmark"
        case .completed: "checkmark.circle.fill"
        case .stopped: "checkmark"
        case .cancelled: "xmark.circle"
        }
    }
    var terminal: Bool { self == .completed || self == .stopped || self == .cancelled }
}

extension FocusAttributes.ContentState {
    func phase(stale: Bool) -> FocusLivePhase {
        if finished {
            switch sessionStatus {
            case "completed": return .completed
            case "cancelled": return .cancelled
            default: return .stopped
            }
        }
        if paused { return .paused }
        return stale ? .expired : .running
    }
    var timerRange: ClosedRange<Date> { timerStart...max(timerStart, timerEnd) }
    var savedSessionProgress: Double {
        let duration = max(0, timerEnd.timeIntervalSince(timerStart))
        let fallback = duration > 0 ? 1 - remainingSeconds / duration : 0
        return min(1, max(0, sessionProgress ?? fallback))
    }
}

struct LiveStatusSymbol: View {
    var darkSurface = true
    let state: FocusAttributes.ContentState
    var stale = false
    var body: some View {
        let phase = state.phase(stale: stale)
        Image(systemName: phase.symbol).foregroundStyle(darkSurface ? WaypointStyle.accentOnDark : WaypointStyle.accent)
            .accessibilityLabel(phase.title)
    }
}
struct LiveStatusLabel: View {
    var darkSurface = true
    let state: FocusAttributes.ContentState
    var stale = false
    var body: some View {
        Label { Text(state.phase(stale: stale).title) } icon: { LiveStatusSymbol(darkSurface: darkSurface, state: state, stale: stale) }
            .foregroundStyle(darkSurface ? WaypointStyle.accentOnDark : WaypointStyle.accent)
    }
}
struct LiveIslandStatusText: View {
    let state: FocusAttributes.ContentState
    var stale = false
    var body: some View {
        Text(state.phase(stale: stale).title)
            .foregroundStyle(WaypointStyle.accentOnDark)
            .lineLimit(1).minimumScaleFactor(0.85).padding(.leading, 20)
    }
}
struct LiveCountdown: View {
    let state: FocusAttributes.ContentState
    var stale = false
    var compact = false
    var minutePrecision = false
    var body: some View {
        let phase = state.phase(stale: stale)
        Group {
            switch phase {
            case .running:
                if minutePrecision {
                    FocusMinuteCountdown(start: state.timerStart, end: state.timerEnd)
                } else { Text(timerInterval: state.timerRange, countsDown: true, showsHours: !compact) }
            case .paused: Text(minutePrecision ? "\(Int(ceil(max(0, state.remainingSeconds) / 60)))분" : compact ? FocusFormat.compactClock(state.remainingSeconds) : FocusFormat.clock(state.remainingSeconds))
            case .expired: Text(compact ? "확인" : "00:00")
            case .cancelled: Text(compact ? "취소" : "—")
            case .completed, .stopped:
                if compact { Text(phase == .completed ? "완료" : "저장") }
                else { Text(FocusFormat.clock(state.focusedSeconds ?? 0)) }
            }
        }.monospacedDigit()
    }
}
struct LiveSessionProgress: View {
    var darkSurface = true
    let state: FocusAttributes.ContentState
    var stale = false
    var body: some View {
        let phase = state.phase(stale: stale)
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(phase.terminal ? "이번 집중 기록" : "이번 집중")
                Spacer()
                if phase == .paused { Text("\(Int(state.savedSessionProgress * 100))%") }
                else if phase == .expired { Text("앱에서 기록 확인") }
                else if phase == .cancelled { Text("기록하지 않음") }
            }.font(.caption2).foregroundStyle(darkSurface ? Color.white.opacity(0.7) : Color.secondary)
            if phase == .running {
                ProgressView(timerInterval: state.timerRange, countsDown: false)
                    .labelsHidden().tint(darkSurface ? WaypointStyle.accentOnDark : WaypointStyle.accent)
            } else {
                ProgressView(value: phase == .expired ? 1 : phase == .cancelled ? 0 : state.savedSessionProgress).tint(darkSurface ? WaypointStyle.accentOnDark : WaypointStyle.accent)
            }
        }.accessibilityElement(children: .combine)
    }
}
struct LiveExpandedDetails: View {
    let state: FocusAttributes.ContentState
    var stale = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(state.station).font(.system(size: 16, weight: .semibold)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            if state.goal != state.station { Text(state.goal).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(1) }
            JourneyTrainTrack(progress: state.phase(stale: stale) == .expired ? 1 : state.savedSessionProgress, darkSurface: true)
        }.foregroundStyle(.white).padding(.top, 4)
    }
}
struct LiveJourneyView: View {
    let state: FocusAttributes.ContentState
    var stale = false
    var previewFullscreen = false
    @Environment(\.isActivityFullscreen) private var fullscreen
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        let large = fullscreen || previewFullscreen
        let dark = large || colorScheme == .dark
        let secondary = dark ? Color.white.opacity(0.6) : Color.secondary
        VStack(alignment: .leading, spacing: large ? 24 : 14) {
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(state.phase(stale: stale).title).font(.system(size: 12, weight: .medium)).foregroundStyle(secondary)
                    Text(state.goal).font(.system(size: large ? 24 : 16, weight: .semibold))
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    if state.goal != state.station {
                        Text(state.station).font(.system(size: large ? 16 : 11)).foregroundStyle(secondary).lineLimit(1)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                LiveCountdown(state: state, stale: stale, compact: true, minutePrecision: large)
                    .font(.system(size: large ? 64 : 32, weight: .light, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.35)
                    .frame(width: large ? 190 : 100, alignment: .trailing)
            }
            JourneyTrainTrack(progress: state.phase(stale: stale) == .expired ? 1 : state.savedSessionProgress,
                              darkSurface: dark, large: large)
        }.foregroundStyle(dark ? Color.white : Color.primary).padding(large ? 28 : 18)
    }
}

/// The Lock Screen follows light/dark appearance; StandBy remains dark.
struct FocusLiveActivitySurface: View {
    let state: FocusAttributes.ContentState
    var stale = false
    @Environment(\.isActivityFullscreen) private var fullscreen
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        LiveJourneyView(state: state, stale: stale)
            .activityBackgroundTint(fullscreen ? WaypointStyle.standbyBackground : WaypointStyle.liveBackground)
            .activitySystemActionForegroundColor(fullscreen || colorScheme == .dark ? .white : .black)
    }
}
