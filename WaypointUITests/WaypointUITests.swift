import XCTest

final class WaypointUITests: XCTestCase {
    @MainActor private func launchJourney(largeText: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.buttons["createGoal"].waitForExistence(timeout: 10))
        app.buttons["createGoal"].tap()
        let title = app.textFields["goalTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap(); title.typeText("My journey")
        app.buttons["saveGoal"].tap()
        XCTAssertTrue(app.staticTexts["My journey"].firstMatch.waitForExistence(timeout: 5))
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
        app.buttons["pauseFocus"].tap()
        XCTAssertTrue(app.buttons["resumeFocus"].waitForExistence(timeout: 5))
        capture("집중 타이머", app: app)
        app.buttons["resumeFocus"].tap()
        app.buttons["finishFocus"].tap()
        app.buttons["현재까지 기록하고 종료"].tap()
        XCTAssertTrue(app.staticTexts["운행을 마쳤습니다"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["목적지에 한 걸음 더 가까워졌어요. 다음 집중도 이 역에서 이어갑니다."].exists)
        capture("집중 결과", app: app)
        app.buttons["여정으로 돌아가기"].tap()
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
}
