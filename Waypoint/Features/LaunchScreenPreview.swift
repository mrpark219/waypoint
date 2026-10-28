#if DEBUG
import SwiftUI
import UIKit

/// Loads the real launch storyboard for visual inspection, without delaying normal launch.
struct LaunchScreenPreview: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        UIStoryboard(name: "LaunchScreen", bundle: .main).instantiateInitialViewController()!
    }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}
#endif
