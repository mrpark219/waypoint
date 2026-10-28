import SwiftUI

struct FreeFocusSetup: View {
    @Binding var minutes: Int
    var showsStartButton = true
    var start: () -> Void
    @State private var choosingDuration = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var clockSize = 78.0
    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 24) {
                Image("LaunchMark").resizable().scaledToFit().frame(width: 28, height: 40).accessibilityHidden(true)
                Button { choosingDuration = true } label: {
                    VStack(spacing: 8) {
                        Text(FocusFormat.clock(Double(minutes) * 60))
                            .font(.system(size: min(clockSize, 128), weight: .ultraLight, design: .rounded))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                        Label("시간 변경", systemImage: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary)
                    }.foregroundStyle(.primary).frame(maxWidth: .infinity)
                }.buttonStyle(.plain).accessibilityLabel("집중 시간 \(minutes)분, 변경")
                    .accessibilityIdentifier("chooseFreeDuration")
            }.padding(.top, 12)
            presets
            if showsStartButton {
                JourneyPrimaryButton(title: "시작", symbol: "play.fill", action: start).accessibilityIdentifier("startFreeFocus")
            }
        }.padding(.vertical, 16)
            .sheet(isPresented: $choosingDuration) { durationSheet }
    }
    @ViewBuilder private var presets: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 8) {
                HStack(spacing: 8) { preset(15); preset(25) }
                HStack(spacing: 8) { preset(50); preset(90) }
            }
        } else {
            HStack(spacing: 8) { preset(15); preset(25); preset(50); preset(90) }
        }
    }
    private func preset(_ value: Int) -> some View {
        Button { minutes = value } label: {
            HStack(spacing: 4) {
                if minutes == value { Image(systemName: "checkmark").font(.caption2.weight(.semibold)) }
                Text("\(value)분").font(.subheadline.weight(.medium))
            }.fixedSize().frame(minHeight: 44).frame(maxWidth: .infinity)
                .background(minutes == value ? Color.accentColor.opacity(0.12) : Color.clear, in: Capsule())
                .overlay(Capsule().stroke(minutes == value ? Color.accentColor.opacity(0.4) : Color.primary.opacity(0.08), lineWidth: 1))
                .foregroundStyle(minutes == value ? Color.accentColor : .secondary)
        }.buttonStyle(.plain).accessibilityIdentifier("freePreset\(value)")
            .accessibilityAddTraits(minutes == value ? .isSelected : [])
    }
    private var durationSheet: some View {
        NavigationStack {
            Picker("분", selection: $minutes) {
                ForEach(1...480, id: \.self) { value in Text("\(value)분").tag(value) }
            }.pickerStyle(.wheel).accessibilityIdentifier("freeDurationPicker")
                .navigationTitle("집중 시간").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("완료") { choosingDuration = false } } }
        }.presentationDetents([.medium])
    }
}
