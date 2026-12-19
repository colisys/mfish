import XCTest
import Foundation
@testable import FishCore

final class ClockSyncTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("mfish-clock-sync-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func at(_ offset: TimeInterval) -> Date {
        Date(timeIntervalSince1970: 1_700_000_000 + offset)
    }

    private func clocksURL(_ device: UUID) -> URL {
        directory.appendingPathComponent("clocks-\(device.uuidString).json")
    }

    func testFirstHistoryMergeAcrossTwoComputers() throws {
        let deviceA = UUID()
        let deviceB = UUID()
        let keyA = "2026-11-09"
        let keyAOther = "2026-11-10"
        let keyB = "2026-11-11"
        let dayA = ClockDay(start: at(10 * 3600), end: at(19 * 3600))
        let olderDayAOnB = ClockDay(start: at(10 * 3600 + 60), end: at(18 * 3600))
        let dayAOther = ClockDay(start: at(86400 + 10 * 3600), end: at(86400 + 19 * 3600))
        let dayB = ClockDay(start: at(2 * 86400 + 10 * 3600), end: at(2 * 86400 + 19 * 3600))

        var a = FishRecords()
        a.setClock(dayA, for: keyA, at: at(2_000))
        a.setClock(dayAOther, for: keyAOther, at: at(2_060))
        var b = FishRecords()
        b.setClock(olderDayAOnB, for: keyA, at: at(1_000))
        b.setClock(dayB, for: keyB, at: at(2_100))

        a = try ClockSync.exchange(a, in: directory, device: deviceA)
        b = try ClockSync.exchange(b, in: directory, device: deviceB)
        a = try ClockSync.exchange(a, in: directory, device: deviceA)

        XCTAssertEqual(a.clockIns.count, 3)
        XCTAssertEqual(b.clockIns.count, 3)
        XCTAssertEqual(a.clockIns[keyA], dayA)
        XCTAssertEqual(b.clockIns[keyA], dayA)
        XCTAssertEqual(a.clockIns[keyAOther], dayAOther)
        XCTAssertEqual(b.clockIns[keyAOther], dayAOther)
        XCTAssertEqual(a.clockIns[keyB], dayB)
        XCTAssertEqual(b.clockIns[keyB], dayB)
        XCTAssertTrue(FileManager.default.fileExists(atPath: clocksURL(deviceA).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: clocksURL(deviceB).path))
    }

    func testCrossDeviceModificationAndDeletion() throws {
        let deviceA = UUID()
        let deviceB = UUID()
        let keyA = "2026-11-09"
        let keyB = "2026-11-10"
        let initialA = ClockDay(start: at(10 * 3600), end: at(18 * 3600))
        let initialB = ClockDay(start: at(86400 + 10 * 3600), end: at(86400 + 18 * 3600))
        let modifiedA = ClockDay(start: at(10 * 3600 + 600), end: at(18 * 3600 + 600))

        var a = FishRecords()
        a.setClock(initialA, for: keyA, at: at(1_000))
        a.setClock(initialB, for: keyB, at: at(1_000))
        a = try ClockSync.exchange(a, in: directory, device: deviceA)
        var b = try ClockSync.exchange(FishRecords(), in: directory, device: deviceB)
        XCTAssertEqual(b.clockIns[keyA], initialA)
        XCTAssertEqual(b.clockIns[keyB], initialB)

        a.setClock(modifiedA, for: keyA, at: at(2_000))
        b.setClock(nil, for: keyB, at: at(3_000))
        a = try ClockSync.exchange(a, in: directory, device: deviceA)
        b = try ClockSync.exchange(b, in: directory, device: deviceB)
        a = try ClockSync.exchange(a, in: directory, device: deviceA)

        for records in [a, b] {
            XCTAssertEqual(records.clockIns.count, 1)
            XCTAssertEqual(records.clockIns[keyA], modifiedA)
            XCTAssertNil(records.clockIns[keyB])
        }
    }

    func testOfflineStaleCopyDoesNotResurrectDeletedClock() throws {
        let deviceA = UUID()
        let deviceB = UUID()
        let key = "2026-11-09"
        let initial = ClockDay(start: at(10 * 3600), end: at(18 * 3600))

        var a = FishRecords()
        a.setClock(initial, for: key, at: at(1_000))
        a = try ClockSync.exchange(a, in: directory, device: deviceA)
        var b = try ClockSync.exchange(FishRecords(), in: directory, device: deviceB)
        let offlineCopy = b
        XCTAssertEqual(offlineCopy.clockIns[key], initial)

        a.setClock(nil, for: key, at: at(2_000))
        a = try ClockSync.exchange(a, in: directory, device: deviceA)
        XCTAssertNil(a.clockIns[key])

        b = try ClockSync.exchange(offlineCopy, in: directory, device: deviceB)
        XCTAssertNil(b.clockIns[key])
        XCTAssertTrue(b.clockIns.isEmpty)

        a = try ClockSync.exchange(a, in: directory, device: deviceA)
        XCTAssertNil(a.clockIns[key])
        XCTAssertTrue(a.clockIns.isEmpty)
    }

    func testFiredKeysStayLocal() throws {
        let deviceA = UUID()
        let deviceB = UUID()
        let key = "2026-11-09"
        let day = ClockDay(start: at(10 * 3600), end: at(18 * 3600))
        let keysA = ["work-start-2026-11-09", "work-end-2026-11-09"]
        let keysB = ["lunch-2026-11-10"]

        var a = FishRecords()
        a.setClock(day, for: key, at: at(1_000))
        a.firedKeys = keysA
        var b = FishRecords()
        b.firedKeys = keysB

        a = try ClockSync.exchange(a, in: directory, device: deviceA)
        b = try ClockSync.exchange(b, in: directory, device: deviceB)
        a = try ClockSync.exchange(a, in: directory, device: deviceA)

        XCTAssertEqual(a.firedKeys, keysA)
        XCTAssertEqual(b.firedKeys, keysB)
        XCTAssertEqual(a.clockIns[key], day)
        XCTAssertEqual(b.clockIns[key], day)
    }

    func testCorruptPeerFileIsNotOverwritten() throws {
        let device = UUID()
        let other = UUID()
        let key = "2026-11-09"
        let initial = ClockDay(start: at(10 * 3600), end: at(18 * 3600))
        let modified = ClockDay(start: at(10 * 3600 + 300), end: at(18 * 3600 + 300))
        var records = FishRecords()
        records.setClock(initial, for: key, at: at(1_000))
        records = try ClockSync.exchange(records, in: directory, device: device)

        let ownURL = clocksURL(device)
        let ownBefore = try Data(contentsOf: ownURL)
        let corruptURL = clocksURL(other)
        let corruptData = Data("{corrupt".utf8)
        try corruptData.write(to: corruptURL)
        records.setClock(modified, for: key, at: at(2_000))

        XCTAssertThrowsError(try ClockSync.exchange(records, in: directory, device: device))
        XCTAssertEqual(try Data(contentsOf: corruptURL), corruptData)
        XCTAssertEqual(try Data(contentsOf: ownURL), ownBefore)
    }

    func testCorruptOwnFileIsNotOverwritten() throws {
        let device = UUID()
        let key = "2026-11-09"
        let initial = ClockDay(start: at(10 * 3600), end: at(18 * 3600))
        let modified = ClockDay(start: at(10 * 3600 + 300), end: at(18 * 3600 + 300))
        var records = FishRecords()
        records.setClock(initial, for: key, at: at(1_000))
        records = try ClockSync.exchange(records, in: directory, device: device)

        let ownURL = clocksURL(device)
        let corruptData = Data("not json".utf8)
        try corruptData.write(to: ownURL)
        records.setClock(modified, for: key, at: at(2_000))

        XCTAssertThrowsError(try ClockSync.exchange(records, in: directory, device: device))
        XCTAssertEqual(try Data(contentsOf: ownURL), corruptData)
    }
}
