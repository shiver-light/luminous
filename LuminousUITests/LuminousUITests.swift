//
//  LuminousUITests.swift
//  LuminousUITests
//
//  Created by raymond on 2026/12/8.
//

import XCTest

final class LuminousUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testExample() throws {
        // UI tests must launch the application that they test.
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.staticTexts["今日灵光"].waitForExistence(timeout: 5))
        app.buttons["快门"].tap()
        XCTAssertTrue(app.navigationBars["快门"].waitForExistence(timeout: 5))
        app.buttons["时光"].tap()
        XCTAssertTrue(app.navigationBars["时光"].exists)
        app.buttons["灵光"].tap()
        app.buttons["设置"].tap()
        XCTAssertTrue(app.navigationBars["设置"].exists)
    }

    func testDelayedRevealSettingsExplainLateCapture() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-delayReveal", "YES", "-revealHour", "2", "-revealMinute", "0"]
        app.launch()
        app.buttons["设置"].tap()
        XCTAssertTrue(app.staticTexts["当天 02:00 显影"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["在这个时间之后拍摄，会立即显影。"].exists)
    }

    func testEditorialHomeAndFloatingNavigation() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Luminous."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["floatingTabBar"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["todayPhotoStage"].exists ||
                      app.descendants(matching: .any)["inspirationTheme"].exists)
        app.buttons["时光"].tap()
        XCTAssertTrue(app.navigationBars["时光"].exists)
        app.buttons["灵光"].tap()
        app.buttons["设置"].tap()
        XCTAssertTrue(app.navigationBars["设置"].exists)
    }

    func testFloatingNavigationLeavesCameraShutterVisible() throws {
        let app = XCUIApplication()
        app.launch()
        app.buttons["快门"].tap()
        let shutter = app.buttons["按下今日唯一快门"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 5))
        XCTAssertTrue(shutter.isHittable)
        let image = XCTAttachment(screenshot: app.screenshot())
        image.lifetime = .keepAlways
        add(image)
    }

    func testPhotoDetailActionsAreInNavigationBar() throws {
        let app = XCUIApplication()
        app.launch()
        let floatingBar = app.descendants(matching: .any)["floatingTabBar"]
        floatingBar.buttons["时光"].tap()
        let revealedDay = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "已显影")).firstMatch
        guard revealedDay.waitForExistence(timeout: 5) else {
            throw XCTSkip("当前月份没有已显影作品")
        }
        revealedDay.tap()
        XCTAssertTrue(app.navigationBars["作品详情"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["调整图像"].waitForExistence(timeout: 5))
        let image = XCTAttachment(screenshot: app.screenshot())
        image.lifetime = .keepAlways
        add(image)
        let more = app.navigationBars["作品详情"].buttons["更多操作"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["导出调整后"].exists)
        XCTAssertTrue(app.buttons["导出原图"].exists)
        XCTAssertTrue(app.buttons["分享"].exists)
        XCTAssertTrue(app.buttons["删除"].exists)
    }

    func testCalendarMonthPickerAndReturnToCurrentMonth() throws {
        let app = XCUIApplication()
        app.launch()
        let floatingBar = app.descendants(matching: .any)["floatingTabBar"]
        floatingBar.buttons["时光"].tap()
        let current = app.buttons["returnToCurrentMonth"]
        XCTAssertTrue(current.waitForExistence(timeout: 5))
        XCTAssertFalse(current.isEnabled)

        app.buttons["上个月"].tap()
        XCTAssertTrue(current.isEnabled)
        floatingBar.buttons["灵光"].tap()
        floatingBar.buttons["时光"].tap()
        XCTAssertTrue(current.isEnabled)
        floatingBar.buttons["时光"].tap()
        XCTAssertFalse(current.isEnabled)

        app.buttons["年月选择"].tap()
        XCTAssertTrue(app.buttons["选择年份"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["1月"].exists)
        let image = XCTAttachment(screenshot: app.screenshot())
        image.lifetime = .keepAlways
        add(image)
        app.buttons["选择年份"].tap()
        XCTAssertFalse(app.buttons["1月"].exists)
        let yearsImage = XCTAttachment(screenshot: app.screenshot())
        yearsImage.lifetime = .keepAlways
        add(yearsImage)
        app.buttons["年月选择"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertFalse(app.buttons["选择年份"].exists)
        app.buttons["年月选择"].tap()
        app.scrollViews.firstMatch
            .coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5)).tap()
        XCTAssertFalse(app.buttons["选择年份"].exists)
    }

    func testCalendarSwipeAndMonthSelection() throws {
        let app = XCUIApplication()
        app.launch()
        let floatingBar = app.descendants(matching: .any)["floatingTabBar"]
        floatingBar.buttons["时光"].tap()
        let current = app.buttons["returnToCurrentMonth"]
        let grid = app.scrollViews.firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["下个月"].isEnabled)
        grid.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.25))
            .press(forDuration: 0.05, thenDragTo: grid.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.25)))
        XCTAssertTrue(current.isEnabled)
        grid.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.25))
            .press(forDuration: 0.05, thenDragTo: grid.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.25)))
        let returnedToCurrentMonth = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == false"), object: current)
        XCTAssertEqual(XCTWaiter.wait(for: [returnedToCurrentMonth], timeout: 3), .completed)
        app.buttons["年月选择"].tap()
        app.buttons["1月"].tap()
        XCTAssertFalse(app.buttons["选择年份"].exists)
    }

    func testInspirationModePreferenceExplainsNextDayEffect() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launch()
        app.buttons["设置"].tap()
        app.staticTexts["灵感模式"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["灵感模式"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "今日 · ")).firstMatch.exists)
        let choice = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "自选灵感，")).firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        XCTAssertTrue(app.staticTexts["明日生效 · 自选灵感"].exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    #if DEBUG
    func testHiddenDebugResetMenuRequiresTenHistoricalDayTaps() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launch()
        let floatingBar = app.descendants(matching: .any)["floatingTabBar"]
        floatingBar.buttons["时光"].tap()
        let monthPicker = app.buttons["年月选择"]
        if !monthPicker.waitForExistence(timeout: 3) { floatingBar.buttons["时光"].tap() }
        XCTAssertTrue(monthPicker.waitForExistence(timeout: 5))
        monthPicker.tap()
        app.buttons["选择年份"].tap()
        for _ in 0..<3 { app.buttons["更早年份"].tap() }
        app.buttons["1991"].tap()
        app.buttons["11月"].tap()
        let trigger = app.buttons["1991年11月1日"]
        XCTAssertTrue(trigger.waitForExistence(timeout: 5))
        for count in 1...9 {
            trigger.tap()
            XCTAssertEqual(trigger.value as? String, "已点击\(count)次")
        }
        XCTAssertFalse(app.buttons["重置今日快门与作品"].exists)
        trigger.tap()
        XCTAssertTrue(app.buttons["重置今日快门与作品"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["重置今日灵感主题"].exists)
        app.buttons["取消"].tap()
    }
    #endif

    func testOctober2026CalendarShowsFirstDay() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launch()
        let floatingBar = app.descendants(matching: .any)["floatingTabBar"]
        floatingBar.buttons["时光"].tap()
        let monthTitle = app.buttons["年月选择"]
        XCTAssertTrue(monthTitle.waitForExistence(timeout: 5))
        monthTitle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let yearButton = app.buttons["选择年份"]
        guard let initialYear = Int(yearButton.value as? String ?? ""), initialYear >= 2026 else {
            throw XCTSkip("2026 年尚未到来")
        }
        for _ in 2026..<initialYear { app.buttons["上一年"].tap() }
        app.buttons["10月"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "1 日")).firstMatch
            .waitForExistence(timeout: 5))
        let image = XCTAttachment(screenshot: app.screenshot())
        image.lifetime = .keepAlways
        add(image)
    }

    func testOctober2026LandscapeCalendarCanReachLastDay() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launch()
        let floatingBar = app.descendants(matching: .any)["floatingTabBar"]
        floatingBar.buttons["时光"].tap()
        let title = app.buttons["年月选择"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let yearButton = app.buttons["选择年份"]
        guard let initialYear = Int(yearButton.value as? String ?? ""), initialYear >= 2026 else {
            throw XCTSkip("2026 年尚未到来")
        }
        for _ in 2026..<initialYear { app.buttons["上一年"].tap() }
        app.buttons["10月"].tap()
        let firstDay = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "1 日")).firstMatch
        let lastDay = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "31 日")).firstMatch
        XCTAssertTrue(firstDay.exists)
        XCTAssertTrue(lastDay.exists)
        app.swipeUp()
        XCTAssertTrue(lastDay.frame.intersects(app.frame))
    }

    func testLaunchPerformance() throws {
        if #available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 7.0, *) {
            // This measures how long it takes to launch your application.
            measure(metrics: [XCTApplicationLaunchMetric()]) {
                XCUIApplication().launch()
            }
        }
    }

    func testPinchZoomOnPhysicalCamera() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("模拟器没有真实相机")
        #else
        let app = XCUIApplication()
        app.launch()
        app.buttons["快门"].tap()
        let zoomValue = app.buttons["zoomValue"]
        guard zoomValue.waitForExistence(timeout: 10) else {
            throw XCTSkip("今日快门已使用，或相机权限与设备未就绪")
        }
        let preview = app.otherElements["cameraPreview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        let before = zoomValue.value as? String
        app.buttons["二倍变焦"].tap()
        XCTAssertNotEqual(zoomValue.value as? String, before)
        app.buttons["一倍变焦"].tap()
        preview.pinch(withScale: 2, velocity: 1)
        let changed = NSPredicate(format: "value != %@", before ?? "")
        expectation(for: changed, evaluatedWith: zoomValue)
        waitForExpectations(timeout: 5)
        #endif
    }
}
