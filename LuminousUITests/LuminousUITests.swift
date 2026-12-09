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
        XCTAssertTrue(app.descendants(matching: .any)["todayPhotoStage"].exists)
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
        app.buttons["时光"].tap()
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
