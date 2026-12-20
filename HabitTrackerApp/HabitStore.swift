import Foundation
import LocalAuthentication
import SwiftUI
import UserNotifications
#if canImport(WidgetKit)
import WidgetKit
#endif

enum PendingOperation: Codable, Identifiable {
    case upsertHabit(id: UUID, habit: Habit)
    case reorderHabits(id: UUID, orderedIds: [String])
    case archiveHabit(id: UUID, habitId: String, isArchived: Bool)
    case deleteHabit(id: UUID, habitId: String)
    case upsertLog(id: UUID, log: HabitLog)
    case batchUpsertLogs(id: UUID, logs: [HabitLog])
    case updateSettings(id: UUID, settings: AppSettings)

    var id: UUID {
        switch self {
        case .upsertHabit(let id, _),
             .reorderHabits(let id, _),
             .archiveHabit(let id, _, _),
             .deleteHabit(let id, _),
             .upsertLog(let id, _),
             .batchUpsertLogs(let id, _),
             .updateSettings(let id, _):
            return id
        }
    }
}

struct UndoCheckInBanner: Equatable {
    let habitId: String
    let habitName: String
    let date: String
    let previousLog: HabitLog?
}

struct WeekdayStat: Identifiable {
    let id: Int // 1 = Sun ... 7 = Sat
    let label: String
    let rate: Double // 0...100
    let successes: Int
}

struct HabitCorrelation: Identifiable {
    let id = UUID()
    let sourceName: String
    let targetName: String
    let liftPercent: Int
}

struct WeeklyDeltaSummary {
    let thisWeekPct: Int
    let lastWeekPct: Int
    let delta: Int
    let bestHabit: Habit?
    let needsAttention: Habit?
}

struct DailyVolumePoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
}

struct WrappedSummary {
    let periodLabel: String
    let totalCheckIns: Int
    let longestStreak: Int
    let topCategory: String
    let totalQuitSavings: Double
    let activeDays: Int
}

enum AppQuickAction: String {
    case newHabit = "com.personal.bithabit.newhabit"
    case insights = "com.personal.bithabit.insights"
    case logToday = "com.personal.bithabit.logtoday"
}

@MainActor
final class HabitStore: ObservableObject {
    static let shared = HabitStore()
    @Published var habits: [Habit] = []
    @Published var logs: [HabitLog] = []
    @Published var settings: AppSettings = AppSettings()
    @Published var apiConfig: APIConfig

    @Published var isSyncing: Bool = false
    @Published var pendingOps: [PendingOperation] = []
    @Published var lastError: String?
    @Published var lastSyncedAt: Date?
    @Published var undoBanner: UndoCheckInBanner?
    @Published var isUnlocked: Bool = true
    @Published var pendingQuickAction: AppQuickAction?
    @Published var openDailyReviewRequested: Bool = false
    @Published var deepLinkHabitId: String?

    private let cacheURL: URL
    private let queueURL: URL
    private let configKey = "habit_tracker_api_config_v1"
    private var undoDismissTask: Task<Void, Never>?

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.cacheURL = docs.appendingPathComponent("habit_cache_v1.json")
        self.queueURL = docs.appendingPathComponent("pending_ops_v1.json")

        if let data = UserDefaults.standard.data(forKey: configKey),
           let savedConfig = try? JSONDecoder().decode(APIConfig.self, from: data) {
            self.apiConfig = savedConfig
        } else {
            self.apiConfig = APIConfig(scriptURL: "", apiToken: "")
        }

        loadCache()
        loadQueue()
        if settings.privacyLockEnabled {
            isUnlocked = false
        }
    }

    var activeHabits: [Habit] {
        habits.filter { !$0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
    }

    var archivedHabits: [Habit] {
        habits.filter { $0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
    }

    var todayProgress: (done: Int, total: Int) {
        progress(for: Date())
    }

    func progress(for date: Date) -> (done: Int, total: Int) {
        let key = DateHelper.string(from: date)
        let scheduled = activeHabits.filter { $0.isScheduled(on: date) }
        let targetList = scheduled.isEmpty ? activeHabits : scheduled
        let doneCount = targetList.filter { habit in
            let l = log(habitId: habit.id, date: key)
            return habit.evaluate(log: l).isSuccess
        }.count
        return (doneCount, targetList.count)
    }

    func logsMap(for habitId: String) -> [String: HabitLog] {
        var map: [String: HabitLog] = [:]
        for log in logs where log.habitId == habitId {
            map[log.date] = log
        }
        return map
    }

    func log(habitId: String, date: String) -> HabitLog? {
        logs.first { $0.habitId == habitId && $0.date == date }
    }

    // MARK: - Streak & Analytics Engine

    func streakLabel(for habit: Habit) -> String {
        StreakCalculator.streakLabel(for: habit, logsByDate: logsMap(for: habit.id))
    }

    func currentStreak(for habit: Habit) -> Int {
        StreakCalculator.currentStreak(for: habit, logsByDate: logsMap(for: habit.id))
    }

    func longestStreak(for habit: Habit) -> Int {
        let map = logsMap(for: habit.id)
        let cal = Calendar.current
        let sortedDates = map.keys.compactMap { DateHelper.date(from: $0) }.sorted()
        guard let firstDate = sortedDates.first else { return 0 }

        var cursor = cal.startOfDay(for: firstDate)
        let today = cal.startOfDay(for: Date())
        var best = 0
        var current = 0

        while cursor <= today {
            let key = DateHelper.string(from: cursor)
            let eval = habit.evaluate(log: map[key])
            if eval.isSuccess {
                current += 1
                best = max(best, current)
            } else if eval.isRest || !habit.isScheduled(on: cursor) {
                // Preserve current streak
            } else {
                current = 0
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return best
    }

    func completionRate(for habit: Habit, days: Int?) -> Double {
        let map = logsMap(for: habit.id)
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())

        let dates: [Date]
        if let days {
            dates = DateHelper.daysBack(days, from: today)
        } else {
            let created = ISO8601DateFormatter().date(from: habit.createdAt) ?? today
            let earliestLog = map.keys.compactMap { DateHelper.date(from: $0) }.min()
            let start = cal.startOfDay(for: min(created, earliestLog ?? today))
            let totalDays = max(1, (cal.dateComponents([.day], from: start, to: today).day ?? 0) + 1)
            dates = DateHelper.daysBack(min(totalDays, 3650), from: today)
        }

        var eligible = 0
        var successes = 0
        for d in dates {
            let log = map[DateHelper.string(from: d)]
            let eval = habit.evaluate(log: log)
            if eval.isRest || !habit.isScheduled(on: d) { continue }
            eligible += 1
            if eval.isSuccess { successes += 1 }
        }
        guard eligible > 0 else { return 0 }
        return (Double(successes) / Double(eligible)) * 100.0
    }

    func totalVolume(for habit: Habit) -> Double {
        logs.filter { $0.habitId == habit.id && !$0.isRestDay && $0.value > 0 }
            .reduce(0) { $0 + $1.value }
    }

    func completedDaysCount(for habit: Habit) -> Int {
        logs.filter { $0.habitId == habit.id && habit.evaluate(log: $0).isSuccess }.count
    }

    func weekdayBreakdown(for habit: Habit) -> [WeekdayStat] {
        let labels = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let map = logsMap(for: habit.id)
        let cal = Calendar.current
        let dates = DateHelper.daysBack(90)

        return (1...7).map { wd in
            var eligible = 0
            var successes = 0
            for d in dates where cal.component(.weekday, from: d) == wd {
                let eval = habit.evaluate(log: map[DateHelper.string(from: d)])
                if eval.isRest || !habit.isScheduled(on: d) { continue }
                eligible += 1
                if eval.isSuccess { successes += 1 }
            }
            let rate = eligible > 0 ? (Double(successes) / Double(eligible)) * 100.0 : 0
            return WeekdayStat(id: wd, label: labels[wd - 1], rate: rate, successes: successes)
        }
    }

    func habitCorrelations() -> [HabitCorrelation] {
        let active = activeHabits
        guard active.count >= 2 else { return [] }
        let dates = DateHelper.daysBack(60)
        var results: [HabitCorrelation] = []

        for i in 0..<active.count {
            for j in 0..<active.count where i != j {
                let src = active[i]
                let tgt = active[j]
                let srcMap = logsMap(for: src.id)
                let tgtMap = logsMap(for: tgt.id)

                var whenSrcDoneTotal = 0, whenSrcDoneHit = 0
                var whenSrcMissTotal = 0, whenSrcMissHit = 0

                for d in dates {
                    let key = DateHelper.string(from: d)
                    let srcDone = src.evaluate(log: srcMap[key]).isSuccess
                    let tgtDone = tgt.evaluate(log: tgtMap[key]).isSuccess
                    if srcDone {
                        whenSrcDoneTotal += 1
                        if tgtDone { whenSrcDoneHit += 1 }
                    } else {
                        whenSrcMissTotal += 1
                        if tgtDone { whenSrcMissHit += 1 }
                    }
                }

                guard whenSrcDoneTotal >= 5, whenSrcMissTotal >= 5 else { continue }
                let rateWith = Double(whenSrcDoneHit) / Double(whenSrcDoneTotal)
                let rateWithout = Double(whenSrcMissHit) / Double(whenSrcMissTotal)
                let lift = Int(((rateWith - rateWithout) * 100.0).rounded())
                if lift >= 20 {
                    results.append(HabitCorrelation(sourceName: src.name, targetName: tgt.name, liftPercent: lift))
                }
            }
        }
        return Array(results.sorted { $0.liftPercent > $1.liftPercent }.prefix(3))
    }

    func dailyVolumeSeries(for habit: Habit, days: Int = 30) -> [DailyVolumePoint] {
        let map = logsMap(for: habit.id)
        return DateHelper.daysBack(days).map { d in
            let val = max(0, map[DateHelper.string(from: d)]?.value ?? 0)
            return DailyVolumePoint(date: d, value: val)
        }
    }

    func weeklyDeltaStats() -> WeeklyDeltaSummary {
        let active = activeHabits
        guard !active.isEmpty else {
            return WeeklyDeltaSummary(thisWeekPct: 0, lastWeekPct: 0, delta: 0, bestHabit: nil, needsAttention: nil)
        }

        let last14 = DateHelper.daysBack(14)
        let prev7 = Array(last14.prefix(7))
        let curr7 = Array(last14.suffix(7))

        func avgRate(over dates: [Date]) -> Int {
            var eligible = 0, hits = 0
            for d in dates {
                let key = DateHelper.string(from: d)
                for h in active {
                    let eval = h.evaluate(log: log(habitId: h.id, date: key))
                    if eval.isRest || !h.isScheduled(on: d) { continue }
                    eligible += 1
                    if eval.isSuccess { hits += 1 }
                }
            }
            return eligible > 0 ? Int(((Double(hits) / Double(eligible)) * 100.0).rounded()) : 0
        }

        let thisWeek = avgRate(over: curr7)
        let lastWeek = avgRate(over: prev7)

        let sortedByRate = active.sorted { completionRate(for: $0, days: 7) > completionRate(for: $1, days: 7) }
        let best = sortedByRate.first
        let worst = sortedByRate.count > 1 ? sortedByRate.last : nil

        return WeeklyDeltaSummary(
            thisWeekPct: thisWeek,
            lastWeekPct: lastWeek,
            delta: thisWeek - lastWeek,
            bestHabit: best,
            needsAttention: worst
        )
    }

    func sortedActiveHabits(mode: HabitSortMode, dateString: String) -> [Habit] {
        let base = activeHabits
        let ordered: [Habit]
        switch mode {
        case .manual:
            ordered = base
        case .incompleteFirst:
            ordered = base.sorted { a, b in
                let aDone = a.evaluate(log: log(habitId: a.id, date: dateString)).isSuccess
                let bDone = b.evaluate(log: log(habitId: b.id, date: dateString)).isSuccess
                if aDone != bDone { return !aDone }
                return a.sortOrder < b.sortOrder
            }
        case .highestStreak:
            ordered = base.sorted { currentStreak(for: $0) > currentStreak(for: $1) }
        case .category:
            ordered = base.sorted {
                if $0.category != $1.category { return $0.category < $1.category }
                return $0.sortOrder < $1.sortOrder
            }
        }
        // Always keep pinned habits at the top while preserving sort order within groups
        return ordered.filter(\.isPinned) + ordered.filter { !$0.isPinned }
    }

    func togglePinned(_ habit: Habit) {
        guard var target = habits.first(where: { $0.id == habit.id }) else { return }
        target.isPinned.toggle()
        saveHabit(target)
    }

    func duplicateHabit(_ habit: Habit) {
        var copy = habit
        copy.id = UUID().uuidString
        copy.name = "\(habit.name) Copy"
        copy.isArchived = false
        copy.isPinned = false
        copy.sortOrder = (habits.map(\.sortOrder).max() ?? -1) + 1
        copy.createdAt = ISO8601DateFormatter().string(from: Date())
        saveHabit(copy)
    }

    func pauseHabit(_ habit: Habit, days: Int) {
        guard var target = habits.first(where: { $0.id == habit.id }) else { return }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        guard let until = cal.date(byAdding: .day, value: max(0, days - 1), to: today) else { return }
        target.pausedUntil = DateHelper.string(from: until)
        saveHabit(target)
    }

    func unpauseHabit(_ habit: Habit) {
        guard var target = habits.first(where: { $0.id == habit.id }) else { return }
        target.pausedUntil = ""
        saveHabit(target)
    }

    var isVacationActive: Bool {
        guard !settings.vacationModeUntil.isEmpty else { return false }
        return settings.vacationModeUntil >= DateHelper.todayString
    }

    func activateVacationMode(days: Int) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        guard let endDate = cal.date(byAdding: .day, value: max(0, days - 1), to: today) else { return }

        var copy = settings
        copy.vacationModeUntil = DateHelper.string(from: endDate)
        updateSettings(copy)

        var batch: [HabitLog] = []
        for offset in 0..<max(1, days) {
            if let d = cal.date(byAdding: .day, value: offset, to: today) {
                let dStr = DateHelper.string(from: d)
                for h in activeHabits {
                    let existing = log(habitId: h.id, date: dStr)
                    let updated = HabitLog(
                        habitId: h.id,
                        date: dStr,
                        value: 0,
                        isRestDay: true,
                        completedSteps: existing?.completedSteps ?? [],
                        note: existing?.note ?? "Vacation / Pause"
                    )
                    if let idx = logs.firstIndex(where: { $0.habitId == h.id && $0.date == dStr }) {
                        logs[idx] = updated
                    } else {
                        logs.append(updated)
                    }
                    batch.append(updated)
                }
            }
        }
        saveCache()
        if !batch.isEmpty {
            enqueueAndFlush(.batchUpsertLogs(id: UUID(), logs: batch))
        }
    }

    func endVacationMode() {
        var copy = settings
        copy.vacationModeUntil = ""
        updateSettings(copy)
    }

    func clearPendingQueue() {
        pendingOps.removeAll()
        saveQueue()
        lastError = nil
    }

    func wrappedSummary(days: Int) -> WrappedSummary {
        let dates = DateHelper.daysBack(days)
        let dateSet = Set(dates.map { DateHelper.string(from: $0) })
        let habitById = Dictionary(uniqueKeysWithValues: habits.map { ($0.id, $0) })

        var checkIns = 0
        var activeDaySet: Set<String> = []
        var categoryCounts: [String: Int] = [:]

        for l in logs where dateSet.contains(l.date) {
            guard let h = habitById[l.habitId] else { continue }
            if h.evaluate(log: l).isSuccess {
                checkIns += 1
                activeDaySet.insert(l.date)
                categoryCounts[h.category, default: 0] += 1
            }
        }

        let topCat = categoryCounts.max(by: { $0.value < $1.value })?.key ?? "None"
        let bestStreak = habits.map { max(currentStreak(for: $0), longestStreak(for: $0)) }.max() ?? 0
        let totalSavings = habits.compactMap {
            StreakCalculator.quitStats(for: $0, logsByDate: logsMap(for: $0.id))?.saved
        }.reduce(0, +)

        return WrappedSummary(
            periodLabel: days >= 365 ? "Yearly Wrapped" : "30-Day Wrapped",
            totalCheckIns: checkIns,
            longestStreak: bestStreak,
            topCategory: topCat,
            totalQuitSavings: totalSavings,
            activeDays: activeDaySet.count
        )
    }

    func dailyBreakdown(for date: Date) -> [(habit: Habit, eval: Habit.Evaluation, log: HabitLog?)] {
        let key = DateHelper.string(from: date)
        return activeHabits.map { h in
            let l = log(habitId: h.id, date: key)
            return (h, h.evaluate(log: l), l)
        }
    }

    func restoreFromJSONData(_ data: Data) throws {
        let snapshot = try JSONDecoder().decode(LocalStoreSnapshot.self, from: data)
        self.habits = snapshot.habits.sorted { $0.sortOrder < $1.sortOrder }
        self.logs = snapshot.logs
        self.settings = snapshot.settings
        saveCache()

        enqueueAndFlush(.updateSettings(id: UUID(), settings: snapshot.settings))
        for h in snapshot.habits {
            enqueueAndFlush(.upsertHabit(id: UUID(), habit: h))
        }
        if !snapshot.logs.isEmpty {
            enqueueAndFlush(.batchUpsertLogs(id: UUID(), logs: snapshot.logs))
        }
        Task { await rescheduleAllNotifications() }
    }

    func masterDailyRatio(on date: Date) -> Double {
        let active = activeHabits
        guard !active.isEmpty else { return 0 }
        let key = DateHelper.string(from: date)
        var eligible = 0
        var done = 0
        for h in active {
            let eval = h.evaluate(log: log(habitId: h.id, date: key))
            if eval.isRest || !h.isScheduled(on: date) { continue }
            eligible += 1
            if eval.isSuccess { done += 1 }
        }
        guard eligible > 0 else { return 0 }
        return Double(done) / Double(eligible)
    }

    func loadDemoHabits() {
        guard habits.isEmpty else { return }
        let presets = Array(HabitTemplate.presets.prefix(4))
        var demoLogs: [HabitLog] = []
        for (idx, tpl) in presets.enumerated() {
            let habit = Habit(
                name: tpl.name,
                description: tpl.description,
                icon: tpl.icon,
                colorHex: tpl.colorHex,
                mode: tpl.mode,
                trackingType: tpl.trackingType,
                unit: tpl.unit,
                dailyTarget: tpl.dailyTarget,
                category: tpl.category,
                sortOrder: idx,
                timeOfDay: tpl.timeOfDay,
                stackingCue: tpl.stackingCue
            )
            habits.append(habit)
            enqueueAndFlush(.upsertHabit(id: UUID(), habit: habit))

            for offset in 1...21 {
                if let d = Calendar.current.date(byAdding: .day, value: -offset, to: Date()),
                   (offset + idx) % 4 != 0 {
                    let log = HabitLog(
                        habitId: habit.id,
                        date: DateHelper.string(from: d),
                        value: habit.dailyTarget,
                        note: offset == 1 ? "Strong finish!" : ""
                    )
                    logs.append(log)
                    demoLogs.append(log)
                }
            }
        }
        saveCache()
        if !demoLogs.isEmpty {
            enqueueAndFlush(.batchUpsertLogs(id: UUID(), logs: demoLogs))
        }
    }

    // MARK: - Persistence & Offline Queue

    private func loadCache() {
        guard let data = try? Data(contentsOf: cacheURL),
              let snapshot = try? JSONDecoder().decode(LocalStoreSnapshot.self, from: data) else {
            return
        }
        self.habits = snapshot.habits
        self.logs = snapshot.logs
        self.settings = snapshot.settings
        self.lastSyncedAt = snapshot.lastSyncedAt
    }

    private func saveCache() {
        let snapshot = LocalStoreSnapshot(
            habits: habits,
            logs: logs,
            settings: settings,
            lastSyncedAt: lastSyncedAt
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: cacheURL, options: [.atomic])
        }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    private func loadQueue() {
        guard let data = try? Data(contentsOf: queueURL),
              let saved = try? JSONDecoder().decode([PendingOperation].self, from: data) else {
            return
        }
        self.pendingOps = saved
    }

    private func saveQueue() {
        if let data = try? JSONEncoder().encode(pendingOps) {
            try? data.write(to: queueURL, options: [.atomic])
        }
    }

    func saveAPIConfig(_ newConfig: APIConfig) {
        self.apiConfig = newConfig
        if let data = try? JSONEncoder().encode(newConfig) {
            UserDefaults.standard.set(data, forKey: configKey)
        }
    }

    func syncFromCloud() async {
        guard apiConfig.isValid else { return }
        isSyncing = true
        lastError = nil
        defer { isSyncing = false }

        // Flush pending offline operations BEFORE pulling cloud snapshot
        await flushQueue()
        guard pendingOps.isEmpty else { return }

        do {
            let payload = try await SheetsClient(config: apiConfig).bootstrap()
            self.habits = payload.habits.sorted { $0.sortOrder < $1.sortOrder }
            self.logs = payload.logs
            self.settings = payload.settings
            self.lastSyncedAt = Date()
            saveCache()
            await rescheduleAllNotifications()
        } catch {
            self.lastError = error.localizedDescription
        }
    }

    private func enqueueAndFlush(_ op: PendingOperation) {
        pendingOps.append(op)
        saveQueue()
        Task { await flushQueue() }
    }

    func flushQueue() async {
        guard apiConfig.isValid, !pendingOps.isEmpty else { return }
        let client = SheetsClient(config: apiConfig)

        while let next = pendingOps.first {
            do {
                switch next {
                case .upsertHabit(_, let habit):
                    try await client.upsertHabit(habit)
                case .reorderHabits(_, let orderedIds):
                    try await client.reorderHabits(orderedIds: orderedIds)
                case .archiveHabit(_, let habitId, let isArchived):
                    try await client.archiveHabit(habitId: habitId, isArchived: isArchived)
                case .deleteHabit(_, let habitId):
                    try await client.deleteHabit(habitId: habitId)
                case .upsertLog(_, let log):
                    try await client.upsertLog(log)
                case .batchUpsertLogs(_, let batch):
                    try await client.batchUpsertLogs(batch)
                case .updateSettings(_, let settings):
                    try await client.updateSettings(settings)
                }
                pendingOps.removeFirst()
                saveQueue()
                lastSyncedAt = Date()
                lastError = nil
            } catch {
                lastError = "Offline/Sync queued (\(pendingOps.count)): \(error.localizedDescription)"
                break
            }
        }
    }

    // MARK: - Habit CRUD

    func saveHabit(_ habit: Habit) {
        var updated = habit
        if let idx = habits.firstIndex(where: { $0.id == updated.id }) {
            habits[idx] = updated
        } else {
            updated.sortOrder = (habits.map(\.sortOrder).max() ?? -1) + 1
            habits.append(updated)
        }
        saveCache()

        Task { await scheduleNotification(for: updated) }
        enqueueAndFlush(.upsertHabit(id: UUID(), habit: updated))
    }

    func reorderActiveHabits(from source: IndexSet, to destination: Int) {
        var active = activeHabits
        active.move(fromOffsets: source, toOffset: destination)
        for (index, item) in active.enumerated() {
            if let idx = habits.firstIndex(where: { $0.id == item.id }) {
                habits[idx].sortOrder = index
            }
        }
        let orderedIds = active.map(\.id)
        saveCache()
        enqueueAndFlush(.reorderHabits(id: UUID(), orderedIds: orderedIds))
    }

    func setArchived(_ habit: Habit, archived: Bool) {
        guard let idx = habits.firstIndex(where: { $0.id == habit.id }) else { return }
        habits[idx].isArchived = archived
        saveCache()

        if archived {
            removeNotifications(for: habit.id)
        } else {
            Task { await scheduleNotification(for: habits[idx]) }
        }
        enqueueAndFlush(.archiveHabit(id: UUID(), habitId: habit.id, isArchived: archived))
    }

    func deleteHabit(_ habit: Habit) {
        habits.removeAll { $0.id == habit.id }
        logs.removeAll { $0.habitId == habit.id }
        saveCache()
        removeNotifications(for: habit.id)
        enqueueAndFlush(.deleteHabit(id: UUID(), habitId: habit.id))
    }

    // MARK: - Logging, Rest Days, Notes & Undo

    func quickCheckIn(habit: Habit, date: String = DateHelper.todayString) {
        let existing = log(habitId: habit.id, date: date)
        let currentVal = existing?.value ?? 0
        let nextVal: Double

        switch habit.mode {
        case .build:
            if habit.trackingType == .yesNo && habit.effectiveTarget <= 1 {
                nextVal = currentVal >= 1 ? 0 : 1
            } else {
                nextVal = currentVal + 1
            }
        case .quit:
            if habit.trackingType == .yesNo {
                if existing == nil || existing?.isRestDay == true || currentVal == 0 {
                    nextVal = 1
                } else if currentVal >= 1 {
                    nextVal = -1
                } else {
                    nextVal = 0
                }
            } else {
                nextVal = currentVal + 1
            }
        }

        showUndoBanner(habit: habit, date: date, previousLog: existing)
        upsertLog(
            habitId: habit.id,
            date: date,
            value: nextVal,
            isRestDay: false,
            completedSteps: existing?.completedSteps ?? [],
            isStarred: existing?.isStarred ?? false,
            note: existing?.note ?? ""
        )
    }

    func incrementCountHabit(habit: Habit, delta: Double = 1, date: String = DateHelper.todayString) {
        let existing = log(habitId: habit.id, date: date)
        let nextVal = max(0, (existing?.value ?? 0) + delta)
        showUndoBanner(habit: habit, date: date, previousLog: existing)
        upsertLog(
            habitId: habit.id,
            date: date,
            value: nextVal,
            isRestDay: false,
            completedSteps: existing?.completedSteps ?? [],
            isStarred: existing?.isStarred ?? false,
            note: existing?.note ?? ""
        )
    }

    func toggleRestDay(habit: Habit, date: String = DateHelper.todayString) {
        let existing = log(habitId: habit.id, date: date)
        let nextRest = !(existing?.isRestDay ?? false)
        showUndoBanner(habit: habit, date: date, previousLog: existing)
        upsertLog(
            habitId: habit.id,
            date: date,
            value: nextRest ? 0 : (existing?.value ?? 0),
            isRestDay: nextRest,
            completedSteps: existing?.completedSteps ?? [],
            isStarred: existing?.isStarred ?? false,
            note: existing?.note ?? ""
        )
    }

    func resetDay(habit: Habit, date: String = DateHelper.todayString) {
        let existing = log(habitId: habit.id, date: date)
        showUndoBanner(habit: habit, date: date, previousLog: existing)
        upsertLog(
            habitId: habit.id,
            date: date,
            value: 0,
            isRestDay: false,
            completedSteps: [],
            isStarred: existing?.isStarred ?? false,
            note: existing?.note ?? ""
        )
    }

    func upsertLog(
        habitId: String,
        date: String,
        value: Double,
        isRestDay: Bool = false,
        completedSteps: [String] = [],
        isStarred: Bool = false,
        note: String
    ) {
        let updated = HabitLog(
            habitId: habitId,
            date: date,
            value: value,
            isRestDay: isRestDay,
            completedSteps: completedSteps,
            isStarred: isStarred,
            note: note
        )
        if let idx = logs.firstIndex(where: { $0.habitId == habitId && $0.date == date }) {
            logs[idx] = updated
        } else {
            logs.append(updated)
        }
        saveCache()
        enqueueAndFlush(.upsertLog(id: UUID(), log: updated))

        if date == DateHelper.todayString, let habit = habits.first(where: { $0.id == habitId }) {
            Task {
                await scheduleNotification(for: habit)
                await scheduleDailyCheckinReminder()
            }
        }
    }

    private func showUndoBanner(habit: Habit, date: String, previousLog: HabitLog?) {
        undoDismissTask?.cancel()
        withAnimation(.spring(response: 0.3)) {
            undoBanner = UndoCheckInBanner(
                habitId: habit.id,
                habitName: habit.name,
                date: date,
                previousLog: previousLog
            )
        }
        undoDismissTask = Task {
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            if !Task.isCancelled {
                withAnimation { undoBanner = nil }
            }
        }
    }

    func performUndo() {
        guard let banner = undoBanner else { return }
        undoDismissTask?.cancel()
        withAnimation { undoBanner = nil }

        if let prev = banner.previousLog {
            upsertLog(
                habitId: prev.habitId,
                date: prev.date,
                value: prev.value,
                isRestDay: prev.isRestDay,
                completedSteps: prev.completedSteps,
                isStarred: prev.isStarred,
                note: prev.note
            )
        } else {
            upsertLog(habitId: banner.habitId, date: banner.date, value: 0, isRestDay: false, completedSteps: [], note: "")
        }
    }

    // MARK: - Settings & Categories

    func updateSettings(_ newSettings: AppSettings) {
        self.settings = newSettings
        saveCache()
        Task { await scheduleDailyCheckinReminder() }
        enqueueAndFlush(.updateSettings(id: UUID(), settings: newSettings))
    }

    func addCategory(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !settings.categories.contains(trimmed) else { return }
        var copy = settings
        copy.categories.append(trimmed)
        updateSettings(copy)
    }

    func removeCategory(_ name: String) {
        var copy = settings
        copy.categories.removeAll { $0 == name }
        if copy.categories.isEmpty { copy.categories = ["General"] }
        updateSettings(copy)
    }

    // MARK: - Export & Privacy Lock

    func exportJSONFileURL() -> URL? {
        let snapshot = LocalStoreSnapshot(habits: habits, logs: logs, settings: settings, lastSyncedAt: lastSyncedAt)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(snapshot) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("BitHabit-Backup-\(DateHelper.todayString).json")
        try? data.write(to: url, options: [.atomic])
        return url
    }

    func exportCSVFileURL() -> URL? {
        var lines = ["habit_name,category,mode,date,value,is_rest_day,note"]
        let habitById = Dictionary(uniqueKeysWithValues: habits.map { ($0.id, $0) })
        for log in logs.sorted(by: { $0.date > $1.date }) {
            let h = habitById[log.habitId]
            let cols = [
                csvEscape(h?.name ?? log.habitId),
                csvEscape(h?.category ?? ""),
                csvEscape(h?.mode.rawValue ?? ""),
                csvEscape(log.date),
                String(log.value),
                String(log.isRestDay),
                csvEscape(log.note)
            ]
            lines.append(cols.joined(separator: ","))
        }
        let csv = lines.joined(separator: "\n")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("BitHabit-Logs-\(DateHelper.todayString).csv")
        try? csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func csvEscape(_ text: String) -> String {
        let escaped = text.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }

    func lockIfNeeded() {
        if settings.privacyLockEnabled {
            isUnlocked = false
        }
    }

    func authenticate() async {
        guard settings.privacyLockEnabled else {
            isUnlocked = true
            return
        }
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            do {
                let success = try await context.evaluatePolicy(
                    .deviceOwnerAuthentication,
                    localizedReason: "Unlock BitHabit to view your habits and notes."
                )
                isUnlocked = success
            } catch {
                isUnlocked = false
            }
        } else {
            isUnlocked = true
        }
    }

    // MARK: - Local Notifications

    func requestNotificationPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func rescheduleAllNotifications() async {
        for habit in activeHabits {
            await scheduleNotification(for: habit)
        }
        await scheduleDailyCheckinReminder()
    }

    func scheduleNotification(for habit: Habit) async {
        removeNotifications(for: habit.id)
        guard habit.reminderEnabled, !habit.isArchived else { return }
        let granted = await requestNotificationPermission()
        guard granted else { return }

        let (hour, minute) = DateHelper.timeComponents(from: habit.reminderTime)
        let center = UNUserNotificationCenter.current()
        let allowedDays = Set(habit.reminderDays.isEmpty ? [1, 2, 3, 4, 5, 6, 7] : habit.reminderDays)
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let todayEval = habit.evaluate(log: log(habitId: habit.id, date: DateHelper.todayString))

        for offset in 0..<7 {
            guard let targetDay = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            let weekday = cal.component(.weekday, from: targetDay)
            guard allowedDays.contains(weekday) else { continue }
            if offset == 0 && (todayEval.isSuccess || todayEval.isRest) { continue }

            var comps = cal.dateComponents([.year, .month, .day], from: targetDay)
            comps.hour = hour
            comps.minute = minute

            if let fireDate = cal.date(from: comps), fireDate <= Date() { continue }

            let content = UNMutableNotificationContent()
            content.title = habit.name
            content.body = habit.description.isEmpty ? "Time for your habit check-in!" : habit.description
            content.sound = .default
            content.categoryIdentifier = NotificationID.habitReminderCategory
            content.userInfo = ["habitId": habit.id, "habitName": habit.name]

            let dateKey = DateHelper.string(from: targetDay)
            let id = "habit_\(habit.id)_\(dateKey)"
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let req = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
            try? await center.add(req)
        }
    }

    func removeNotifications(for habitId: String) {
        var ids = (1...7).map { "habit_\(habitId)_\($0)" }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        for offset in -2..<8 {
            if let d = cal.date(byAdding: .day, value: offset, to: today) {
                ids.append("habit_\(habitId)_\(DateHelper.string(from: d))")
            }
        }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    func scheduleDailyCheckinReminder() async {
        let center = UNUserNotificationCenter.current()
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var removeIds = ["daily_checkin_global"]
        for offset in -2..<8 {
            if let d = cal.date(byAdding: .day, value: offset, to: today) {
                removeIds.append("daily_checkin_\(DateHelper.string(from: d))")
            }
        }
        center.removePendingNotificationRequests(withIdentifiers: removeIds)

        guard settings.dailyCheckinEnabled else { return }
        let granted = await requestNotificationPermission()
        guard granted else { return }

        let (hour, minute) = DateHelper.timeComponents(from: settings.dailyCheckinTime)
        let todayProg = todayProgress
        let allDoneToday = todayProg.total > 0 && todayProg.done >= todayProg.total

        for offset in 0..<7 {
            if offset == 0 && allDoneToday { continue }
            guard let targetDay = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            var comps = cal.dateComponents([.year, .month, .day], from: targetDay)
            comps.hour = hour
            comps.minute = minute
            if let fireDate = cal.date(from: comps), fireDate <= Date() { continue }

            let content = UNMutableNotificationContent()
            content.title = "Daily Habit Check-In"
            content.body = "Tap to start your guided evening review."
            content.sound = .default
            content.userInfo = ["openDailyReview": true]

            let id = "daily_checkin_\(DateHelper.string(from: targetDay))"
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let req = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
            try? await center.add(req)
        }
    }
}
