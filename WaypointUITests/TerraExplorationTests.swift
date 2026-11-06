import XCTest

@MainActor
final class TerraExplorationTests: XCTestCase {
    private func capture(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testRecordFilterExcludesCancelledTagsAndRecoversAfterEditing() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        XCTAssertTrue(app.buttons["startFreeFocus"].waitForExistence(timeout: 10))

        app.buttons["selectTags"].tap()
        app.buttons["tag_공부"].tap()
        app.buttons["tag_개발"].tap()
        app.buttons["완료"].tap()
        app.buttons["startFreeFocus"].tap()
        XCTAssertTrue(app.buttons["finishFocus"].waitForExistence(timeout: 5))
        app.buttons["finishFocus"].tap()
        app.buttons["기록 취소"].tap()
        XCTAssertTrue(app.staticTexts["focusResult"].waitForExistence(timeout: 5))
        app.buttons["완료"].tap()

        XCTAssertTrue(app.buttons["selectTags"].waitForExistence(timeout: 5))
        app.buttons["selectTags"].tap()
        app.buttons["tag_공부"].tap()
        app.buttons["tag_개발"].tap()
        app.buttons["tag_개인 작업"].tap()
        app.buttons["완료"].tap()
        app.buttons["startFreeFocus"].tap()
        XCTAssertTrue(app.buttons["finishFocus"].waitForExistence(timeout: 5))
        app.buttons["finishFocus"].tap()
        app.buttons["저장하고 종료"].tap()
        XCTAssertTrue(app.staticTexts["focusResult"].waitForExistence(timeout: 5))
        app.buttons["완료"].tap()
        app.tabBars.buttons["기록"].tap()

        XCTAssertTrue(app.buttons["recordTagFilter"].waitForExistence(timeout: 5))
        app.buttons["recordTagFilter"].tap()
        XCTAssertFalse(app.buttons["공부"].exists)
        XCTAssertFalse(app.buttons["개발"].exists)
        XCTAssertTrue(app.buttons["개인 작업"].waitForExistence(timeout: 5))
        capture("기록 필터_취소 태그 제외", app: app)
        let personalTag = app.buttons["개인 작업"]
        XCTAssertTrue(personalTag.isHittable)
        XCTAssertGreaterThan(personalTag.frame.width, 0)
        XCTAssertGreaterThan(personalTag.frame.height, 0)
        personalTag.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let filter = app.descendants(matching: .any).matching(identifier: "recordTagFilter").firstMatch
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "개인 작업"), object: filter)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
        let recordMenu = app.descendants(matching: .any).matching(identifier: "recordMenu").firstMatch
        XCTAssertTrue(recordMenu.waitForExistence(timeout: 5))
        if !recordMenu.isHittable { app.swipeUp() }
        XCTAssertTrue(recordMenu.isHittable)
        XCTAssertGreaterThan(recordMenu.frame.width, 0)
        XCTAssertGreaterThan(recordMenu.frame.height, 0)
        recordMenu.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        app.buttons["태그 편집"].tap()
        app.buttons["selectTags"].tap()
        app.buttons["tag_개인 작업"].tap()
        app.buttons["tag_회사 일"].tap()
        app.buttons["완료"].tap()
        app.buttons["저장"].tap()
        XCTAssertTrue(app.staticTexts["이 태그의 기록이 없습니다"].waitForExistence(timeout: 5))
        XCTAssertFalse(recordMenu.exists)
        capture("기록 필터_태그 수정 후 빈 결과", app: app)
        app.buttons["clearRecordTagFilter"].tap()
        XCTAssertTrue(recordMenu.waitForExistence(timeout: 5))
        capture("기록 필터_전체 보기 복귀", app: app)
    }

    func testExtendingEarlyCompletedStationConfirmsRemainingTime() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["목표"].waitForExistence(timeout: 10))
        app.tabBars.buttons["목표"].tap()
        app.buttons["createGoal"].tap()
        let title = app.textFields["goalTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap(); title.typeText("조기 완료 목표")
        app.buttons["saveGoal"].tap()
        XCTAssertTrue(app.buttons["goalDetails"].waitForExistence(timeout: 5))
        app.buttons["goalDetails"].tap()
        let stationMenu = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "첫 번째 역 관리")).firstMatch
        func tapCenter(_ element: XCUIElement) {
            XCTAssertTrue(element.waitForExistence(timeout: 5))
            XCTAssertTrue(element.isHittable)
            XCTAssertGreaterThan(element.frame.width, 0)
            XCTAssertGreaterThan(element.frame.height, 0)
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        if !stationMenu.isHittable { app.swipeUp() }
        XCTAssertTrue(stationMenu.waitForExistence(timeout: 5))
        tapCenter(stationMenu); tapCenter(app.buttons["단계 완료"])
        let complete = app.buttons["단계 완료"].firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout: 5)); complete.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "prepareFocus").allElementsBoundByIndex.filter(\.isHittable).isEmpty)

        tapCenter(stationMenu); tapCenter(app.buttons["목표에 5분 추가"])
        let explanation = app.staticTexts["남아 있던 25분 + 추가 5분, 총 30분"]
        XCTAssertTrue(explanation.waitForExistence(timeout: 5))
        capture("조기 완료 역_시간 추가 확인", app: app)
        let cancel = app.buttons["취소"]
        if cancel.exists { cancel.tap() }
        else { app.navigationBars.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        XCTAssertTrue(app.buttons.matching(identifier: "prepareFocus").allElementsBoundByIndex.filter(\.isHittable).isEmpty)
        tapCenter(stationMenu); tapCenter(app.buttons["목표에 5분 추가"])
        XCTAssertTrue(explanation.waitForExistence(timeout: 5))
        app.buttons["시간 추가"].tap()
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.buttons.matching(identifier: "prepareFocus").allElementsBoundByIndex.contains(where: \.isHittable)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
        let prepare = app.buttons.matching(identifier: "prepareFocus").allElementsBoundByIndex.first(where: \.isHittable)
        XCTAssertNotNil(prepare)
        prepare?.tap()
        let remaining = app.buttons["useRemainingTime"]
        XCTAssertTrue(remaining.waitForExistence(timeout: 5))
        XCTAssertTrue(remaining.label.contains("30:00"))
    }

    func testLiveActivityGalleryTopAndStandbyLayouts() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        for state in ["long", "paused", "completed", "cancelled"] {
            app.launchArguments = ["-ui-testing", "-live-layout-preview", "-live-preview-state", state]
            app.launch()
            let gallery = app.scrollViews["livePreviewGallery"]
            XCTAssertTrue(gallery.waitForExistence(timeout: 5))
            capture("Live Activity 갤러리_\(state)_상단", app: app)
            gallery.swipeUp()
            XCTAssertTrue(app.staticTexts["StandBy 전체 화면 구성"].waitForExistence(timeout: 5))
            capture("Live Activity 갤러리_\(state)_StandBy", app: app)
            app.terminate()
        }
    }

    func testWidgetLayoutGalleryStates() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        for state in ["idle", "running", "paused"] {
            app.launchArguments = ["-ui-testing", "-widget-layout-review", "-widget-layout-state", state]
            app.launch()
            let gallery = app.scrollViews["widgetLayoutReview"]
            XCTAssertTrue(gallery.waitForExistence(timeout: 5))
            capture("위젯 갤러리_\(state)_상단", app: app)
            gallery.swipeUp()
            capture("위젯 갤러리_\(state)_하단", app: app)
            app.terminate()
        }
    }
}
