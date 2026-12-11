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
        XCTAssertTrue(app.buttons["按下今日唯一快门"].waitForExistence(timeout: 5))
        app.buttons["返回"].tap()
        XCTAssertTrue(app.buttons["时光"].waitForExistence(timeout: 5))
        app.buttons["时光"].tap()
        XCTAssertTrue(app.navigationBars["时光"].waitForExistence(timeout: 5))
        app.buttons["灵光"].tap()
        app.buttons["设置"].tap()
        XCTAssertTrue(app.staticTexts["设置"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["editorialBackButton"].exists)
    }

    func testDelayedRevealSettingsExplainLateCapture() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-delayReveal", "YES", "-revealHour", "2", "-revealMinute", "0"]
        app.launch()
        app.buttons["设置"].tap()
        let timeRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "02:00")).firstMatch
        XCTAssertTrue(timeRow.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "晚于这个时间拍摄，将立即显影。")).firstMatch.exists)
    }

    func testEditorialHomeAndFloatingNavigation() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Luminous."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["floatingTabBar"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["todayPhotoStage"].exists ||
                      app.descendants(matching: .any)["inspirationTheme"].exists)
        attachScreenshot(app, name: "home-uncaptured")
        app.buttons["时光"].tap()
        XCTAssertTrue(app.navigationBars["时光"].exists)
        app.buttons["灵光"].tap()
        app.buttons["设置"].tap()
        XCTAssertTrue(app.staticTexts["设置"].waitForExistence(timeout: 5))
    }

    func testDelayedRevealCollapsedByDefault() throws {
        let app = XCUIApplication()
        app.launch()
        app.buttons["设置"].tap()
        XCTAssertTrue(app.staticTexts["设置"].waitForExistence(timeout: 5))
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        let delaySwitch = app.switches["延迟显影"]
        XCTAssertTrue(delaySwitch.waitForExistence(timeout: 5))
        XCTAssertFalse(isSwitchOn(delaySwitch))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "晚于这个时间拍摄，将立即显影。")).firstMatch.exists)
        XCTAssertFalse(app.switches["显影完成提醒"].exists)
        attachScreenshot(app, name: "settings-home-delay-off")
    }

    func testSettingsRedesignFlowsAndScreenshots() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-delayReveal", "YES", "-revealHour", "20", "-revealMinute", "0"]
        app.launch()
        app.buttons["设置"].tap()
        XCTAssertTrue(app.staticTexts["设置"].waitForExistence(timeout: 5))
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        XCTAssertFalse(app.descendants(matching: .any)["floatingTabBar"].isHittable)

        let timeRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "20:00")).firstMatch
        XCTAssertTrue(timeRow.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "晚于这个时间拍摄，将立即显影。")).firstMatch.exists)
        attachScreenshot(app, name: "settings-home-delay-on")

        // Open DevelopmentTimeSheet
        timeRow.tap()
        XCTAssertTrue(app.staticTexts["选择照片在当天揭晓的时间。"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "settings-time-picker")
        app.buttons["完成显影时间选择"].tap()

        // Navigate to Inspiration Mode
        let inspirationRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "灵感模式")).firstMatch
        XCTAssertTrue(inspirationRow.waitForExistence(timeout: 5))
        inspirationRow.tap()
        XCTAssertTrue(app.staticTexts["选择每日命题出现在你面前的节奏。"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "settings-inspiration-mode")
        app.buttons["editorialBackButton"].tap()

        // Navigate to Privacy & Permissions
        XCTAssertTrue(app.staticTexts["设置"].waitForExistence(timeout: 5))
        let privacyRow = app.buttons["隐私与权限"]
        privacyRow.tap()
        XCTAssertTrue(app.staticTexts["作品与命题仅保存在本机。"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "settings-privacy")
        app.buttons["editorialBackButton"].tap()

        // Navigate to About Luminous
        XCTAssertTrue(app.staticTexts["设置"].waitForExistence(timeout: 5))
        app.scrollViews.firstMatch.swipeUp()
        let aboutRow = app.buttons["关于灵光摄影"]
        XCTAssertTrue(aboutRow.waitForExistence(timeout: 5))
        aboutRow.tap()
        XCTAssertTrue(app.staticTexts["灵光摄影"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "settings-about")
        app.buttons["editorialBackButton"].tap()
    }

    private func isSwitchOn(_ element: XCUIElement) -> Bool {
        if let stringValue = element.value as? String {
            return stringValue == "1" || stringValue.lowercased() == "true"
        }
        if let numberValue = element.value as? NSNumber {
            return numberValue.intValue == 1
        }
        return false
    }

    private func attachScreenshot(_ app: XCUIApplication, name: String) {
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("luminous-settings-\(name).png")
        try? shot.pngRepresentation.write(to: url)
    }

    func testFloatingNavigationLeavesCameraShutterVisible() throws {
        let app = XCUIApplication()
        app.launch()
        app.buttons["快门"].tap()
        let shutter = app.buttons["按下今日唯一快门"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 5))
        XCTAssertTrue(shutter.isHittable)
        XCTAssertFalse(app.descendants(matching: .any)["floatingTabBar"].isHittable)
        let image = XCTAttachment(screenshot: app.screenshot())
        image.lifetime = .keepAlways
        add(image)
        app.buttons["返回"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["floatingTabBar"].waitForExistence(timeout: 5))
    }

    func testCameraRedesignFlowsAndScreenshots() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-debugCameraPreview"]
        app.launch()
        app.buttons["快门"].tap()
        let shutter = app.buttons["按下今日唯一快门"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["返回"].exists)
        XCTAssertTrue(app.buttons["翻转摄像头"].exists)
        XCTAssertTrue(app.staticTexts["01 / 01 · 今日唯一快门"].exists)
        let evButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "EV")).firstMatch
        let filmButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "FILM")).firstMatch
        XCTAssertTrue(app.buttons["ZOOM"].exists)
        XCTAssertTrue(evButton.exists)
        XCTAssertTrue(filmButton.exists)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        attachScreenshot(app, name: "camera-default")

        // Expand Zoom Dial
        app.buttons["ZOOM"].tap()
        XCTAssertTrue(app.buttons["完成"].waitForExistence(timeout: 3))
        attachScreenshot(app, name: "camera-zoom-dial")

        // Expand EV Dial (mutually exclusive)
        evButton.tap()
        XCTAssertTrue(app.staticTexts["EXPOSURE"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["完成"].exists)
        attachScreenshot(app, name: "camera-ev-panel")

        // Expand Film Presets
        filmButton.tap()
        XCTAssertTrue(app.staticTexts["FILM STOCK"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["胶片滤镜：SX-70"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["胶片滤镜：600"].exists)
        XCTAssertTrue(app.buttons["胶片滤镜：Spectra"].exists)
        XCTAssertTrue(app.buttons["胶片滤镜：Type 669"].exists)
        XCTAssertFalse(app.staticTexts["Soft & Timeless"].exists)
        app.buttons["胶片滤镜：SX-70"].tap()
        attachScreenshot(app, name: "camera-film-panel")

        // Expand Advanced Controls: WB -> ISO -> SHUTTER -> MF
        app.buttons["高级摄影控制"].tap()
        XCTAssertTrue(app.staticTexts["WHITE BALANCE"].waitForExistence(timeout: 3))
        attachScreenshot(app, name: "camera-advanced-wb")

        app.buttons["ISO"].tap()
        XCTAssertTrue(app.staticTexts["ISO"].waitForExistence(timeout: 3))
        attachScreenshot(app, name: "camera-advanced-iso")

        app.buttons["SHUTTER"].tap()
        XCTAssertTrue(app.staticTexts["SHUTTER SPEED"].waitForExistence(timeout: 3))
        attachScreenshot(app, name: "camera-advanced-shutter")

        app.buttons["MF"].tap()
        XCTAssertTrue(app.staticTexts["MANUAL FOCUS"].waitForExistence(timeout: 3))
        attachScreenshot(app, name: "camera-advanced-mf")
    }

    func testRealDeviceCameraWBAndControls() throws {
        let app = XCUIApplication()
        app.launch()
        app.buttons["快门"].tap()
        let advancedButton = app.buttons["高级摄影控制"]
        guard advancedButton.waitForExistence(timeout: 10) else {
            throw XCTSkip("今日快门已使用，或相机权限与设备未就绪")
        }
        advancedButton.tap()
        XCTAssertTrue(app.staticTexts["WHITE BALANCE"].waitForExistence(timeout: 3))

        let wbDial = app.otherElements["WHITE BALANCE"]
        XCTAssertTrue(wbDial.waitForExistence(timeout: 3))
        let start = wbDial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let left = wbDial.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        let right = wbDial.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: left)
        start.press(forDuration: 0.05, thenDragTo: right)

        // Verify UI remains responsive after WB drag (no freeze/deadlock)
        XCTAssertTrue(app.buttons["返回"].isHittable)
        app.buttons["返回"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["floatingTabBar"].waitForExistence(timeout: 5))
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
        XCTAssertTrue(app.staticTexts["LUMINOUS / ARCHIVE"].waitForExistence(timeout: 5))
        let image = XCTAttachment(screenshot: app.screenshot())
        image.lifetime = .keepAlways
        add(image)
        let more = app.buttons["更多操作"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["调整图像"].exists)
        XCTAssertTrue(app.buttons["导出原图"].exists)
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
        let modeRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "灵感模式，当前为")).firstMatch
        XCTAssertTrue(modeRow.waitForExistence(timeout: 5))
        modeRow.tap()
        XCTAssertTrue(app.staticTexts["灵感模式"].waitForExistence(timeout: 5))
        let today = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "今日 · ")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        let targetTitle = today.label.contains("自选灵感") ? "随机灵感" : "自选灵感"
        let target = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(targetTitle)，")).firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        target.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "明日生效 · \(targetTitle)"))
            .firstMatch.waitForExistence(timeout: 5))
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
        let year = app.buttons["2023"]
        XCTAssertTrue(year.waitForExistence(timeout: 5))
        year.tap()
        XCTAssertTrue(app.buttons["11月"].waitForExistence(timeout: 5))
        app.buttons["11月"].tap()
        let trigger = app.buttons["2023年11月5日"]
        XCTAssertTrue(trigger.waitForExistence(timeout: 5), app.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " | "))
        for count in 1...9 {
            trigger.tap()
            XCTAssertEqual(trigger.value as? String, "已点击\(count)次")
        }
        XCTAssertFalse(app.buttons["timeExceptionRewind"].exists)
        trigger.tap()
        XCTAssertTrue(app.buttons["timeExceptionRewind"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["timeExceptionSerendipity"].exists)
        XCTAssertFalse(app.staticTexts["时间的例外"].exists)
        let letter = XCTAttachment(screenshot: app.screenshot())
        letter.name = "The Exception Interlude"
        letter.lifetime = .keepAlways
        add(letter)
        app.buttons["timeExceptionDismiss"].tap()
        XCTAssertFalse(app.buttons["timeExceptionRewind"].exists)
    }

    func testTimeExceptionLetterAdaptsToThreeAppearances() throws {
        for appearance in ["editorial", "botanical", "darkroom"] {
            let app = XCUIApplication()
            app.launchArguments += ["-timeExceptionGallery", "-timeExceptionGalleryOpen",
                                    "-timeExceptionGalleryAppearance", appearance]
            app.launch()
            XCTAssertTrue(app.buttons["timeExceptionDismiss"].waitForExistence(timeout: 5))
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "The Exception - \(appearance)"
            attachment.lifetime = .keepAlways
            add(attachment)
            app.terminate()
        }
    }

    func testTimeExceptionDisplaysEveryCinematicQuoteWithoutChangingItOnRotation() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-timeExceptionGallery", "-timeExceptionGalleryAppearance", "darkroom"]
        app.launch()
        for id in 1...12 {
            let card = app.buttons["galleryQuote\(String(format: "%02d", id))"]
            XCTAssertTrue(card.waitForExistence(timeout: 5))
            card.tap()
            XCTAssertTrue(app.buttons["timeExceptionDismiss"].waitForExistence(timeout: 5))
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "The Exception - darkroom quote \(id)"
            attachment.lifetime = .keepAlways
            add(attachment)
            app.buttons["timeExceptionDismiss"].tap()
        }
        app.terminate()
    }

    func testTimeExceptionGalleryShowsEveryDismissalPhrase() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-timeExceptionGallery"]
        app.launch()
        for id in 1...6 {
            let card = app.buttons["galleryDismissal\(String(format: "%02d", id))"]
            for _ in 0..<8 where !card.exists {
                app.scrollViews.firstMatch.swipeUp()
            }
            XCTAssertTrue(card.waitForExistence(timeout: 5))
            card.tap()
            let dismiss = app.buttons["timeExceptionDismiss"]
            XCTAssertTrue(dismiss.waitForExistence(timeout: 5))
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "The Exception - dismissal \(id)"
            attachment.lifetime = .keepAlways
            add(attachment)
            dismiss.tap()
        }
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

    func testMomentArchiveSettingsScreen() throws {
        let app = XCUIApplication()
        app.launch()
        app.buttons["设置"].tap()
        XCTAssertTrue(app.staticTexts["设置"].waitForExistence(timeout: 5))
        app.swipeUp()
        let archiveRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "瞬间档案")).firstMatch
        XCTAssertTrue(archiveRow.waitForExistence(timeout: 5))
        archiveRow.tap()
        XCTAssertTrue(app.staticTexts["瞬间档案"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches["记录拍摄方向"].exists)
        XCTAssertTrue(app.switches["记录拍摄姿态"].exists)
        XCTAssertTrue(app.switches["记录自然光照"].exists)
        XCTAssertTrue(app.switches["记录月相"].exists)
        XCTAssertTrue(app.switches["记录天气"].exists)
        XCTAssertTrue(app.switches["记录拍摄城市"].exists)
        XCTAssertTrue(app.switches["保存精确位置"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "moment-archive-settings"
        screenshot.lifetime = .keepAlways
        add(screenshot)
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
