import XCTest
@testable import HabitTracker

final class BitHabitTests: XCTestCase {

    func testBuildHabitEvaluation() {
        let habit = Habit(name: "Water", mode: .build, trackingType: .count, unit: "glasses", dailyTarget: 8)
        XCTAssertEqual(habit.evaluate(logValue: nil).ratio, 0)
        XCTAssertFalse(habit.evaluate(logValue: 4).isSuccess)
        XCTAssertEqual(habit.evaluate(logValue: 4).ratio, 0.5, accuracy: 0.001)
        XCTAssertTrue(habit.evaluate(logValue: 8).isSuccess)
        XCTAssertTrue(habit.evaluate(logValue: 10).isSuccess)
    }

    func testQuitHabitEvaluation() {
        let yesNoQuit = Habit(name: "No Sugar", mode: .quit, trackingType: .yesNo)
        XCTAssertTrue(yesNoQuit.evaluate(logValue: 1).isSuccess)
        XCTAssertTrue(yesNoQuit.evaluate(logValue: -1).isSlip)
        XCTAssertFalse(yesNoQuit.evaluate(logValue: 0).isSuccess)

        let limitQuit = Habit(name: "Coffee", mode: .quit, trackingType: .count, dailyTarget: 1)
        XCTAssertTrue(limitQuit.evaluate(logValue: 1).isSuccess)
        XCTAssertTrue(limitQuit.evaluate(logValue: 2).isSlip)
    }

    func testDailyStreakPreservesRestDays() {
        let habit = Habit(name: "Run", mode: .build, trackingType: .yesNo)
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let yesterday = cal.date(byAdding: .day, value: -1, to: today)!
        let twoDaysAgo = cal.date(byAdding: .day, value: -2, to: today)!

        let logs: [String: HabitLog] = [
            DateHelper.string(from: today): HabitLog(habitId: habit.id, date: DateHelper.string(from: today), value: 1),
            DateHelper.string(from: yesterday): HabitLog(habitId: habit.id, date: DateHelper.string(from: yesterday), value: 0, isRestDay: true),
            DateHelper.string(from: twoDaysAgo): HabitLog(habitId: habit.id, date: DateHelper.string(from: twoDaysAgo), value: 1)
        ]

        XCTAssertEqual(StreakCalculator.currentStreak(for: habit, logsByDate: logs), 2)
        XCTAssertEqual(StreakCalculator.streakLabel(for: habit, logsByDate: logs), "2d")
    }

    func testWeeklyStreakCalculation() {
        let habit = Habit(name: "Gym", mode: .build, trackingType: .yesNo, frequencyType: .weekly, weeklyTarget: 2)
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let thisWeekStart = cal.date(from: cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: today))!
        let lastWeekStart = cal.date(byAdding: .weekOfYear, value: -1, to: thisWeekStart)!

        let d1 = thisWeekStart
        let d2 = cal.date(byAdding: .day, value: 1, to: thisWeekStart)!
        let p1 = lastWeekStart
        let p2 = cal.date(byAdding: .day, value: 2, to: lastWeekStart)!

        let logs: [String: HabitLog] = [
            DateHelper.string(from: d1): HabitLog(habitId: habit.id, date: DateHelper.string(from: d1), value: 1),
            DateHelper.string(from: d2): HabitLog(habitId: habit.id, date: DateHelper.string(from: d2), value: 1),
            DateHelper.string(from: p1): HabitLog(habitId: habit.id, date: DateHelper.string(from: p1), value: 1),
            DateHelper.string(from: p2): HabitLog(habitId: habit.id, date: DateHelper.string(from: p2), value: 1)
        ]

        XCTAssertEqual(StreakCalculator.currentStreak(for: habit, logsByDate: logs), 2)
        XCTAssertEqual(StreakCalculator.streakLabel(for: habit, logsByDate: logs), "2w")
    }

    func testQuitStatsAndSavings() {
        let cal = Calendar.current
        let threeDaysAgo = cal.date(byAdding: .day, value: -3, to: cal.startOfDay(for: Date()))!
        let habit = Habit(
            name: "No Delivery",
            mode: .quit,
            trackingType: .yesNo,
            costPerDay: 15.0,
            quitStartDate: DateHelper.string(from: threeDaysAgo)
        )
        let stats = StreakCalculator.quitStats(for: habit, logsByDate: [:])
        XCTAssertNotNil(stats)
        XCTAssertGreaterThanOrEqual(stats?.days ?? 0, 3)
        XCTAssertGreaterThanOrEqual(stats?.saved ?? 0, 45.0)
    }

    func testPausedHabitNotScheduled() {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        let habit = Habit(name: "Gym", pausedUntil: DateHelper.string(from: tomorrow))
        XCTAssertTrue(habit.isPaused(on: Date()))
        XCTAssertFalse(habit.isScheduled(on: Date()))
    }

    func testMilestones() {
        XCTAssertEqual(StreakCalculator.achievedMilestones(for: 35), [7, 21, 30])
        XCTAssertEqual(StreakCalculator.achievedMilestones(for: 5), [])
    }

    func testCodableBackwardCompatibilityAndSnapshotRoundTrip() throws {
        let minimalJSON = """
        {
          "id": "legacy-1",
          "name": "Legacy Habit"
        }
        """.data(using: .utf8)!

        let decodedLegacy = try JSONDecoder().decode(Habit.self, from: minimalJSON)
        XCTAssertEqual(decodedLegacy.id, "legacy-1")
        XCTAssertEqual(decodedLegacy.frequencyType, .daily)
        XCTAssertEqual(decodedLegacy.scheduledDays, [1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(decodedLegacy.goalDays, 0)

        let log = HabitLog(habitId: "legacy-1", date: "2026-12-20", value: 1, isStarred: true, note: "Test")
        let snapshot = LocalStoreSnapshot(
            habits: [decodedLegacy],
            logs: [log],
            settings: AppSettings(theme: .oled, accentColorHex: "#06B6D4"),
            lastSyncedAt: Date()
        )
        let data = try JSONEncoder().encode(snapshot)
        let roundTripped = try JSONDecoder().decode(LocalStoreSnapshot.self, from: data)
        XCTAssertEqual(roundTripped.habits.count, 1)
        XCTAssertEqual(roundTripped.logs.first?.isStarred, true)
        XCTAssertEqual(roundTripped.settings.theme, .oled)
    }
}
