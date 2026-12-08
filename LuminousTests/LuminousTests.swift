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

private actor MockCameraService: CameraCapturing {
    var isReady = true
    var shouldFail = false
    private(set) var captureCount = 0

    func configure(ready: Bool = true, fail: Bool = false) {
        isReady = ready
        shouldFail = fail
    }
    func preflight() throws {
        if !isReady { throw ShutterError.cameraUnavailable }
    }
    func capture() throws -> Data {
        captureCount += 1
        if shouldFail { throw ShutterError.captureFailed }
        return Data([1, 2, 3])
    }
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

    func testShutterConcurrencyAndRecovery() async throws {
        let container = try ModelContainer(for: ShutterRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let gate = ShutterGate(container: container, clock: clock)
        let camera = MockCameraService()
        let wins = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<10 {
                group.addTask { (try? await gate.capture(using: camera)) != nil }
            }
            var count = 0
            for await won in group where won { count += 1 }
            return count
        }
        XCTAssertEqual(wins, 1)
        let firstCount = await camera.captureCount
        XCTAssertEqual(firstCount, 1)

        let dayKey = DayKeyProvider().key(for: clock.now)
        try await gate.markDeleted(dayKey: dayKey)
        let restarted = ShutterGate(container: container, clock: clock)
        do {
            _ = try await restarted.capture(using: camera)
            XCTFail("Deleted artwork must not restore the shutter")
        } catch ShutterError.alreadyUsed { }
        clock.now = clock.now.addingTimeInterval(86_400)
        _ = try await restarted.capture(using: camera)
        let secondCount = await camera.captureCount
        XCTAssertEqual(secondCount, 2)
    }

    func testPreflightFailureDoesNotConsumeAndPostClaimFailureDoes() async throws {
        let container = try ModelContainer(for: ShutterRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let clock = FakeClock(Date(timeIntervalSince1970: 1_700_000_000))
        let gate = ShutterGate(container: container, clock: clock)
        let camera = MockCameraService()
        await camera.configure(ready: false)
        do {
            _ = try await gate.capture(using: camera)
            XCTFail("Unavailable camera should reject")
        } catch ShutterError.cameraUnavailable { }
        let preflightCount = await camera.captureCount
        XCTAssertEqual(preflightCount, 0)
        await camera.configure(fail: true)
        do {
            _ = try await gate.capture(using: camera)
            XCTFail("Failed capture should throw")
        } catch ShutterError.captureFailed { }
        let key = DayKeyProvider().key(for: clock.now)
        let record = try await gate.record(for: key)
        XCTAssertEqual(record?.state, .failedConsumed)
        let failedCount = await camera.captureCount
        XCTAssertEqual(failedCount, 1)
    }

    func testPerformanceExample() throws {
        // This is an example of a performance test case.
        self.measure {
            // Put the code you want to measure the time of here.
        }
    }

}
