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
    var symbol: String? {
        switch self {
        case .running: nil
        case .paused: "pause.fill"
        case .expired: "clock.badge.checkmark"
        case .completed: "checkmark.circle.fill"
        case .stopped: "checkmark"
        case .cancelled: "xmark.circle"
        }
    }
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
        Group {
            if let symbol = phase.symbol {
                Image(systemName: symbol)
            } else {
                ExpressTrainIcon()
            }
        }
        .foregroundStyle(darkSurface ? WaypointStyle.accentOnDark : WaypointStyle.accent)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(phase.title)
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
            case .paused: Text(minutePrecision ? FocusFormat.minutes(state.remainingSeconds) : compact ? FocusFormat.compactClock(state.remainingSeconds) : FocusFormat.clock(state.remainingSeconds))
            case .expired: Text(compact ? "확인" : minutePrecision ? "0분" : "00:00")
            case .cancelled: Text(compact ? "취소" : "—")
            case .completed, .stopped:
                if compact { Text(phase == .completed ? "완료" : "저장") }
                else if minutePrecision { Text(FocusFormat.duration(state.focusedSeconds ?? 0)) }
                else { Text(FocusFormat.clock(state.focusedSeconds ?? 0)) }
            }
        }.monospacedDigit()
    }
}
struct LiveIslandCountdown: View {
    let state: FocusAttributes.ContentState
    var stale = false
    var compact = false

    var body: some View {
        LiveCountdown(state: state, stale: stale, compact: true, minutePrecision: true)
            .font(.system(size: compact ? 11 : 24, weight: .semibold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.trailing)
            .frame(width: compact ? 44 : 84, alignment: .trailing)
    }
}

struct LiveActivityProgress: View {
    let state: FocusAttributes.ContentState
    var stale = false
    var darkSurface = true
    var movesTrain = true

    var body: some View {
        let phase = state.phase(stale: stale)
        LiveTrainProgress(timerRange: phase == .running ? state.timerRange : nil,
                          progress: phase == .expired || phase == .completed ? 1 : state.savedSessionProgress,
                          darkSurface: darkSurface, movesTrain: movesTrain)
    }
}

struct LiveExpandedDetails: View {
    let state: FocusAttributes.ContentState
    var stale = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(state.station).font(.system(size: 16, weight: .semibold)).lineLimit(2)
                    if state.goal != state.station {
                        Text(state.goal).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                LiveIslandCountdown(state: state, stale: stale)
            }
            LiveActivityProgress(state: state, stale: stale)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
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
        VStack(alignment: .leading, spacing: large ? 10 : 14) {
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(state.phase(stale: stale).title).font(.system(size: 12, weight: .medium)).foregroundStyle(secondary)
                    Text(state.goal).font(.system(size: large ? 24 : 16, weight: .semibold))
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    if !large && state.goal != state.station {
                        Text(state.station).font(.system(size: 11)).foregroundStyle(secondary).lineLimit(1)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                LiveCountdown(state: state, stale: stale, compact: !large, minutePrecision: large)
                    .font(.system(size: large ? 49 : 32, weight: .light, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    .multilineTextAlignment(.trailing)
                    .frame(width: large ? 166 : 100, alignment: .trailing)
            }
            if large && state.goal != state.station {
                Text(state.station)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            LiveActivityProgress(state: state, stale: stale, darkSurface: dark, movesTrain: false)
        }
        .foregroundStyle(dark ? Color.white : Color.primary)
        .padding(.horizontal, large ? 24 : 18)
        .padding(.vertical, large ? 16 : 18)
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
