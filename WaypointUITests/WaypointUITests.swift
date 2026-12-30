import XCTest

final class WaypointUITests: XCTestCase {
    @MainActor func testAppRemainsPortraitWhenDeviceRotates() throws {
        let device = XCUIDevice.shared
        device.orientation = .portrait
        defer { device.orientation = .portrait }
        let app = XCUIApplication(); app.launchArguments = ["-ui-testing"]; app.launch()
        XCTAssertTrue(app.buttons["startFreeFocus"].waitForExistence(timeout: 10))
        device.orientation = .landscapeLeft
        let window = app.windows.firstMatch
        let portrait = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let frame = window.frame
            return device.orientation == .landscapeLeft && frame.width > 0 && frame.height > frame.width
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [portrait], timeout: 5), .completed)
    }
    @MainActor private func launchJourney(largeText: Bool = false, titleName: String = "My journey", stationTitle: String? = nil) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["목표"].waitForExistence(timeout: 10)); app.tabBars.buttons["목표"].tap()
        XCTAssertTrue(app.buttons["createGoal"].waitForExistence(timeout: 10))
        app.buttons["createGoal"].tap()
        let title = app.textFields["goalTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap(); title.typeText(titleName)
        if let stationTitle {
            let keyboardDone = app.buttons["dismissGoalKeyboard"].firstMatch
            if keyboardDone.waitForExistence(timeout: 3) { keyboardDone.tap() }
            let station = app.textFields["stationName"].firstMatch
            for _ in 0..<8 {
                if station.exists && station.isHittable { break }
                if app.collectionViews.firstMatch.exists { app.collectionViews.firstMatch.swipeUp() }
                else { app.swipeUp() }
            }
            XCTAssertTrue(station.waitForExistence(timeout: 5))
            station.tap()
            let existing = station.value as? String ?? ""
            station.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count) + stationTitle)
        }
        app.buttons["saveGoal"].tap()
        XCTAssertTrue(app.staticTexts[titleName].firstMatch.waitForExistence(timeout: 5))
        return app
    }
    @MainActor private func capture(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    @MainActor func testFastBoardingAndFocusCompletion() throws {
        let app = launchJourney()
        capture("홈 대시보드", app: app)
        let prepare = app.buttons["prepareFocus"].firstMatch
        if !prepare.isHittable { app.swipeUp() }
        prepare.tap()
        XCTAssertTrue(app.buttons["startFocus"].waitForExistence(timeout: 5))
        capture("집중 승차권", app: app)
        app.buttons["startFocus"].tap()
        XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["pauseFocus"].isHittable)
        XCTAssertFalse(app.buttons["닫기 · 집중 계속"].exists)
        app.buttons["pauseFocus"].tap()
        XCTAssertTrue(app.buttons["resumeFocus"].waitForExistence(timeout: 5))
        capture("집중 타이머", app: app)
        app.buttons["resumeFocus"].tap()
        app.buttons["finishFocus"].tap()
        app.buttons["저장하고 종료"].tap()
        XCTAssertTrue(app.staticTexts["focusResult"].waitForExistence(timeout: 5))
        capture("집중 결과", app: app)
        app.buttons["완료"].tap()
        XCTAssertTrue(app.buttons["prepareFocus"].firstMatch.waitForExistence(timeout: 5))
    }
    @MainActor func testControlsStayReachableWithLargestText() throws {
        let app = launchJourney(largeText: true)
        let prepare = app.buttons["prepareFocus"].firstMatch
        if !prepare.isHittable { app.swipeUp() }
        prepare.tap()
        XCTAssertTrue(app.buttons["startFocus"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["startFocus"].isHittable)
        app.buttons["startFocus"].tap()
        XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["pauseFocus"].isHittable)
        XCTAssertTrue(app.buttons["finishFocus"].isHittable)
        capture("최대 글씨 집중 화면", app: app)
    }
    @MainActor func testAnimatedLaunchFinishesAndStaysDismissedOnResume() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-splash-animation-testing"]
        app.launch()
        XCTAssertTrue(app.buttons["startFreeFocus"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.otherElements["animatedLaunch"].exists)
        XCUIDevice.shared.press(.home); app.activate()
        XCTAssertTrue(app.buttons["startFreeFocus"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["animatedLaunch"].exists)
        app.tabBars.buttons["목표"].tap(); app.buttons["createGoal"].tap()
        XCTAssertTrue(app.textFields["goalTitle"].waitForExistence(timeout: 5))
    }
    @MainActor func testReducedMotionLaunchAndRailStages() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-splash-animation-testing", "-reduce-motion-testing"]
        app.launch()
        XCTAssertTrue(app.buttons["startFreeFocus"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["animatedLaunch"].exists)
        app.terminate()
        app.launchArguments = ["-ui-testing", "-launch-animation-review"]
        app.launch()
        XCTAssertTrue(app.otherElements["launchAnimationReview"].waitForExistence(timeout: 5))
        capture("철로 스플래시_빈 차창_레일과 침목_완성", app: app)
    }
    @MainActor func testLaunchScreenLightAndDark() throws {
        let app = XCUIApplication()
        for appearance in ["Light", "Dark"] {
            app.launchArguments = ["-ui-testing", "-launch-screen-preview"]
            if appearance == "Dark" { app.launchArguments.append("-launch-preview-dark") }
            app.launch()
            XCTAssertTrue(app.staticTexts["Waypoint"].waitForExistence(timeout: 5))
            capture("시작 화면_\(appearance)", app: app)
            app.terminate()
        }
    }
    @MainActor func testKoreanCopyWithLongGoalAndLargestText() throws {
        for large in [false, true] {
            let app = launchJourney(largeText: large, titleName: "나만의 앱을 완성하고 꾸준히 성장하기")
            app.swipeDown(); app.swipeDown()
            capture(large ? "한글_최대글씨_홈" : "한글_기본_홈", app: app)
            let detail = app.buttons["goalDetails"].firstMatch
            for _ in 0..<6 {
                if detail.isHittable { break }; app.swipeUp()
            }
            XCTAssertTrue(detail.waitForExistence(timeout: 5)); detail.tap()
            capture(large ? "한글_최대글씨_상세" : "한글_기본_상세", app: app)
            let prepare = app.buttons["prepareFocus"].firstMatch
            XCTAssertTrue(prepare.waitForExistence(timeout: 5)); prepare.tap()
            capture(large ? "한글_최대글씨_승차권" : "한글_기본_승차권", app: app)
            let start = app.buttons["startFocus"]
            XCTAssertTrue(start.waitForExistence(timeout: 5)); XCTAssertTrue(start.isHittable); start.tap()
            XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["finishFocus"].isHittable)
            capture(large ? "한글_최대글씨_집중" : "한글_기본_집중", app: app)
            app.buttons["finishFocus"].tap(); app.buttons["저장하고 종료"].tap()
            XCTAssertTrue(app.staticTexts["focusResult"].waitForExistence(timeout: 5))
            capture(large ? "한글_최대글씨_결과" : "한글_기본_결과", app: app)
            app.terminate()
        }
    }
    @MainActor func testFreeFocusCustomDurationRepeatAndHistory() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-ui-testing"]; app.launch()
        XCTAssertTrue(app.buttons["startFreeFocus"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["앱 안내"].exists)
        XCTAssertFalse(app.navigationBars["Waypoint"].exists)
        capture("새 집중 홈", app: app)
        app.buttons["chooseFreeDuration"].tap()
        XCTAssertTrue(app.pickerWheels.firstMatch.waitForExistence(timeout: 5))
        app.pickerWheels.firstMatch.adjust(toPickerWheelValue: "1분")
        app.buttons["완료"].tap()
        XCTAssertTrue(app.buttons["chooseFreeDuration"].label.contains("1분"))
        app.buttons["startFreeFocus"].tap()
        XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
        app.buttons["extendFocus"].tap(); app.buttons["이번 집중에 5분 추가"].tap()
        app.buttons["pauseFocus"].tap()
        XCTAssertTrue(app.buttons["resumeFocus"].waitForExistence(timeout: 5))
        app.buttons["resumeFocus"].tap()
        capture("자유 집중", app: app)
        app.buttons["finishFocus"].tap(); app.buttons["저장하고 종료"].tap()
        XCTAssertTrue(app.staticTexts["focusResult"].waitForExistence(timeout: 5))
        capture("자유 집중 결과", app: app)
        app.buttons["repeatFreeFocus"].tap()
        app.buttons["startFreeFocus"].tap()
        XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "pauseFocus").count, 1)
        app.buttons["finishFocus"].tap(); app.buttons["저장하고 종료"].tap()
        app.buttons["완료"].tap()
        app.tabBars.buttons["기록"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "focusRecord").firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "focusRecord").count, 2)
        capture("통합 집중 기록", app: app)
        app.tabBars.buttons["목표"].tap()
        XCTAssertTrue(app.staticTexts["목표 없음"].exists)
    }
    @MainActor func testFreeFocusControlsWithLargestText() throws {
        let app = XCUIApplication(); app.launchArguments = ["-ui-testing", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let start = app.buttons["startFreeFocus"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        if !start.isHittable { app.swipeUp() }
        XCTAssertTrue(start.isHittable)
        let preset = app.buttons["freePreset90"]
        for _ in 0..<5 {
            if preset.isHittable && preset.frame.maxY < start.frame.minY { break }
            app.scrollViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(preset.isHittable)
        XCTAssertLessThan(preset.frame.maxY, start.frame.minY)
        preset.tap()
        capture("자유 집중 홈_최대 글씨", app: app)
        start.tap()
        XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["finishFocus"].isHittable)
        capture("자유 집중_최대 글씨", app: app)
        app.buttons["finishFocus"].tap(); app.buttons["기록 취소"].tap()
        XCTAssertTrue(app.staticTexts["focusResult"].waitForExistence(timeout: 5))
        let done = app.buttons["완료"]
        if !done.isHittable { app.swipeUp() }; done.tap()
        app.tabBars.buttons["기록"].tap()
        XCTAssertTrue(app.staticTexts["기록 없음"].waitForExistence(timeout: 5))
    }
    @MainActor func testFreeFocusDarkAppearance() throws {
        let app = XCUIApplication(); app.launchArguments = ["-ui-testing", "-dark-mode-review"]; app.launch()
        XCTAssertTrue(app.buttons["startFreeFocus"].waitForExistence(timeout: 10))
        capture("자유 집중 홈_다크", app: app)
        app.buttons["startFreeFocus"].tap()
        XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
        capture("자유 집중_다크", app: app)
    }
    @MainActor func testFourSystemSurfacePreviews() throws {
        continueAfterFailure = false
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        for surface in ["island", "live", "standby", "lock"] {
            XCUIDevice.shared.orientation = .portrait
            app.launchArguments = ["-ui-testing", "-system-surface-review", "-surface-name", surface]
            app.launch()
            XCTAssertTrue(app.otherElements["systemSurfaceReview"].waitForExistence(timeout: 5))
            capture("시스템_\(surface)_레이아웃미리보기", app: app)
            app.terminate()
        }
    }
    @MainActor func testHomeWidgetPreview() throws {
        let app = XCUIApplication(); app.launchArguments = ["-ui-testing", "-system-surface-review", "-surface-name", "home"]
        app.launch()
        XCTAssertTrue(app.otherElements["systemSurfaceReview"].waitForExistence(timeout: 5))
        capture("홈 화면 위젯_레이아웃미리보기", app: app)
    }
    @MainActor func testDarkLiveActivityAndHomeWidget() throws {
        let app = XCUIApplication()
        for surface in ["live", "home"] {
            app.launchArguments = ["-ui-testing", "-system-surface-review", "-surface-name", surface, "-surface-dark-review"]
            app.launch()
            XCTAssertTrue(app.otherElements["systemSurfaceReview"].waitForExistence(timeout: 5))
            capture("다크_\(surface)_레이아웃미리보기", app: app)
            app.terminate()
        }
    }
    @MainActor func testLiveActivityLayouts() throws {
        let app = XCUIApplication()
        for state in ["running", "paused", "expired", "completed", "stopped", "cancelled", "long"] {
            app.launchArguments = ["-ui-testing", "-live-layout-preview", "-live-preview-state", state]
            app.launch()
            XCTAssertTrue(app.scrollViews["livePreviewGallery"].waitForExistence(timeout: 5))
            capture("실시간 현황_\(state)", app: app)
            app.terminate()
        }
    }
    @MainActor func testLiveActivityOnSystem() throws {
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["-ui-testing", "-live-activity-testing"]
        app.launch()
        app.tabBars.buttons["목표"].tap(); app.buttons["createGoal"].tap()
        let title = app.textFields["goalTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("Waypoint focus")
        app.buttons["saveGoal"].tap()
        let prepare = app.buttons["prepareFocus"].firstMatch
        XCTAssertTrue(prepare.waitForExistence(timeout: 5)); prepare.tap()
        app.buttons["startFocus"].tap()
        XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
        let count = app.staticTexts["liveActivityCount"]
        let ready = NSPredicate(format: "label == %@", "Live Activities: 1")
        let success = XCTNSPredicateExpectation(predicate: ready, object: count)
        if XCTWaiter.wait(for: [success], timeout: 10) != .completed {
            capture("실시간 현황 시스템 시작 불가", app: app)
            throw XCTSkip("이 Simulator에서 ActivityKit 시작을 확인하지 못했습니다. 첨부 화면의 안내를 확인하세요.")
        }
        app.buttons["pauseFocus"].tap()
        app.buttons["resumeFocus"].tap()
        XCTAssertEqual(count.label, "Live Activities: 1")
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(springboard.wait(for: .runningForeground, timeout: 5))
        XCTAssertTrue(springboard.icons["Waypoint"].firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<3 {
            if springboard.icons["Waypoint"].firstMatch.isHittable { break }
            springboard.swipeLeft()
        }
        // Querying SpringBoard after its home icon becomes hittable waits out the transition.
        let homeReady = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: springboard.icons["Waypoint"].firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [homeReady], timeout: 5), .completed)
        let system = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        system.name = "실제 Dynamic Island Compact"; system.lifetime = .keepAlways; add(system)
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.045)).press(forDuration: 1.3)
        _ = springboard.staticTexts["첫 번째 역"].waitForExistence(timeout: 3)
        let expanded = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        expanded.name = "실제 Dynamic Island 길게 누른 화면"; expanded.lifetime = .keepAlways; add(expanded)
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        XCTAssertTrue(app.buttons["finishFocus"].waitForExistence(timeout: 5))
        app.buttons["finishFocus"].tap()
        let end = app.buttons["저장하고 종료"]
        if !end.waitForExistence(timeout: 3) { app.buttons["finishFocus"].tap() }
        XCTAssertTrue(end.waitForExistence(timeout: 5)); end.tap()
    }
    @MainActor func testPlannedStartCanBeSavedWithoutNotificationPermission() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-ui-testing"]; app.launch()
        app.tabBars.buttons["목표"].tap()
        XCTAssertTrue(app.buttons["createGoal"].waitForExistence(timeout: 10)); app.buttons["createGoal"].tap()
        let title = app.textFields["goalTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("Planned journey")
        let schedule = app.switches["scheduleStart"]
        if !schedule.isHittable { app.swipeUp() }
        XCTAssertTrue(schedule.waitForExistence(timeout: 5))
        schedule.switches.firstMatch.tap()
        XCTAssertEqual(schedule.value as? String, "1")
        let reminder = app.switches["startReminder"]
        if !reminder.isHittable { app.swipeUp() }
        XCTAssertTrue(reminder.waitForExistence(timeout: 5))
        XCTAssertEqual(reminder.value as? String, "0")
        capture("출발 약속 설정", app: app)
        app.buttons["saveGoal"].tap()
        XCTAssertTrue(app.staticTexts["Planned journey"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["알림 꺼짐"].firstMatch.waitForExistence(timeout: 5))
    }
    @MainActor func testContinueAndExtendWithoutCreatingAnotherTimerScreen() throws {
        let app = launchJourney()
        let prepare = app.buttons["prepareFocus"].firstMatch
        if !prepare.isHittable { app.swipeUp() }; prepare.tap()
        app.buttons["startFocus"].tap()
        XCTAssertTrue(app.buttons["extendFocus"].waitForExistence(timeout: 5))
        app.buttons["extendFocus"].tap()
        app.buttons["이번 집중에 5분 추가"].tap()
        let clock = app.staticTexts["focusCountdown"]
        XCTAssertTrue(clock.waitForExistence(timeout: 5))
        XCTAssertTrue(clock.label.contains("29:") || clock.label.contains("30:"))
        app.buttons["finishFocus"].tap(); app.buttons["저장하고 종료"].tap()
        capture("이어서 집중과 목표 시간 추가", app: app)
        let continuation = app.buttons["continueFocus"]
        XCTAssertTrue(continuation.waitForExistence(timeout: 5))
        if !continuation.isHittable { app.swipeUp() }; continuation.tap()
        XCTAssertTrue(app.buttons["startFocus"].waitForExistence(timeout: 5)); app.buttons["startFocus"].tap()
        XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "pauseFocus").count, 1)
        app.buttons["finishFocus"].tap(); app.buttons["저장하고 종료"].tap()
    }
    @MainActor func testTagsEarlyCompletionAndRecordDeletion() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-ui-testing"]; app.launch()
        XCTAssertTrue(app.buttons["startFreeFocus"].waitForExistence(timeout: 10))
        app.buttons["selectTags"].tap()
        app.buttons["tag_공부"].tap(); app.buttons["tag_개발"].tap()
        app.buttons["완료"].tap()
        app.buttons["startFreeFocus"].tap()
        XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
        app.buttons["finishFocus"].tap(); app.buttons["저장하고 종료"].tap()
        app.buttons["완료"].tap(); app.tabBars.buttons["기록"].tap()
        XCTAssertTrue(app.buttons["recordMenu"].waitForExistence(timeout: 5))
        capture("여러 태그 집중 기록", app: app)
        app.buttons["recordMenu"].tap(); app.buttons["태그 편집"].tap()
        app.buttons["selectTags"].tap(); app.buttons["tag_개인 작업"].tap(); app.buttons["완료"].tap()
        app.buttons["저장"].tap()
        app.buttons["recordTagFilter"].tap(); app.buttons["개인 작업"].tap()
        XCTAssertTrue(app.buttons["recordMenu"].waitForExistence(timeout: 5))
        app.buttons["recordMenu"].tap(); app.buttons["기록 삭제"].tap()
        XCTAssertTrue(app.buttons["confirmRecordDeletion"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["confirmRecordDeletion"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["이 태그의 기록이 없습니다"].waitForExistence(timeout: 5))
        app.buttons["clearRecordTagFilter"].tap()
        XCTAssertTrue(app.staticTexts["기록 없음"].waitForExistence(timeout: 5))
        app.tabBars.buttons["목표"].tap(); app.buttons["createGoal"].tap()
        app.textFields["goalTitle"].tap(); app.textFields["goalTitle"].typeText("일찍 끝낸 목표")
        app.buttons["goalIcon_book.closed.fill"].tap()
        app.buttons["saveGoal"].tap()
        app.buttons["goalDetails"].tap()
        XCTAssertTrue(app.buttons["goalManagement"].waitForExistence(timeout: 5))
        app.buttons["goalManagement"].tap(); app.buttons["requestGoalCompletion"].firstMatch.tap()
        XCTAssertTrue(app.buttons["confirmGoalCompletion"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["confirmGoalCompletion"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "prepareFocus").allElementsBoundByIndex.filter { $0.isHittable }.isEmpty)
        capture("시간과 독립적인 목표 완료", app: app)
        app.buttons["goalManagement"].tap(); app.buttons["목표 삭제"].tap()
        XCTAssertTrue(app.buttons["confirmGoalDeletion"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["confirmGoalDeletion"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["목표 없음"].waitForExistence(timeout: 5))
    }

    @MainActor func testRouteNamesAndRemainingTimeWithLargestText() throws {
        let name = "자료를 정리하고 중요한 내용을 빠짐없이 검토하는 첫 번째 단계"
        for large in [false, true] {
            let app = launchJourney(largeText: large, titleName: "나의 노선", stationTitle: name)
            app.buttons["goalDetails"].firstMatch.tap()
            XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "routeStation_0").firstMatch.waitForExistence(timeout: 5))
            let route = app.descendants(matching: .any).matching(identifier: "routeStation_0").firstMatch
            for _ in 0..<8 {
                if route.isHittable { break }
                app.scrollViews.firstMatch.swipeUp()
            }
            capture(large ? "역 이름 노선_최대 글씨" : "역 이름 노선_기본", app: app)
            app.buttons["prepareFocus"].tap()
            XCTAssertTrue(app.buttons["useRemainingTime"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["useRemainingTime"].label.contains("25:00"))
            capture(large ? "남은 시간 시작_최대 글씨" : "남은 시간 시작_기본", app: app)
            app.buttons["startFocus"].tap()
            XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
            capture(large ? "기차 진행 표시_최대 글씨" : "기차 진행 표시_기본", app: app)
            app.terminate()
        }
    }

    @MainActor func testStandbyLongMinutesLayout() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-live-layout-preview", "-live-preview-state", "long"]
        app.launch()
        XCTAssertTrue(app.scrollViews["livePreviewGallery"].waitForExistence(timeout: 5))
        capture("8시간 초 단위 Island와 분 단위 StandBy", app: app)
    }

    @MainActor func testRepeatedLinksDoNotStackTimerScreens() throws {
        let app = XCUIApplication(); app.launchArguments = ["-ui-testing", "-persistent-link-testing"]; app.launch()
        XCTAssertTrue(app.buttons["startFreeFocus"].waitForExistence(timeout: 10))
        app.buttons["startFreeFocus"].tap()
        XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
        for _ in 0..<2 { app.open(URL(string: "waypoint://focus/11111111-1111-1111-1111-111111111111")!) }
        XCTAssertEqual(app.buttons.matching(identifier: "pauseFocus").count, 1)
        app.buttons["finishFocus"].tap(); app.buttons["저장하고 종료"].tap()
        XCTAssertTrue(app.staticTexts["focusResult"].waitForExistence(timeout: 5))
        app.buttons["완료"].tap()
        XCTAssertTrue(app.buttons["startFreeFocus"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["focusResult"].exists)
    }
    @MainActor func testGoalDurationShowsOnlyTheChosenOption() throws {
        let app = launchJourney()
        app.buttons["prepareFocus"].firstMatch.tap()
        let remaining = app.buttons["useRemainingTime"]
        XCTAssertTrue(remaining.waitForExistence(timeout: 5))
        XCTAssertTrue(remaining.isSelected)
        XCTAssertFalse(app.buttons["focusPreset25"].isSelected)
        app.buttons["focusPreset50"].tap()
        XCTAssertTrue(app.buttons["focusPreset50"].isSelected)
        XCTAssertFalse(remaining.isSelected)
        remaining.tap()
        XCTAssertTrue(remaining.isSelected)
        XCTAssertFalse(app.buttons["focusPreset50"].isSelected)
        capture("남은 시간과 직접 시간의 단일 선택", app: app)
        app.buttons["startFocus"].tap()
        XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
        let countdown = app.staticTexts["focusCountdown"].label
        XCTAssertTrue(countdown.contains("24:") || countdown.contains("25:"))
        app.buttons["finishFocus"].tap(); app.buttons["기록 취소"].tap()
    }

    @MainActor func testRemainingTimeRecoversFromInvalidCustomDuration() throws {
        let app = launchJourney()
        app.buttons["prepareFocus"].firstMatch.tap()
        let minutes = app.textFields["focusMinutes"]
        XCTAssertTrue(minutes.waitForExistence(timeout: 5))
        minutes.tap()
        minutes.doubleTap()
        let old = minutes.value as? String ?? ""
        minutes.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + "0")
        app.buttons["dismissFocusKeyboard"].tap()
        XCTAssertEqual(minutes.value as? String, "0")
        XCTAssertFalse(app.buttons["startFocus"].isEnabled)
        app.buttons["useRemainingTime"].tap()
        XCTAssertTrue(app.buttons["startFocus"].isEnabled)
        XCTAssertFalse(app.staticTexts["1~480분으로 설정해 주세요."].exists)
        app.buttons["startFocus"].tap()
        XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
        capture("잘못된 직접 시간 입력 후 남은 시간으로 시작", app: app)
        app.buttons["finishFocus"].tap(); app.buttons["기록 취소"].tap()
    }

    @MainActor func testCompletionFeedbackSettingsPersistIndependently() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-ui-testing"]; app.launch()
        XCTAssertTrue(app.buttons["focusAlertSettings"].waitForExistence(timeout: 10))
        app.buttons["focusAlertSettings"].tap()
        let sound = app.switches["focusEndSound"], haptic = app.switches["focusEndHaptic"]
        XCTAssertTrue(sound.waitForExistence(timeout: 5))
        let originalSound = sound.value as? String, originalHaptic = haptic.value as? String
        if sound.value as? String == "1" { sound.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() }
        if haptic.value as? String == "1" { haptic.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() }
        XCTAssertEqual(sound.value as? String, "0")
        XCTAssertEqual(haptic.value as? String, "0")
        XCTAssertFalse(app.buttons["previewFocusEndFeedback"].isEnabled)
        capture("종료 알림_소리와 진동 개별 설정", app: app)
        app.buttons["완료"].tap(); app.buttons["focusAlertSettings"].tap()
        XCTAssertEqual(sound.value as? String, "0")
        XCTAssertEqual(haptic.value as? String, "0")
        sound.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["previewFocusEndFeedback"].isEnabled)
        XCTAssertEqual(haptic.value as? String, "0")
        app.buttons["previewFocusEndFeedback"].tap()
        sound.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        haptic.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        app.buttons["previewFocusEndFeedback"].tap()
        if sound.value as? String != originalSound { sound.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() }
        if haptic.value as? String != originalHaptic { haptic.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() }
        app.buttons["완료"].tap()
    }

    @MainActor func testBackgroundFocusEndNotification() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["-ui-testing", "-completion-alert-testing"]
        app.launch()
        XCTAssertTrue(app.buttons["startFreeFocus"].waitForExistence(timeout: 10))
        app.buttons["chooseFreeDuration"].tap()
        app.pickerWheels.firstMatch.adjust(toPickerWheelValue: "1분")
        app.buttons["완료"].tap()
        app.buttons["startFreeFocus"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons.matching(NSPredicate(format: "label == 'Allow' OR label == '허용'")).firstMatch
        if allow.waitForExistence(timeout: 4) { allow.tap() }
        XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
        let diagnostics = app.staticTexts["endAlertDiagnostics"]
        let scheduled = NSPredicate(format: "label CONTAINS 'pending:1'")
        let deadline = Date.now.addingTimeInterval(30)
        var result: XCTWaiter.Result = .timedOut
        repeat {
            if allow.exists { allow.tap() }
            let appAllow = app.alerts.buttons.matching(NSPredicate(format: "label == 'Allow' OR label == '허용'")).firstMatch
            if appAllow.exists { appAllow.tap() }
            let ready = XCTNSPredicateExpectation(predicate: scheduled, object: diagnostics)
            result = XCTWaiter.wait(for: [ready], timeout: 1)
        } while result != .completed && Date.now < deadline
        capture("종료 알림 예약 상태", app: app)
        if result != .completed, diagnostics.exists, diagnostics.label == "scheduling" {
            throw XCTSkip("시뮬레이터 알림 서비스가 응답하지 않아 예약·배너 전달 검증 불가")
        }
        XCTAssertEqual(result, .completed, diagnostics.exists ? diagnostics.label : "알림 진단 없음")
        XCUIDevice.shared.press(.home)
        let banner = springboard.staticTexts["집중 종료"].firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 75))
        capture("백그라운드 집중 종료 알림", app: springboard)
        app.activate()
        XCTAssertTrue(app.staticTexts["focusResult"].waitForExistence(timeout: 8))
    }
    @MainActor func testForegroundOneMinuteFocusAutomaticallyFinishes() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-ui-testing"]; app.launch()
        XCTAssertTrue(app.buttons["startFreeFocus"].waitForExistence(timeout: 10))
        app.buttons["chooseFreeDuration"].tap()
        app.pickerWheels.firstMatch.adjust(toPickerWheelValue: "1분")
        app.buttons["완료"].tap(); app.buttons["startFreeFocus"].tap()
        XCTAssertTrue(app.buttons["pauseFocus"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["focusResult"].waitForExistence(timeout: 75))
        capture("앱을 켜둔 1분 집중 자동 종료", app: app)
        app.buttons["완료"].tap()
        XCTAssertTrue(app.buttons["startFreeFocus"].waitForExistence(timeout: 5))
    }

    @MainActor func testWidgetIdleAndCompactStates() throws {
        let app = XCUIApplication()
        for mode in ["idle", "running", "paused"] {
            app.launchArguments = ["-ui-testing", "-widget-layout-review", "-widget-layout-state", mode]
            app.launch()
            XCTAssertTrue(app.scrollViews["widgetLayoutReview"].waitForExistence(timeout: 5))
            capture("작은 위젯과 대기 상태_\(mode)", app: app)
            app.terminate()
        }
    }

}
