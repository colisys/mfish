import XCTest
@testable import FishCore

final class WorkTimeCalculatorTests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day,
                                           hour: hour, minute: minute))!
    }

    func testActualWorkDurationDeductsOnlyLunchOverlap() {
        let day = date(2026, 11, 9, 0)
        let schedule = WorkSchedule(startMinutes: 540, endMinutes: 1080,
                                   lunchEnabled: true, lunchStartMinutes: 720, lunchEndMinutes: 780)
        let clock = ClockDay(start: date(2026, 11, 9, 8, 30), end: date(2026, 11, 9, 18, 20))
        XCTAssertEqual(WorkTimeCalculator.actualWorkDuration(for: clock, on: day, schedule: schedule,
                                                              calendar: calendar) ?? 0,
                       8 * 3600 + 50 * 60, accuracy: 1)

        let partialLunch = ClockDay(start: date(2026, 11, 9, 12, 30), end: date(2026, 11, 9, 13, 30))
        XCTAssertEqual(WorkTimeCalculator.actualWorkDuration(for: partialLunch, on: day, schedule: schedule,
                                                              calendar: calendar) ?? 0,
                       30 * 60, accuracy: 1)

        var noLunch = schedule
        noLunch.lunchEnabled = false
        XCTAssertEqual(WorkTimeCalculator.actualWorkDuration(for: clock, on: day, schedule: noLunch,
                                                              calendar: calendar) ?? 0,
                       9 * 3600 + 50 * 60, accuracy: 1)
    }

    func testExpectedMonthlyWorkDurationUsesWorkCalendarAndLunch() {
        let schedule = WorkSchedule(enabled: true, startMinutes: 540, endMinutes: 1080,
                                    restWeekdays: [1, 7], lunchEnabled: true,
                                    lunchStartMinutes: 720, lunchEndMinutes: 780)
        let workCalendar = WorkCalendar(holidays: HolidayCalendar(years: [], calendar: calendar),
                                        schedule: schedule, calendar: calendar)
        let hours = WorkTimeCalculator.expectedWorkDuration(inMonth: date(2026, 11, 9, 12),
                                                             workCalendar: workCalendar,
                                                             schedule: schedule, calendar: calendar)
        XCTAssertEqual(hours, 168 * 3600, accuracy: 1)
    }

    func testMonthlyExpectedHoursIncludePaidHolidays() {
        let schedule = WorkSchedule(enabled: true, startMinutes: 540, endMinutes: 1080,
                                    lunchEnabled: true, lunchStartMinutes: 720, lunchEndMinutes: 780)
        let unpaid = HolidayOverride(name: "事假", start: "2026-11-20", end: "2026-11-20")
        let paid = HolidayOverride(name: "带薪年假", start: "2026-11-20", end: "2026-11-20", isPaid: true)
        let withUnpaid = WorkCalendar(
            holidays: HolidayCalendar(years: [], overrides: [unpaid], calendar: calendar),
            schedule: schedule, calendar: calendar)
        let withPaid = WorkCalendar(
            holidays: HolidayCalendar(years: [], overrides: [paid], calendar: calendar),
            schedule: schedule, calendar: calendar)
        XCTAssertEqual(WorkTimeCalculator.expectedWorkDuration(inMonth: date(2026, 11, 9, 12),
                                                               workCalendar: withUnpaid, schedule: schedule,
                                                               calendar: calendar), 160 * 3600, accuracy: 1)
        XCTAssertEqual(WorkTimeCalculator.expectedWorkDuration(inMonth: date(2026, 11, 9, 12),
                                                               workCalendar: withPaid, schedule: schedule,
                                                               calendar: calendar), 168 * 3600, accuracy: 1)
    }

    func testMonthlyActualWorkDurationSumsCompletedRecordsOnly() {
        let schedule = WorkSchedule(startMinutes: 540, endMinutes: 1080,
                                    lunchEnabled: true, lunchStartMinutes: 720, lunchEndMinutes: 780)
        let records: [String: ClockDay] = [
            // 8:30–18:20 扣除 12:00–13:00 午休 = 8 小时 50 分。
            "2026-11-09": ClockDay(start: date(2026, 11, 9, 8, 30), end: date(2026, 11, 9, 18, 20)),
            "2026-11-10": ClockDay(start: date(2026, 11, 10, 9), end: date(2026, 11, 10, 18)),
            // 未打下班卡：没有时长可计。
            "2026-11-11": ClockDay(start: date(2026, 11, 11, 9)),
            // 下班早于上班：无效记录。
            "2026-11-12": ClockDay(start: date(2026, 11, 12, 18), end: date(2026, 11, 12, 9)),
            // 其它月份不计入。
            "2026-12-01": ClockDay(start: date(2026, 12, 1, 9), end: date(2026, 12, 1, 18)),
        ]
        let total = WorkTimeCalculator.actualWorkDuration(
            inMonth: date(2026, 11, 9, 12), clockIns: records, schedule: schedule, calendar: calendar)
        XCTAssertEqual(total, 16 * 3600 + 50 * 60, accuracy: 1)
    }

    func testMonthlyActualWorkDurationKeepsCutoffDayAndDropsLaterDays() {
        let schedule = WorkSchedule(startMinutes: 540, endMinutes: 1080,
                                    lunchEnabled: true, lunchStartMinutes: 720, lunchEndMinutes: 780)
        let records: [String: ClockDay] = [
            "2026-11-09": ClockDay(start: date(2026, 11, 9, 9), end: date(2026, 11, 9, 18)),
            "2026-11-10": ClockDay(start: date(2026, 11, 10, 9), end: date(2026, 11, 10, 18)),
        ]
        func total(until cutoff: Date?) -> TimeInterval {
            WorkTimeCalculator.actualWorkDuration(inMonth: date(2026, 11, 20, 12), clockIns: records,
                                                  schedule: schedule, until: cutoff, calendar: calendar)
        }
        XCTAssertEqual(total(until: nil), 16 * 3600, accuracy: 1)
        // 截止当天照常统计；之后的日期即使已有完整记录也不计入「已上班」。
        XCTAssertEqual(total(until: date(2026, 11, 9, 23)), 8 * 3600, accuracy: 1)
        XCTAssertEqual(total(until: date(2026, 11, 8, 12)), 0, accuracy: 1)
    }

    func testMonthlyActualWorkDurationWithoutLunchKeepsFullSpan() {
        let schedule = WorkSchedule(startMinutes: 540, endMinutes: 1080)
        let records = ["2026-11-09": ClockDay(start: date(2026, 11, 9, 9), end: date(2026, 11, 9, 18))]
        let total = WorkTimeCalculator.actualWorkDuration(
            inMonth: date(2026, 11, 9, 12), clockIns: records, schedule: schedule, calendar: calendar)
        XCTAssertEqual(total, 9 * 3600, accuracy: 1)
    }

    func testWorkdayCountConvertsSecondsIntoStandardDays() {
        XCTAssertEqual(WorkTimeCalculator.workdayCount(184 * 3600, hoursPerDay: 8), 23, accuracy: 0.001)
        XCTAssertEqual(WorkTimeCalculator.workdayCount(12 * 3600 + 30 * 60, hoursPerDay: 8), 1.6,
                       accuracy: 0.001)
        XCTAssertEqual(WorkTimeCalculator.workdayCount(11 * 3600 + 15 * 60, hoursPerDay: 7.5), 1.5,
                       accuracy: 0.001)
        XCTAssertEqual(WorkTimeCalculator.workdayCount(0, hoursPerDay: 8), 0, accuracy: 0.001)
        XCTAssertEqual(WorkTimeCalculator.workdayCount(-3600, hoursPerDay: 8), 0, accuracy: 0.001)
        XCTAssertEqual(WorkTimeCalculator.workdayCount(8 * 3600, hoursPerDay: 0), 0, accuracy: 0.001)
        XCTAssertEqual(WorkTimeCalculator.workdayCount(.nan, hoursPerDay: 8), 0, accuracy: 0.001)
    }

    func testDailyWorkHoursWarningUsesStrictThresholdAndLunchOverlap() {
        let schedule = WorkSchedule(startMinutes: 540, endMinutes: 1320,
                                    lunchEnabled: true, lunchStartMinutes: 720, lunchEndMinutes: 780)
        let workCalendar = WorkCalendar(holidays: HolidayCalendar(years: [], calendar: calendar),
                                       schedule: schedule, calendar: calendar)
        func comparison(endMinute: Int) -> WorkHoursComparison {
            WorkTimeCalculator.workHoursComparison(
                clockIns: ["2026-11-09": ClockDay(start: date(2026, 11, 9, 9),
                                                   end: date(2026, 11, 9, 22, endMinute))],
                from: date(2026, 11, 9, 0), until: date(2026, 11, 10, 0), standardHours: 8,
                workCalendar: workCalendar, schedule: schedule, calendar: calendar)
        }
        let boundary = comparison(endMinute: 0)
        XCTAssertEqual(boundary.scheduledSeconds, 12 * 3600)
        XCTAssertEqual(boundary.actualSeconds, 12 * 3600)
        XCTAssertFalse(boundary.needsWarning)
        XCTAssertTrue(comparison(endMinute: 1).actualExceedsWarning)
    }

    func testWeeklyComparisonIncludesCrossMonthAndRestDayRecords() {
        let schedule = WorkSchedule(enabled: true, startMinutes: 540, endMinutes: 1320, restWeekdays: [1],
                                    lunchEnabled: true, lunchStartMinutes: 720, lunchEndMinutes: 780)
        let workCalendar = WorkCalendar(holidays: HolidayCalendar(years: [], calendar: calendar),
                                       schedule: schedule, calendar: calendar)
        let records = [
            "2026-10-26": ClockDay(start: date(2026, 10, 26, 9), end: date(2026, 10, 26, 22)),
            "2026-11-01": ClockDay(start: date(2026, 11, 1, 9), end: date(2026, 11, 1, 22)),
            "2026-10-27": ClockDay(start: date(2026, 10, 27, 9)),
            "2026-11-02": ClockDay(start: date(2026, 11, 2, 9), end: date(2026, 11, 2, 22)),
        ]
        let result = WorkTimeCalculator.workHoursComparison(
            clockIns: records, from: date(2026, 10, 26, 0), until: date(2026, 11, 2, 0),
            standardHours: 40, workCalendar: workCalendar, schedule: schedule, calendar: calendar)
        XCTAssertEqual(result.scheduledSeconds, 72 * 3600)
        XCTAssertEqual(result.actualSeconds, 24 * 3600)
        XCTAssertEqual(result.completedDays, 2)
        XCTAssertTrue(result.scheduledExceedsWarning)
        XCTAssertFalse(result.actualExceedsWarning)
    }

    func testWeeklyWarningStartsAboveSixtyHours() {
        let boundary = WorkHoursComparison(scheduledSeconds: 60 * 3600, actualSeconds: 60 * 3600,
                                           completedDays: 5, standardSeconds: 40 * 3600)
        XCTAssertEqual(boundary.thresholdSeconds, 60 * 3600)
        XCTAssertFalse(boundary.needsWarning)
        let exceeded = WorkHoursComparison(scheduledSeconds: 60 * 3600 + 1,
                                           actualSeconds: 60 * 3600 + 1,
                                           completedDays: 5, standardSeconds: 40 * 3600)
        XCTAssertTrue(exceeded.scheduledExceedsWarning)
        XCTAssertTrue(exceeded.actualExceedsWarning)
    }

    func testConfigurableThresholdChangesWarning() {
        let schedule = WorkSchedule(enabled: true, startMinutes: 540, endMinutes: 1200,
                                    lunchEnabled: true, lunchStartMinutes: 720, lunchEndMinutes: 780)
        let workCalendar = WorkCalendar(holidays: HolidayCalendar(years: [], calendar: calendar),
                                       schedule: schedule, calendar: calendar)
        // 11 net hours: 11h / 8h = 1.375 -> no warning at 150%, warning at 130%.
        func comparison(threshold: Int) -> WorkHoursComparison {
            WorkTimeCalculator.workHoursComparison(
                clockIns: ["2026-11-09": ClockDay(start: date(2026, 11, 9, 9),
                                                   end: date(2026, 11, 9, 21))],
                from: date(2026, 11, 9, 0), until: date(2026, 11, 10, 0), standardHours: 8,
                thresholdPercent: threshold, workCalendar: workCalendar, schedule: schedule,
                calendar: calendar)
        }
        XCTAssertEqual(comparison(threshold: 150).actualSeconds, 11 * 3600)
        XCTAssertFalse(comparison(threshold: 150).needsWarning)
        XCTAssertTrue(comparison(threshold: 130).needsWarning)
        XCTAssertEqual(comparison(threshold: 130).worstRatio, 1.4, accuracy: 0.001)
    }

    func testCustomStandardHoursDriveThreshold() {
        let schedule = WorkSchedule(enabled: true, startMinutes: 540, endMinutes: 1140)
        let workCalendar = WorkCalendar(holidays: HolidayCalendar(years: [], calendar: calendar),
                                       schedule: schedule, calendar: calendar)
        // 10 net hours against a 6h standard: 10 / 6 = 1.67 -> warns at 150%.
        let result = WorkTimeCalculator.workHoursComparison(
            clockIns: [:], from: date(2026, 11, 9, 0), until: date(2026, 11, 10, 0),
            standardHours: 6, workCalendar: workCalendar, schedule: schedule, calendar: calendar)
        XCTAssertEqual(result.scheduledSeconds, 10 * 3600)
        XCTAssertTrue(result.scheduledExceedsWarning)
        XCTAssertFalse(result.actualExceedsWarning)
    }

    func testOvertimeSummaryCountsOnlyCompletedLateClockOutsInRange() {
        let schedule = WorkSchedule(startMinutes: 540, endMinutes: 1080)
        let records: [String: ClockDay] = [
            "2026-11-09": ClockDay(start: date(2026, 11, 9, 8, 30), end: date(2026, 11, 9, 18, 30)),
            "2026-11-10": ClockDay(start: date(2026, 11, 10, 9), end: date(2026, 11, 10, 17, 59)),
            "2026-11-11": ClockDay(start: date(2026, 11, 11, 9), end: date(2026, 11, 11, 19, 15)),
            "2026-11-12": ClockDay(start: date(2026, 11, 12, 9)),
            "2026-12-01": ClockDay(start: date(2026, 12, 1, 9), end: date(2026, 12, 1, 18, 30)),
        ]
        let summary = WorkTimeCalculator.overtimeSummary(clockIns: records,
                                                         from: date(2026, 11, 9, 0),
                                                         until: date(2026, 12, 1, 0),
                                                         schedule: schedule, calendar: calendar)
        XCTAssertEqual(summary.lateDays, 2)
        XCTAssertEqual(summary.totalSeconds, 6_300)
    }

    func testOvertimeSummaryIgnoresCheckoutsInsideFirstReminderCycle() {
        let schedule = WorkSchedule(startMinutes: 540, endMinutes: 1080)
        let records: [String: ClockDay] = [
            // 18:20：落在下班后 30 分钟的提醒周期内，不算晚下班。
            "2026-11-09": ClockDay(start: date(2026, 11, 9, 8, 30), end: date(2026, 11, 9, 18, 20)),
            // 18:31：刚超出第一个提醒周期，晚下班 31 分钟。
            "2026-11-10": ClockDay(start: date(2026, 11, 10, 9), end: date(2026, 11, 10, 18, 31)),
            // 提前下班不算。
            "2026-11-11": ClockDay(start: date(2026, 11, 11, 9), end: date(2026, 11, 11, 17, 59)),
        ]
        let summary = WorkTimeCalculator.overtimeSummary(clockIns: records,
                                                         from: date(2026, 11, 9, 0),
                                                         until: date(2026, 11, 12, 0),
                                                         schedule: schedule, graceMinutes: 30,
                                                         calendar: calendar)
        XCTAssertEqual(summary.lateDays, 1)
        XCTAssertEqual(summary.totalSeconds, 31 * 60)
    }
}
