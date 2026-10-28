import SwiftUI
import SwiftData
import UserNotifications

@main
struct WaypointApp: App {
    private let container: ModelContainer?
    private let startupError: String?
    init() {
        UNUserNotificationCenter.current().delegate = GoalNotificationDelegate.shared
        do {
            // Retain the template Item model to open existing stores without deleting user data.
            let schema = Schema([Item.self, Goal.self, Station.self, FocusSession.self])
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: ProcessInfo.processInfo.arguments.contains("-ui-testing"), cloudKitDatabase: .none)
            container = try ModelContainer(for: schema, configurations: config)
            startupError = nil
        } catch {
            container = nil
            startupError = error.localizedDescription
        }
    }
    var body: some Scene {
        WindowGroup {
            if let container {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-surface-export") {
                    SystemSurfaceExport()
                } else if ProcessInfo.processInfo.arguments.contains("-system-surface-review") {
                    SystemSurfaceReview()
                } else if ProcessInfo.processInfo.arguments.contains("-launch-animation-review") {
                    LaunchAnimationReview()
                } else if ProcessInfo.processInfo.arguments.contains("-launch-screen-preview") {
                    LaunchScreenPreview().ignoresSafeArea()
                        .preferredColorScheme(ProcessInfo.processInfo.arguments.contains("-launch-preview-dark") ? .dark : .light)
                } else if ProcessInfo.processInfo.arguments.contains("-reduce-motion-testing") {
                    AppRootView(context: container.mainContext, reduceMotionOverride: true).modelContainer(container)
                } else if ProcessInfo.processInfo.arguments.contains("-live-layout-preview") {
                    LiveActivityPreviewGallery()
                } else {
                    AppRootView(context: container.mainContext).modelContainer(container)
                        .preferredColorScheme(ProcessInfo.processInfo.arguments.contains("-dark-mode-review") ? .dark : nil)
                }
                #else
                AppRootView(context: container.mainContext).modelContainer(container)
                #endif
            } else {
                ContentUnavailableView("저장소를 열지 못했습니다", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text("기존 데이터는 삭제하지 않았습니다. 앱을 다시 실행해 주세요.\n\(startupError ?? "")"))
            }
        }
    }
}

struct AppRootView: View {
    @State private var coordinator: FocusCoordinator
    @Environment(\.scenePhase) private var phase
    @State private var showTimer = false
    @State private var showingLaunch: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let reduceMotionOverride: Bool
    private var motionDisabled: Bool { reduceMotion || reduceMotionOverride }
    init(context: ModelContext, reduceMotionOverride: Bool = false) {
        self.reduceMotionOverride = reduceMotionOverride
        let args = ProcessInfo.processInfo.arguments
        _coordinator = State(initialValue: FocusCoordinator(context: context, externalIntegration: !args.contains("-ui-testing") || args.contains("-live-activity-testing")))
        _showingLaunch = State(initialValue: !args.contains("-ui-testing") || args.contains("-splash-animation-testing"))
    }
    var body: some View {
        GoalListView().environment(coordinator)
            .accessibilityHidden(showingLaunch)
            .allowsHitTesting(!showingLaunch)
            .overlay {
                if showingLaunch {
                    AnimatedLaunchView(reduceMotionOverride: reduceMotionOverride) { dismissLaunch(animated: !motionDisabled) }
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .tint(.accentColor)
            .task {
                coordinator.recover()
                if coordinator.active != nil || motionDisabled { dismissLaunch(animated: false) }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                    coordinator.tick()
                }
            }
            .onChange(of: phase) { _, value in
                if value == .active { coordinator.recover() }
                else { dismissLaunch(animated: false); coordinator.publish() }
            }
            .onOpenURL { url in
                dismissLaunch(animated: false)
                if url.scheme == "waypoint", url.host == "focus" { coordinator.recover(); showTimer = true }
                else { GoalNavigation.shared.open(url) }
            }
            .onChange(of: GoalNavigation.shared.requestedGoalID, initial: true) { _, id in
                if id != nil { dismissLaunch(animated: false) }
            }
            .sheet(isPresented: $showTimer) { NavigationStack { FocusTimerView().environment(coordinator) } }
            .alert("문제가 발생했습니다", isPresented: Binding(get: { coordinator.errorMessage != nil }, set: { if !$0 { coordinator.errorMessage = nil } })) {
                Button("확인") { coordinator.errorMessage = nil }
            } message: { Text(coordinator.errorMessage ?? "") }
    }
    private func dismissLaunch(animated: Bool) {
        guard showingLaunch else { return }
        if animated { withAnimation(.easeOut(duration: 0.18)) { showingLaunch = false } }
        else { showingLaunch = false }
    }

}
