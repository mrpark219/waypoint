import SwiftUI
import UIKit

struct FocusAlertSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(FocusCoordinator.self) private var coordinator
    @AppStorage(FocusAlertPreferences.soundKey) private var sound = true
    @AppStorage(FocusAlertPreferences.hapticKey) private var haptic = true
    @AppStorage(FocusAlertPreferences.backgroundSoundKey) private var backgroundSound = true
    var body: some View {
        NavigationStack {
            Form {
                Section("앱을 보고 있을 때") {
                    Toggle("소리", isOn: $sound).accessibilityIdentifier("focusEndSound")
                    Toggle("진동", isOn: $haptic).accessibilityIdentifier("focusEndHaptic")
                    Button("알림 확인") { FocusCompletionFeedback.shared.preview() }
                        .disabled(!sound && !haptic).accessibilityIdentifier("previewFocusEndFeedback")
                }
                Section {
                    Toggle("알림 소리", isOn: $backgroundSound).accessibilityIdentifier("focusEndBackgroundSound")
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                        Link("iPhone 알림 설정", destination: url)
                    }
                } header: { Text("잠금 화면 · 다른 앱 사용 중") } footer: {
                    Text("진동과 무음 모드는 iPhone 설정을 따릅니다.")
                }
            }.navigationTitle("종료 알림").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("완료") { dismiss() } } }
                .onChange(of: backgroundSound) { _, _ in coordinator.publish() }
        }
    }
}
