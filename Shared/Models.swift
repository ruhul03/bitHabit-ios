import Foundation
import SwiftUI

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
    var reminderEnabled: Bool
    var reminderTime: String // "HH:mm"
    var reminderDays: [Int]  // 1 = Sun ... 7 = Sat
    var scheduledDays: [Int] // 1 = Sun ... 7 = Sat (unscheduled days are rest days)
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
        reminderEnabled: Bool = false,
        reminderTime: String = "09:00",
        reminderDays: [Int] = [1, 2, 3, 4, 5, 6, 7],
        scheduledDays: [Int] = [1, 2, 3, 4, 5, 6, 7],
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
        self.reminderEnabled = reminderEnabled
        self.reminderTime = reminderTime
        self.reminderDays = reminderDays
        self.scheduledDays = scheduledDays.isEmpty ? [1, 2, 3, 4, 5, 6, 7] : scheduledDays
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
        reminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? false
        reminderTime = try c.decodeIfPresent(String.self, forKey: .reminderTime) ?? "09:00"
        reminderDays = try c.decodeIfPresent([Int].self, forKey: .reminderDays) ?? [1, 2, 3, 4, 5, 6, 7]
        let decodedScheduled = try c.decodeIfPresent([Int].self, forKey: .scheduledDays) ?? [1, 2, 3, 4, 5, 6, 7]
        scheduledDays = decodedScheduled.isEmpty ? [1, 2, 3, 4, 5, 6, 7] : decodedScheduled
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt) ?? ISO8601DateFormatter().string(from: Date())
    }

    var color: Color {
        Color(hex: colorHex)
    }

    var effectiveTarget: Double {
        max(1, dailyTarget)
    }

    func isScheduled(on date: Date) -> Bool {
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
    var note: String
    var updatedAt: String

    init(
        habitId: String,
        date: String,
        value: Double,
        isRestDay: Bool = false,
        note: String = "",
        updatedAt: String = ISO8601DateFormatter().string(from: Date())
    ) {
        self.id = "\(habitId)_\(date)"
        self.habitId = habitId
        self.date = date
        self.value = value
        self.isRestDay = isRestDay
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
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt) ?? ISO8601DateFormatter().string(from: Date())
    }
}

struct AppSettings: Codable, Equatable {
    var theme: AppTheme = .system
    var tileShape: TileShape = .rounded
    var dailyCheckinEnabled: Bool = false
    var dailyCheckinTime: String = "21:00"
    var privacyLockEnabled: Bool = false
    var categories: [String] = ["Health", "Fitness", "Study", "Mindfulness", "Productivity", "Quit"]

    init(
        theme: AppTheme = .system,
        tileShape: TileShape = .rounded,
        dailyCheckinEnabled: Bool = false,
        dailyCheckinTime: String = "21:00",
        privacyLockEnabled: Bool = false,
        categories: [String] = ["Health", "Fitness", "Study", "Mindfulness", "Productivity", "Quit"]
    ) {
        self.theme = theme
        self.tileShape = tileShape
        self.dailyCheckinEnabled = dailyCheckinEnabled
        self.dailyCheckinTime = dailyCheckinTime
        self.privacyLockEnabled = privacyLockEnabled
        self.categories = categories
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = try c.decodeIfPresent(AppTheme.self, forKey: .theme) ?? .system
        tileShape = try c.decodeIfPresent(TileShape.self, forKey: .tileShape) ?? .rounded
        dailyCheckinEnabled = try c.decodeIfPresent(Bool.self, forKey: .dailyCheckinEnabled) ?? false
        dailyCheckinTime = try c.decodeIfPresent(String.self, forKey: .dailyCheckinTime) ?? "21:00"
        privacyLockEnabled = try c.decodeIfPresent(Bool.self, forKey: .privacyLockEnabled) ?? false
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

    static let presets: [HabitTemplate] = [
        HabitTemplate(name: "Drink Water", description: "Stay hydrated", icon: "drop.fill", colorHex: "#06B6D4", mode: .build, trackingType: .count, unit: "glasses", dailyTarget: 8, category: "Health"),
        HabitTemplate(name: "Read", description: "Daily reading habit", icon: "book.fill", colorHex: "#6366F1", mode: .build, trackingType: .count, unit: "pages", dailyTarget: 20, category: "Study"),
        HabitTemplate(name: "Run / Walk", description: "Move your body", icon: "figure.run", colorHex: "#22C55E", mode: .build, trackingType: .count, unit: "km", dailyTarget: 5, category: "Fitness"),
        HabitTemplate(name: "Meditate", description: "Mindful breathing", icon: "brain.head.profile", colorHex: "#8B5CF6", mode: .build, trackingType: .count, unit: "minutes", dailyTarget: 10, category: "Mindfulness"),
        HabitTemplate(name: "No Sugar", description: "Avoid added sugar", icon: "nosign", colorHex: "#F97316", mode: .quit, trackingType: .yesNo, unit: "", dailyTarget: 1, category: "Quit")
    ]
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
