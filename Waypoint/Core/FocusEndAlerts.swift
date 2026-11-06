import Foundation
@preconcurrency import UserNotifications
import UIKit
import AVFoundation

struct FocusAlertPreferences: Sendable, Equatable {
    static let soundKey = "focusEndSound"
    static let hapticKey = "focusEndHaptic"
    static let backgroundSoundKey = "focusEndBackgroundSound"
    let sound: Bool
    let haptic: Bool
    let backgroundSound: Bool
    static func load(defaults: UserDefaults = .standard) -> Self {
        func enabled(_ key: String) -> Bool { defaults.object(forKey: key) as? Bool ?? true }
        return .init(sound: enabled(soundKey), haptic: enabled(hapticKey), backgroundSound: enabled(backgroundSoundKey))
    }
}

struct FocusEndAlertPlan: Sendable, Equatable {
    static let identifier = "waypoint.focus-end"
    let sessionID: UUID
    let goal: String
    let end: Date
    var url: URL { URL(string: "waypoint://focus/\(sessionID.uuidString)")! }
    func request(at date: Date, soundEnabled: Bool = true) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "집중 종료"
        content.body = goal
        content.sound = soundEnabled ? UNNotificationSound(named: UNNotificationSoundName("focus-end.wav")) : nil
        content.threadIdentifier = "waypoint.focus"
        content.userInfo = ["url": url.absoluteString, "sessionID": sessionID.uuidString, "end": end.timeIntervalSince1970, "soundEnabled": soundEnabled]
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
        let soundEnabled = await MainActor.run { FocusAlertPreferences.load().backgroundSound }
        let existing = await center.pendingNotificationRequests().first { $0.identifier == FocusEndAlertPlan.identifier }
        if existing?.content.userInfo["sessionID"] as? String != plan.sessionID.uuidString ||
            existing?.content.userInfo["end"] as? Double != plan.end.timeIntervalSince1970 ||
            existing?.content.userInfo["soundEnabled"] as? Bool != soundEnabled {
            do {
                let schedulingDate = max(date, Date.now)
                guard plan.end > schedulingDate else { return nil }
                try await center.add(plan.request(at: schedulingDate, soundEnabled: soundEnabled))
            }
            catch { return "종료 알림을 예약하지 못했습니다." }
        }
        return soundEnabled && settings.soundSetting == .disabled ? "알림 소리가 꺼져 있습니다." : nil
    }
}

@MainActor protocol FocusCompletionFeedbackClient: AnyObject {
    func notify(sessionID: UUID)
}

@MainActor final class FocusCompletionFeedback: FocusCompletionFeedbackClient {
    static let shared = FocusCompletionFeedback()
    private var notified: [UUID] = []
    private var player: AVAudioPlayer?
    private let defaults: UserDefaults
    private let playHaptic: @MainActor () -> Void
    private let playSound: (@MainActor () -> Void)?
    init(defaults: UserDefaults = .standard,
         playHaptic: @escaping @MainActor () -> Void = { UINotificationFeedbackGenerator().notificationOccurred(.success) },
         playSound: (@MainActor () -> Void)? = nil) {
        self.defaults = defaults; self.playHaptic = playHaptic; self.playSound = playSound
    }
    func notify(sessionID: UUID) {
        guard !notified.contains(sessionID) else { return }
        notified.append(sessionID)
        if notified.count > 64 { notified.removeFirst() }
        preview()
    }
    func preview() {
        let preferences = FocusAlertPreferences.load(defaults: defaults)
        if preferences.haptic { playHaptic() }
        guard preferences.sound else { player?.stop(); return }
        if let playSound { playSound(); return }
        if let url = Bundle.main.url(forResource: "focus-end", withExtension: "wav") {
            try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
            player = try? AVAudioPlayer(contentsOf: url)
            player?.volume = 0.65
            player?.play()
        }
    }
}
