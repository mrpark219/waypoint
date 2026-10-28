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
    let state: FocusAttributes.ContentState
    var stale = false
    var body: some View {
        let phase = state.phase(stale: stale)
        Image(systemName: phase.symbol).foregroundStyle(WaypointStyle.mint)
            .accessibilityLabel(phase.title)
    }
}
struct LiveStatusLabel: View {
    let state: FocusAttributes.ContentState
    var stale = false
    var body: some View {
        Label { Text(state.phase(stale: stale).title) } icon: { LiveStatusSymbol(state: state, stale: stale) }
            .foregroundStyle(WaypointStyle.mint)
    }
}
struct LiveCountdown: View {
    let state: FocusAttributes.ContentState
    var stale = false
    var compact = false
    var body: some View {
        let phase = state.phase(stale: stale)
        Group {
            switch phase {
            case .running:
                Text(timerInterval: state.timerRange, countsDown: true, showsHours: true)
            case .paused: Text(FocusFormat.clock(state.remainingSeconds))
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
            }.font(.caption2).foregroundStyle(.white.opacity(0.7))
            if phase == .running {
                ProgressView(timerInterval: state.timerRange, countsDown: false)
                    .labelsHidden().tint(WaypointStyle.mint)
            } else {
                ProgressView(value: phase == .expired ? 1 : phase == .cancelled ? 0 : state.savedSessionProgress).tint(WaypointStyle.mint)
            }
        }.accessibilityElement(children: .combine)
    }
}
struct LiveExpandedDetails: View {
    let state: FocusAttributes.ContentState
    var stale = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(state.station).font(.headline).lineLimit(1).truncationMode(.middle)
            if state.goal != state.station { Text(state.goal).font(.caption).foregroundStyle(.white.opacity(0.7)).lineLimit(1) }
            LiveSessionProgress(state: state, stale: stale)
        }.foregroundStyle(.white).padding(.top, 4)
    }
}
struct LiveJourneyView: View {
    let state: FocusAttributes.ContentState
    var stale = false
    var previewFullscreen = false
    @Environment(\.isActivityFullscreen) private var fullscreen
    var body: some View {
        let large = fullscreen || previewFullscreen
        let phase = state.phase(stale: stale)
        VStack(alignment: .leading, spacing: large ? 18 : 12) {
            if large {
                LiveStatusLabel(state: state, stale: stale).font(.headline)
                LiveCountdown(state: state, stale: stale)
                    .font(.system(size: 72, weight: .medium, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(state.station).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.8).truncationMode(.middle)
                if state.goal != state.station { Text(state.goal).font(.subheadline).foregroundStyle(.white.opacity(0.7)).lineLimit(1) }
            } else {
                HStack {
                    LiveStatusLabel(state: state, stale: stale).font(.caption.weight(.semibold))
                    Spacer()
                    Text("Waypoint").font(.caption2).foregroundStyle(.white.opacity(0.6))
                }
                HStack(alignment: .center, spacing: 16) {
                    LiveCountdown(state: state, stale: stale)
                        .font(.system(.title, design: .rounded).weight(.semibold))
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(width: 138, alignment: .leading)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(state.station).font(.headline).lineLimit(1).truncationMode(.middle)
                        if state.goal != state.station { Text(state.goal).font(.caption).foregroundStyle(.white.opacity(0.7)).lineLimit(1) }
                    }.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading).clipped()
                }
            }
            LiveSessionProgress(state: state, stale: stale)
            if large || phase == .expired {
                Text(phase == .expired ? "집중 종료 · 앱에서 기록 확인" : state.segment)
                    .font(.caption).foregroundStyle(.white.opacity(0.7)).lineLimit(1).truncationMode(.middle)
            }
        }.foregroundStyle(.white).padding(large ? 24 : 16)
    }
}
