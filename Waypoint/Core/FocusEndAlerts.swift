import Foundation
@preconcurrency import UserNotifications
import UIKit
import AVFoundation

struct FocusEndAlertPlan: Sendable, Equatable {
    static let identifier = "waypoint.focus-end"
    let sessionID: UUID
    let goal: String
    let end: Date
    var url: URL { URL(string: "waypoint://focus/\(sessionID.uuidString)")! }
    func request(at date: Date) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "집중 종료"
        content.body = goal
        content.sound = UNNotificationSound(named: UNNotificationSoundName("focus-end.wav"))
        content.threadIdentifier = "waypoint.focus"
        content.userInfo = ["url": url.absoluteString, "sessionID": sessionID.uuidString, "end": end.timeIntervalSince1970]
        return UNNotificationRequest(identifier: Self.identifier, content: content,
                                     trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, end.timeIntervalSince(date)), repeats: false))
    }
}

protocol FocusEndAlertClient: Sendable {
    func synchronize(plan: FocusEndAlertPlan?, requestPermission: Bool, at date: Date) async -> String?
}

struct SystemFocusEndAlertClient: FocusEndAlertClient {
    @concurrent func synchronize(plan: FocusEndAlertPlan?, requestPermission: Bool, at date: Date) async -> String? {
        let center = UNUserNotificationCenter.current()
        guard let plan, plan.end > date else {
            center.removePendingNotificationRequests(withIdentifiers: [FocusEndAlertPlan.identifier]); return nil
        }
        var settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined && requestPermission {
            do { _ = try await center.requestAuthorization(options: [.alert, .sound]) }
            catch { return "종료 알림을 설정하지 못했습니다." }
            settings = await center.notificationSettings()
        }
        guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else {
            center.removePendingNotificationRequests(withIdentifiers: [FocusEndAlertPlan.identifier])
            return "종료 알림을 받으려면 알림을 허용해 주세요."
        }
        let existing = await center.pendingNotificationRequests().first { $0.identifier == FocusEndAlertPlan.identifier }
        if existing?.content.userInfo["sessionID"] as? String != plan.sessionID.uuidString ||
            existing?.content.userInfo["end"] as? Double != plan.end.timeIntervalSince1970 {
            do {
                let schedulingDate = max(date, Date.now)
                guard plan.end > schedulingDate else { return nil }
                try await center.add(plan.request(at: schedulingDate))
            }
            catch { return "종료 알림을 예약하지 못했습니다." }
        }
        return settings.soundSetting == .disabled ? "알림 소리가 꺼져 있습니다." : nil
    }
}

@MainActor protocol FocusCompletionFeedbackClient: AnyObject {
    func notify(sessionID: UUID)
}

@MainActor final class FocusCompletionFeedback: FocusCompletionFeedbackClient {
    static let shared = FocusCompletionFeedback()
    private var notified: [UUID] = []
    private var player: AVAudioPlayer?
    func notify(sessionID: UUID) {
        guard !notified.contains(sessionID) else { return }
        notified.append(sessionID)
        if notified.count > 64 { notified.removeFirst() }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if let url = Bundle.main.url(forResource: "focus-end", withExtension: "wav") {
            try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
            player = try? AVAudioPlayer(contentsOf: url)
            player?.volume = 0.65
            player?.play()
        }
    }
}
