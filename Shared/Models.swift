import Foundation
import SwiftUI
#if canImport(ActivityKit)
import ActivityKit
#endif

enum HabitMode: String, Codable, CaseIterable, Identifiable {
    case build
    case quit

    var id: String { rawValue }

    var label: String {
        switch self {
        case .build: return "Build Habit"
        case .quit: return "Quit Habit"
        }
    }
}

enum TrackingType: String, Codable, CaseIterable, Identifiable {
    case yesNo
    case count

    var id: String { rawValue }

    var label: String {
        switch self {
        case .yesNo: return "Yes / No (Repetitions)"
        case .count: return "Count / Amount"
        }
    }
}

enum FrequencyType: String, Codable, CaseIterable, Identifiable {
    case daily
    case weekly

    var id: String { rawValue }

    var label: String {
        switch self {
        case .daily: return "Daily / Specific Days"
        case .weekly: return "X Times / Week"
        }
    }
}

enum TimeOfDay: String, Codable, CaseIterable, Identifiable {
    case anytime
    case morning
    case afternoon
    case evening

    var id: String { rawValue }

    var label: String {
        switch self {
        case .anytime: return "Anytime"
        case .morning: return "Morning"
        case .afternoon: return "Afternoon"
        case .evening: return "Evening"
        }
    }

    var icon: String {
        switch self {
        case .anytime: return "clock"
        case .morning: return "sunrise.fill"
        case .afternoon: return "sun.max.fill"
        case .evening: return "moon.stars.fill"
        }
    }
}

enum AppTheme: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark
    case oled

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        case .oled: return "OLED"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark, .oled: return .dark
        }
    }

    var isOLED: Bool { self == .oled }
}

enum HabitSortMode: String, CaseIterable, Identifiable {
    case manual
    case incompleteFirst
    case highestStreak
    case category

    var id: String { rawValue }

    var label: String {
        switch self {
        case .manual: return "Manual Order"
        case .incompleteFirst: return "Incomplete First"
        case .highestStreak: return "Highest Streak"
        case .category: return "Category"
        }
    }
}

enum TileShape: String, Codable, CaseIterable, Identifiable {
    case rounded
    case circle

    var id: String { rawValue }

    var label: String {
        switch self {
        case .rounded: return "Squares"
        case .circle: return "Dots"
        }
    }
}

struct Habit: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var description: String
    var icon: String
    var colorHex: String
    var mode: HabitMode
    var trackingType: TrackingType
    var unit: String
    var dailyTarget: Double
    var category: String
    var sortOrder: Int
    var isArchived: Bool
    var isPinned: Bool
    var pausedUntil: String // "yyyy-MM-dd" optional
    var goalDays: Int // 0 = ongoing, >0 = challenge target days
    var reminderEnabled: Bool
    var reminderTime: String // "HH:mm"
    var reminderDays: [Int]  // 1 = Sun ... 7 = Sat
    var scheduledDays: [Int] // 1 = Sun ... 7 = Sat
    var frequencyType: FrequencyType
    var weeklyTarget: Int
    var costPerDay: Double
    var quitStartDate: String // "yyyy-MM-dd" optional
    var timeOfDay: TimeOfDay
    var stackingCue: String
    var checklistItems: [String]
    var createdAt: String

    init(
        id: String = UUID().uuidString,
        name: String,
        description: String = "",
        icon: String = "flame.fill",
        colorHex: String = "#22C55E",
        mode: HabitMode = .build,
        trackingType: TrackingType = .yesNo,
        unit: String = "",
        dailyTarget: Double = 1,
        category: String = "Health",
        sortOrder: Int = 0,
        isArchived: Bool = false,
        isPinned: Bool = false,
        pausedUntil: String = "",
        goalDays: Int = 0,
        reminderEnabled: Bool = false,
        reminderTime: String = "09:00",
        reminderDays: [Int] = [1, 2, 3, 4, 5, 6, 7],
        scheduledDays: [Int] = [1, 2, 3, 4, 5, 6, 7],
        frequencyType: FrequencyType = .daily,
        weeklyTarget: Int = 3,
        costPerDay: Double = 0,
        quitStartDate: String = "",
        timeOfDay: TimeOfDay = .anytime,
        stackingCue: String = "",
        checklistItems: [String] = [],
        createdAt: String = ISO8601DateFormatter().string(from: Date())
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.icon = icon
        self.colorHex = colorHex
        self.mode = mode
        self.trackingType = trackingType
        self.unit = unit
        self.dailyTarget = max(0, dailyTarget)
        self.category = category
        self.sortOrder = sortOrder
        self.isArchived = isArchived
        self.isPinned = isPinned
        self.pausedUntil = pausedUntil
        self.goalDays = max(0, goalDays)
        self.reminderEnabled = reminderEnabled
        self.reminderTime = reminderTime
        self.reminderDays = reminderDays
        self.scheduledDays = scheduledDays.isEmpty ? [1, 2, 3, 4, 5, 6, 7] : scheduledDays
        self.frequencyType = frequencyType
        self.weeklyTarget = min(7, max(1, weeklyTarget))
        self.costPerDay = max(0, costPerDay)
        self.quitStartDate = quitStartDate
        self.timeOfDay = timeOfDay
        self.stackingCue = stackingCue
        self.checklistItems = checklistItems
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        description = try c.decodeIfPresent(String.self, forKey: .description) ?? ""
        icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? "flame.fill"
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#22C55E"
        mode = try c.decodeIfPresent(HabitMode.self, forKey: .mode) ?? .build
        trackingType = try c.decodeIfPresent(TrackingType.self, forKey: .trackingType) ?? .yesNo
        unit = try c.decodeIfPresent(String.self, forKey: .unit) ?? ""
        dailyTarget = try c.decodeIfPresent(Double.self, forKey: .dailyTarget) ?? 1
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? "Health"
        sortOrder = try c.decodeIfPresent(Int.self, forKey: .sortOrder) ?? 0
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        pausedUntil = try c.decodeIfPresent(String.self, forKey: .pausedUntil) ?? ""
        goalDays = max(0, try c.decodeIfPresent(Int.self, forKey: .goalDays) ?? 0)
        reminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? false
        reminderTime = try c.decodeIfPresent(String.self, forKey: .reminderTime) ?? "09:00"
        reminderDays = try c.decodeIfPresent([Int].self, forKey: .reminderDays) ?? [1, 2, 3, 4, 5, 6, 7]
        let decodedScheduled = try c.decodeIfPresent([Int].self, forKey: .scheduledDays) ?? [1, 2, 3, 4, 5, 6, 7]
        scheduledDays = decodedScheduled.isEmpty ? [1, 2, 3, 4, 5, 6, 7] : decodedScheduled
        frequencyType = try c.decodeIfPresent(FrequencyType.self, forKey: .frequencyType) ?? .daily
        weeklyTarget = min(7, max(1, try c.decodeIfPresent(Int.self, forKey: .weeklyTarget) ?? 3))
        costPerDay = max(0, try c.decodeIfPresent(Double.self, forKey: .costPerDay) ?? 0)
        quitStartDate = try c.decodeIfPresent(String.self, forKey: .quitStartDate) ?? ""
        timeOfDay = try c.decodeIfPresent(TimeOfDay.self, forKey: .timeOfDay) ?? .anytime
        stackingCue = try c.decodeIfPresent(String.self, forKey: .stackingCue) ?? ""
        checklistItems = try c.decodeIfPresent([String].self, forKey: .checklistItems) ?? []
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt) ?? ISO8601DateFormatter().string(from: Date())
    }

    var color: Color {
        Color(hex: colorHex)
    }

    var effectiveTarget: Double {
        max(1, dailyTarget)
    }

    func isPaused(on date: Date = Date()) -> Bool {
        guard !pausedUntil.isEmpty else { return false }
        return DateHelper.string(from: date) <= pausedUntil
    }

    func isScheduled(on date: Date) -> Bool {
        if isPaused(on: date) { return false }
        if frequencyType == .weekly { return true }
        let weekday = Calendar.current.component(.weekday, from: date)
        return scheduledDays.isEmpty || scheduledDays.contains(weekday)
    }

    struct Evaluation {
        let ratio: Double
        let isSuccess: Bool
        let isSlip: Bool
        let isRest: Bool
    }

    func evaluate(log: HabitLog?) -> Evaluation {
        if let log, log.isRestDay {
            return Evaluation(ratio: 0, isSuccess: false, isSlip: false, isRest: true)
        }
        return evaluate(logValue: log?.value)
    }

    func evaluate(logValue: Double?) -> Evaluation {
        guard let val = logValue else {
            return Evaluation(ratio: 0, isSuccess: false, isSlip: false, isRest: false)
        }
        switch mode {
        case .build:
            if val <= 0 { return Evaluation(ratio: 0, isSuccess: false, isSlip: false, isRest: false) }
            let ratio = min(1.0, val / effectiveTarget)
            return Evaluation(ratio: ratio, isSuccess: val >= effectiveTarget, isSlip: false, isRest: false)
        case .quit:
            if trackingType == .yesNo {
                if val < 0 { return Evaluation(ratio: 1.0, isSuccess: false, isSlip: true, isRest: false) }
                if val >= 1 { return Evaluation(ratio: 1.0, isSuccess: true, isSlip: false, isRest: false) }
                return Evaluation(ratio: 0, isSuccess: false, isSlip: false, isRest: false)
            } else {
                if val <= dailyTarget {
                    return Evaluation(ratio: 1.0, isSuccess: true, isSlip: false, isRest: false)
                } else {
                    return Evaluation(ratio: 1.0, isSuccess: false, isSlip: true, isRest: false)
                }
            }
        }
    }
}

struct HabitLog: Identifiable, Codable, Hashable {
    var id: String
    var habitId: String
    var date: String // "yyyy-MM-dd"
    var value: Double
    var isRestDay: Bool
    var completedSteps: [String]
    var isStarred: Bool
    var note: String
    var updatedAt: String

    init(
        habitId: String,
        date: String,
        value: Double,
        isRestDay: Bool = false,
        completedSteps: [String] = [],
        isStarred: Bool = false,
        note: String = "",
        updatedAt: String = ISO8601DateFormatter().string(from: Date())
    ) {
        self.id = "\(habitId)_\(date)"
        self.habitId = habitId
        self.date = date
        self.value = value
        self.isRestDay = isRestDay
        self.completedSteps = completedSteps
        self.isStarred = isStarred
        self.note = note
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        habitId = try c.decode(String.self, forKey: .habitId)
        date = try c.decode(String.self, forKey: .date)
        value = try c.decodeIfPresent(Double.self, forKey: .value) ?? 0
        isRestDay = try c.decodeIfPresent(Bool.self, forKey: .isRestDay) ?? false
        completedSteps = try c.decodeIfPresent([String].self, forKey: .completedSteps) ?? []
        isStarred = try c.decodeIfPresent(Bool.self, forKey: .isStarred) ?? false
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt) ?? ISO8601DateFormatter().string(from: Date())
    }
}

struct AppSettings: Codable, Equatable {
    var theme: AppTheme = .system
    var accentColorHex: String = "#22C55E"
    var tileShape: TileShape = .rounded
    var gridWeeks: Int = 20
    var dailyCheckinEnabled: Bool = false
    var dailyCheckinTime: String = "21:00"
    var privacyLockEnabled: Bool = false
    var sheetURL: String = ""
    var vacationModeUntil: String = ""
    var categories: [String] = ["Health", "Fitness", "Study", "Mindfulness", "Productivity", "Quit"]

    init(
        theme: AppTheme = .system,
        accentColorHex: String = "#22C55E",
        tileShape: TileShape = .rounded,
        gridWeeks: Int = 20,
        dailyCheckinEnabled: Bool = false,
        dailyCheckinTime: String = "21:00",
        privacyLockEnabled: Bool = false,
        sheetURL: String = "",
        vacationModeUntil: String = "",
        categories: [String] = ["Health", "Fitness", "Study", "Mindfulness", "Productivity", "Quit"]
    ) {
        self.theme = theme
        self.accentColorHex = accentColorHex
        self.tileShape = tileShape
        self.gridWeeks = gridWeeks
        self.dailyCheckinEnabled = dailyCheckinEnabled
        self.dailyCheckinTime = dailyCheckinTime
        self.privacyLockEnabled = privacyLockEnabled
        self.sheetURL = sheetURL
        self.vacationModeUntil = vacationModeUntil
        self.categories = categories
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = try c.decodeIfPresent(AppTheme.self, forKey: .theme) ?? .system
        accentColorHex = try c.decodeIfPresent(String.self, forKey: .accentColorHex) ?? "#22C55E"
        tileShape = try c.decodeIfPresent(TileShape.self, forKey: .tileShape) ?? .rounded
        gridWeeks = try c.decodeIfPresent(Int.self, forKey: .gridWeeks) ?? 20
        dailyCheckinEnabled = try c.decodeIfPresent(Bool.self, forKey: .dailyCheckinEnabled) ?? false
        dailyCheckinTime = try c.decodeIfPresent(String.self, forKey: .dailyCheckinTime) ?? "21:00"
        privacyLockEnabled = try c.decodeIfPresent(Bool.self, forKey: .privacyLockEnabled) ?? false
        sheetURL = try c.decodeIfPresent(String.self, forKey: .sheetURL) ?? ""
        vacationModeUntil = try c.decodeIfPresent(String.self, forKey: .vacationModeUntil) ?? ""
        categories = try c.decodeIfPresent([String].self, forKey: .categories) ?? ["Health", "Fitness", "Study", "Mindfulness", "Productivity", "Quit"]
    }
}

struct BootstrapPayload: Codable {
    var habits: [Habit]
    var logs: [HabitLog]
    var settings: AppSettings
}

struct LocalStoreSnapshot: Codable {
    var habits: [Habit]
    var logs: [HabitLog]
    var settings: AppSettings
    var lastSyncedAt: Date?
}

struct HabitTemplate: Identifiable {
    let id = UUID()
    let name: String
    let description: String
    let icon: String
    let colorHex: String
    let mode: HabitMode
    let trackingType: TrackingType
    let unit: String
    let dailyTarget: Double
    let category: String
    let timeOfDay: TimeOfDay
    let stackingCue: String

    static let presets: [HabitTemplate] = [
        HabitTemplate(name: "Drink Water", description: "Stay hydrated", icon: "drop.fill", colorHex: "#06B6D4", mode: .build, trackingType: .count, unit: "glasses", dailyTarget: 8, category: "Health", timeOfDay: .morning, stackingCue: "After waking up"),
        HabitTemplate(name: "Read", description: "Daily reading habit", icon: "book.fill", colorHex: "#6366F1", mode: .build, trackingType: .count, unit: "pages", dailyTarget: 20, category: "Study", timeOfDay: .evening, stackingCue: "Before going to sleep"),
        HabitTemplate(name: "Run / Walk", description: "Move your body", icon: "figure.run", colorHex: "#22C55E", mode: .build, trackingType: .count, unit: "km", dailyTarget: 5, category: "Fitness", timeOfDay: .morning, stackingCue: "After putting on sneakers"),
        HabitTemplate(name: "Meditate", description: "Mindful breathing", icon: "brain.head.profile", colorHex: "#8B5CF6", mode: .build, trackingType: .count, unit: "minutes", dailyTarget: 10, category: "Mindfulness", timeOfDay: .morning, stackingCue: "After morning coffee"),
        HabitTemplate(name: "No Sugar", description: "Avoid added sugar", icon: "nosign", colorHex: "#F97316", mode: .quit, trackingType: .yesNo, unit: "", dailyTarget: 1, category: "Quit", timeOfDay: .anytime, stackingCue: "Swap sweets for fruit")
    ]
}

#if canImport(ActivityKit)
struct BitHabitFocusAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var endDate: Date
        var isPaused: Bool
        var elapsedSeconds: Int
    }

    var habitName: String
    var habitIcon: String
    var colorHex: String
}
#endif

enum StreakCalculator {
    static func currentStreak(for habit: Habit, logsByDate: [String: HabitLog]) -> Int {
        if habit.frequencyType == .weekly {
            return currentWeeklyStreak(for: habit, logsByDate: logsByDate)
        }
        return currentDailyStreak(for: habit, logsByDate: logsByDate)
    }

    static func streakLabel(for habit: Habit, logsByDate: [String: HabitLog]) -> String {
        let val = currentStreak(for: habit, logsByDate: logsByDate)
        return habit.frequencyType == .weekly ? "\(val)w" : "\(val)d"
    }

    private static func currentDailyStreak(for habit: Habit, logsByDate: [String: HabitLog]) -> Int {
        let cal = Calendar.current
        var streak = 0
        var day = cal.startOfDay(for: Date())

        let todayKey = DateHelper.string(from: day)
        let todayEval = habit.evaluate(log: logsByDate[todayKey])
        if !todayEval.isSuccess {
            guard let yesterday = cal.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = yesterday
        }

        for _ in 0..<1825 {
            let key = DateHelper.string(from: day)
            let eval = habit.evaluate(log: logsByDate[key])
            if eval.isSuccess {
                streak += 1
            } else if eval.isRest || !habit.isScheduled(on: day) {
                // Preserve streak
            } else {
                break
            }
            guard let prev = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return streak
    }

    private static func currentWeeklyStreak(for habit: Habit, logsByDate: [String: HabitLog]) -> Int {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        guard var weekStart = cal.date(from: cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: today)) else {
            return 0
        }

        let thisWeekSuccesses = weekSuccesses(for: habit, weekStart: weekStart, logsByDate: logsByDate, cal: cal)
        var streak = 0

        if thisWeekSuccesses >= habit.weeklyTarget {
            streak += 1
        }

        guard let prev = cal.date(byAdding: .weekOfYear, value: -1, to: weekStart) else { return streak }
        weekStart = prev

        for _ in 0..<260 {
            let hits = weekSuccesses(for: habit, weekStart: weekStart, logsByDate: logsByDate, cal: cal)
            if hits >= habit.weeklyTarget {
                streak += 1
                guard let earlier = cal.date(byAdding: .weekOfYear, value: -1, to: weekStart) else { break }
                weekStart = earlier
            } else {
                break
            }
        }
        return streak
    }

    static func weekSuccesses(for habit: Habit, weekStart: Date, logsByDate: [String: HabitLog], cal: Calendar = .current) -> Int {
        var hits = 0
        for offset in 0..<7 {
            if let d = cal.date(byAdding: .day, value: offset, to: weekStart) {
                if habit.evaluate(log: logsByDate[DateHelper.string(from: d)]).isSuccess {
                    hits += 1
                }
            }
        }
        return hits
    }

    static func achievedMilestones(for streak: Int) -> [Int] {
        [7, 21, 30, 100, 365].filter { streak >= $0 }
    }

    static func quitStats(for habit: Habit, logsByDate: [String: HabitLog]) -> (days: Int, hours: Int, saved: Double)? {
        guard habit.mode == .quit else { return nil }
        let cal = Calendar.current
        let now = Date()

        // Find last slip date if any
        let lastSlipDate = logsByDate.values
            .filter { habit.evaluate(log: $0).isSlip }
            .compactMap { DateHelper.date(from: $0.date) }
            .max()

        let start: Date
        if let lastSlipDate {
            start = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: lastSlipDate)) ?? now
        } else if !habit.quitStartDate.isEmpty, let explicit = DateHelper.date(from: habit.quitStartDate) {
            start = cal.startOfDay(for: explicit)
        } else {
            let cleanDays = currentDailyStreak(for: habit, logsByDate: logsByDate)
            let secs = TimeInterval(cleanDays * 86400)
            let hours = (cleanDays * 24) % 24
            return (cleanDays, hours, Double(cleanDays) * habit.costPerDay)
        }

        let interval = max(0, now.timeIntervalSince(start))
        let totalHours = Int(interval / 3600)
        let days = totalHours / 24
        let remHours = totalHours % 24
        let saved = Double(days) * habit.costPerDay
        return (days, remHours, saved)
    }
}

enum DateHelper {
    private static let formatter: DateFormatter = {
        let df = DateFormatter()
        df.calendar = Calendar(identifier: .gregorian)
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()

    private static let displayFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .none
        return df
    }()

    private static let monthShortFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "MMM"
        return df
    }()

    static func string(from date: Date) -> String {
        formatter.string(from: date)
    }

    static func date(from string: String) -> Date? {
        formatter.date(from: string)
    }

    static func displayString(from dateString: String) -> String {
        guard let date = date(from: dateString) else { return dateString }
        return displayFormatter.string(from: date)
    }

    static func shortMonth(from date: Date) -> String {
        monthShortFormatter.string(from: date)
    }

    static var todayString: String {
        string(from: Date())
    }

    static func daysBack(_ count: Int, from endDate: Date = Date()) -> [Date] {
        let cal = Calendar.current
        let startOfEnd = cal.startOfDay(for: endDate)
        return (0..<count).reversed().compactMap { offset in
            cal.date(byAdding: .day, value: -offset, to: startOfEnd)
        }
    }

    static func timeComponents(from hhmm: String) -> (hour: Int, minute: Int) {
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return (9, 0) }
        return (min(23, max(0, parts[0])), min(59, max(0, parts[1])))
    }

    static func timeString(from date: Date) -> String {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", comps.hour ?? 9, comps.minute ?? 0)
    }

    static func dateFromTimeString(_ hhmm: String) -> Date {
        let comps = timeComponents(from: hhmm)
        return Calendar.current.date(bySettingHour: comps.hour, minute: comps.minute, second: 0, of: Date()) ?? Date()
    }
}

enum HabitPalette {
    static let hexColors: [String] = [
        "#22C55E", "#10B981", "#06B6D4", "#3B82F6",
        "#6366F1", "#8B5CF6", "#EC4899", "#EF4444",
        "#F97316", "#F59E0B", "#84CC16", "#64748B"
    ]

    static let appAccentOptions: [(name: String, hex: String)] = [
        ("Emerald", "#22C55E"),
        ("Cyan", "#06B6D4"),
        ("Indigo", "#6366F1"),
        ("Orange", "#F97316"),
        ("Pink", "#EC4899"),
        ("Blue", "#3B82F6")
    ]

    static let sfSymbols: [String] = [
        "flame.fill", "figure.run", "book.fill", "drop.fill",
        "brain.head.profile", "heart.fill", "moon.stars.fill", "sun.max.fill",
        "dumbbell.fill", "leaf.fill", "cup.and.saucer.fill", "pencil.and.outline",
        "bed.double.fill", "checkmark.seal.fill", "nosign", "sparkles",
        "bicycle", "music.note", "laptopcomputer", "pills.fill"
    ]
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (34, 197, 94)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}
