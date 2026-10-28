import XCTest

final class WaypointUITests: XCTestCase {
    @MainActor func testCreateJourneyAndStartFocus() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        XCTAssertTrue(app.buttons["createGoal"].waitForExistence(timeout: 10))
        app.buttons["createGoal"].tap()
        let title = app.textFields["goalTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap(); title.typeText("My journey")
        let station = app.textFields["stationName"]
        station.tap(); station.typeText("First station")
        app.buttons["saveGoal"].tap()
        XCTAssertTrue(app.staticTexts["My journey"].waitForExistence(timeout: 5))
        app.staticTexts["My journey"].tap()
        let depart = app.buttons["이 역으로 출발"]
        if !depart.isHittable { app.swipeUp() }
        XCTAssertTrue(depart.waitForExistence(timeout: 5)); depart.tap()
        let journeyScreenshot = XCTAttachment(screenshot: app.screenshot())
        journeyScreenshot.name = "여정 상세"; journeyScreenshot.lifetime = .keepAlways; add(journeyScreenshot)
        app.buttons["집중 운행 시작"].tap()
        XCTAssertTrue(app.buttons["일시정지"].waitForExistence(timeout: 5))
        if !app.buttons["일시정지"].isHittable { app.swipeUp() }
        app.buttons["일시정지"].tap()
        XCTAssertTrue(app.buttons["다시 출발"].waitForExistence(timeout: 5))
        let focusScreenshot = XCTAttachment(screenshot: app.screenshot())
        focusScreenshot.name = "집중 타이머"; focusScreenshot.lifetime = .keepAlways; add(focusScreenshot)
        app.buttons["다시 출발"].tap()
        app.buttons["집중 종료"].tap()
        app.buttons["현재까지 기록하고 종료"].tap()
        XCTAssertTrue(app.staticTexts["운행을 마쳤습니다"].waitForExistence(timeout: 5))
    }
}
