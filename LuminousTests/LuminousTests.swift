//
//  LuminousTests.swift
//  LuminousTests
//
//  Created by raymond on 2026/12/8.
//

import XCTest
import SwiftData
@testable import Luminous

private final class FakeClock: Clock {
    var now: Date
    init(_ now: Date) { self.now = now }
}

final class LuminousTests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor func testExample() throws {
        let container = try ModelContainer(for: DailyPrompt.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let prompts = [PhotoPrompt(id: "a", title: "微光", hint: "寻找微光")]
        let service = PromptService(context: container.mainContext, clock: clock, prompts: prompts)
        let first = try service.today()
        XCTAssertEqual(try service.today().prompt, first.prompt)
        let restarted = PromptService(context: container.mainContext, clock: clock, prompts: prompts)
        XCTAssertEqual(try restarted.today().persistentModelID, first.persistentModelID)
        clock.now = clock.now.addingTimeInterval(86_400)
        XCTAssertNotEqual(try service.today().dayKey, first.dayKey)
    }

    func testDayKeysAtLeapDayAndTimeZones() {
        let date = ISO8601DateFormatter().date(from: "2024-03-01T00:30:00Z")!
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        var west = Calendar(identifier: .gregorian)
        west.timeZone = TimeZone(secondsFromGMT: -8 * 3600)!
        XCTAssertEqual(DayKeyProvider(calendar: utc).key(for: date), "2024-03-01")
        XCTAssertEqual(DayKeyProvider(calendar: west).key(for: date), "2024-02-29")
    }

    func testPerformanceExample() throws {
        // This is an example of a performance test case.
        self.measure {
            // Put the code you want to measure the time of here.
        }
    }

}
