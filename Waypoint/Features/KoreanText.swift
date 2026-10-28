import SwiftUI
import UIKit

/// Uses the system's Korean word wrapping without changing stored or accessible text.
struct KoreanText: UIViewRepresentable {
    let text: String
    var style: UIFont.TextStyle = .body
    var weight: UIFont.Weight? = nil
    var color: UIColor = .label
    var alignment: NSTextAlignment = .natural
    @Environment(\.sizeCategory) private var sizeCategory

    init(_ text: String, style: UIFont.TextStyle = .body, weight: UIFont.Weight? = nil,
         color: UIColor = .label, alignment: NSTextAlignment = .natural) {
        self.text = text; self.style = style; self.weight = weight
        self.color = color; self.alignment = alignment
    }
    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.numberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        label.lineBreakStrategy = [.hangulWordPriority, .pushOut]
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        return label
    }
    func updateUIView(_ label: UILabel, context: Context) {
        let traits = UITraitCollection(preferredContentSizeCategory: sizeCategory.uiCategory)
        let font = UIFont.preferredFont(forTextStyle: style, compatibleWith: traits)
        if let weight {
            label.font = UIFont(descriptor: font.fontDescriptor.addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight]]), size: font.pointSize)
        } else { label.font = font }
        label.text = text
        label.textColor = color
        label.textAlignment = alignment
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UILabel, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let measured = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(measured.height))
    }
}

private extension ContentSizeCategory {
    var uiCategory: UIContentSizeCategory {
        switch self {
        case .extraSmall: .extraSmall
        case .small: .small
        case .medium: .medium
        case .large: .large
        case .extraLarge: .extraLarge
        case .extraExtraLarge: .extraExtraLarge
        case .extraExtraExtraLarge: .extraExtraExtraLarge
        case .accessibilityMedium: .accessibilityMedium
        case .accessibilityLarge: .accessibilityLarge
        case .accessibilityExtraLarge: .accessibilityExtraLarge
        case .accessibilityExtraExtraLarge: .accessibilityExtraExtraLarge
        case .accessibilityExtraExtraExtraLarge: .accessibilityExtraExtraExtraLarge
        @unknown default: .large
        }
    }
}
