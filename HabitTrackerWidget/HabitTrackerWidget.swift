import AppIntents
import SwiftUI
import WidgetKit
#if canImport(ActivityKit)
import ActivityKit
#endif

// MARK: - Widget Configuration Intent (No App Groups Required)

enum WidgetThemeChoice: String, AppEnum {
    case sheetDefault
    case system
    case light
    case dark
    case oled

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Theme" }

    static var caseDisplayRepresentations: [WidgetThemeChoice: DisplayRepresentation] {
        [
            .sheetDefault: "Match App Setting",
            .system: "System",
            .light: "Light",
            .dark: "Dark",
            .oled: "OLED Black"
        ]
    }
}

struct HabitWidgetConfigIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Configure BitHabit Widget"
    static let description = IntentDescription("Connects directly to your Google Sheets Apps Script endpoint.")

    @Parameter(title: "Apps Script URL", default: "")
    var scriptURL: String

    @Parameter(title: "API Token", default: "")
    var apiToken: String

    @Parameter(title: "Habit Name (optional)", default: "")
    var habitName: String

    @Parameter(title: "Theme", default: .sheetDefault)
    var theme: WidgetThemeChoice
}

// MARK: - Interactive Check-In Intent (iOS 17+)

struct QuickCheckInIntent: AppIntent {
    static let title: LocalizedStringResource = "Quick Habit Check-In"

    @Parameter(title: "Apps Script URL")
    var scriptURL: String

    @Parameter(title: "API Token")
    var apiToken: String

    @Parameter(title: "Habit ID")
    var habitId: String

    @Parameter(title: "Delta")
    var delta: Double

    init() {
        self.scriptURL = ""
        self.apiToken = ""
        self.habitId = ""
        self.delta = 1
    }

    init(scriptURL: String, apiToken: String, habitId: String, delta: Double = 1) {
        self.scriptURL = scriptURL
        self.apiToken = apiToken
        self.habitId = habitId
        self.delta = delta
    }

    func perform() async throws -> some IntentResult {
        let cfg = APIConfig(scriptURL: scriptURL, apiToken: apiToken)
        if cfg.isValid && !habitId.isEmpty {
            _ = try? await SheetsClient(config: cfg).incrementLog(
                habitId: habitId,
                date: DateHelper.todayString,
                delta: delta
            )
            WidgetCenter.shared.reloadAllTimelines()
        }
        return .result()
    }
}

// MARK: - Timeline Provider

struct HabitWidgetEntry: TimelineEntry {
    let date: Date
    let config: HabitWidgetConfigIntent
    let payload: BootstrapPayload?
    let errorMessage: String?

    var selectedHabit: Habit? {
        let active = activeHabits
        let targetName = config.habitName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !targetName.isEmpty, let match = active.first(where: { $0.name.lowercased() == targetName }) {
            return match
        }
        return active.first
    }

    var activeHabits: [Habit] {
        (payload?.habits ?? [])
            .filter { !$0.isArchived }
            .sorted {
                if $0.isPinned != $1.isPinned { return $0.isPinned }
                return $0.sortOrder < $1.sortOrder
            }
    }

    func logsMap(for habitId: String) -> [String: HabitLog] {
        var map: [String: HabitLog] = [:]
        for log in (payload?.logs ?? []) where log.habitId == habitId {
            map[log.date] = log
        }
        return map
    }

    var todayProgress: (done: Int, total: Int, nextRemaining: Habit?) {
        let today = Date()
        let scheduled = activeHabits.filter { $0.isScheduled(on: today) }
        let list = scheduled.isEmpty ? activeHabits : scheduled
        var doneCount = 0
        var firstRemaining: Habit?
        for habit in list {
            let log = logsMap(for: habit.id)[DateHelper.todayString]
            let eval = habit.evaluate(log: log)
            if eval.isSuccess {
                doneCount += 1
            } else if !eval.isRest && firstRemaining == nil {
                firstRemaining = habit
            }
        }
        return (doneCount, list.count, firstRemaining)
    }
}

struct HabitTimelineProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> HabitWidgetEntry {
        HabitWidgetEntry(
            date: Date(),
            config: HabitWidgetConfigIntent(),
            payload: BootstrapPayload(
                habits: [Habit(name: "Daily Run", icon: "figure.run", colorHex: "#22C55E")],
                logs: [HabitLog(habitId: "sample", date: DateHelper.todayString, value: 1)],
                settings: AppSettings()
            ),
            errorMessage: nil
        )
    }

    func snapshot(for configuration: HabitWidgetConfigIntent, in context: Context) async -> HabitWidgetEntry {
        await loadEntry(for: configuration)
    }

    func timeline(for configuration: HabitWidgetConfigIntent, in context: Context) async -> Timeline<HabitWidgetEntry> {
        let entry = await loadEntry(for: configuration)
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        return Timeline(entries: [entry], policy: .after(nextUpdate))
    }

    private func loadEntry(for config: HabitWidgetConfigIntent) async -> HabitWidgetEntry {
        let apiConfig = APIConfig(scriptURL: config.scriptURL, apiToken: config.apiToken)
        guard apiConfig.isValid else {
            return HabitWidgetEntry(
                date: Date(),
                config: config,
                payload: nil,
                errorMessage: "Edit Widget to add Script URL & Token"
            )
        }
        do {
            let payload = try await SheetsClient(config: apiConfig).bootstrap()
            return HabitWidgetEntry(date: Date(), config: config, payload: payload, errorMessage: nil)
        } catch {
            return HabitWidgetEntry(date: Date(), config: config, payload: nil, errorMessage: error.localizedDescription)
        }
    }
}

// MARK: - Theme Helper

private struct WidgetPalette {
    let isDark: Bool
    let isOLED: Bool

    var background: Color {
        if isOLED { return .black }
        return isDark ? Color(red: 0.09, green: 0.09, blue: 0.11) : Color.white
    }

    var primaryText: Color { isDark ? .white : Color(red: 0.08, green: 0.08, blue: 0.10) }
    var secondaryText: Color { isDark ? Color.white.opacity(0.65) : Color.black.opacity(0.55) }
    var emptyCell: Color { isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.07) }
}

private func resolvePalette(config: HabitWidgetConfigIntent, payload: BootstrapPayload?, systemScheme: ColorScheme) -> WidgetPalette {
    switch config.theme {
    case .light: return WidgetPalette(isDark: false, isOLED: false)
    case .dark: return WidgetPalette(isDark: true, isOLED: false)
    case .oled: return WidgetPalette(isDark: true, isOLED: true)
    case .system: return WidgetPalette(isDark: systemScheme == .dark, isOLED: false)
    case .sheetDefault:
        switch payload?.settings.theme ?? .system {
        case .light: return WidgetPalette(isDark: false, isOLED: false)
        case .dark: return WidgetPalette(isDark: true, isOLED: false)
        case .oled: return WidgetPalette(isDark: true, isOLED: true)
        case .system: return WidgetPalette(isDark: systemScheme == .dark, isOLED: false)
        }
    }
}

// MARK: - Widget 1: Habit Grid Widget (with Streak Badge)

struct HabitGridWidgetView: View {
    let entry: HabitWidgetEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemScheme

    var body: some View {
        let palette = resolvePalette(config: entry.config, payload: entry.payload, systemScheme: systemScheme)
        let tileShape = entry.payload?.settings.tileShape ?? .rounded

        Group {
            if let error = entry.errorMessage {
                VStack(spacing: 6) {
                    Image(systemName: "tablecells")
                        .font(.title3)
                        .foregroundStyle(palette.secondaryText)
                    Text(error)
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .padding()
            } else if let habit = entry.selectedHabit {
                let logsMap = entry.logsMap(for: habit.id)
                let weeks = family == .systemSmall ? 8 : 18
                let todayLog = logsMap[DateHelper.todayString]
                let streakLabel = StreakCalculator.streakLabel(for: habit, logsByDate: logsMap)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: habit.icon)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(habit.color)
                        Text(habit.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primaryText)
                            .lineLimit(1)
                        if streakLabel != "0d" && streakLabel != "0w" {
                            Text("🔥\(streakLabel)")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(habit.color)
                        }
                        Spacer()

                        Button(intent: QuickCheckInIntent(
                            scriptURL: entry.config.scriptURL,
                            apiToken: entry.config.apiToken,
                            habitId: habit.id,
                            delta: 1
                        )) {
                            let done = habit.evaluate(log: todayLog).isSuccess
                            Image(systemName: done ? "checkmark.circle.fill" : "plus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(habit.color)
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer(minLength: 0)

                    WidgetGridView(
                        habit: habit,
                        logsByDate: logsMap,
                        weeks: weeks,
                        tileShape: tileShape,
                        emptyColor: palette.emptyCell
                    )
                }
                .padding(12)
                .widgetURL(URL(string: "bithabit://habit/\(habit.id)"))
            } else {
                Text("No active habits found.")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryText)
            }
        }
        .containerBackground(for: .widget) {
            palette.background
        }
    }
}

private struct WidgetGridView: View {
    let habit: Habit
    let logsByDate: [String: HabitLog]
    let weeks: Int
    let tileShape: TileShape
    let emptyColor: Color

    private var columns: [[Date?]] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today)
        let total = (weeks - 1) * 7 + weekday
        guard let start = cal.date(byAdding: .day, value: -(total - 1), to: today) else { return [] }

        var cols: [[Date?]] = []
        var cursor = start
        for w in 0..<weeks {
            var col: [Date?] = []
            for d in 0..<7 {
                if w == weeks - 1 && (d + 1) > weekday {
                    col.append(nil)
                } else {
                    col.append(cursor)
                    cursor = cal.date(byAdding: .day, value: 1, to: cursor) ?? cursor
                }
            }
            cols.append(col)
        }
        return cols
    }

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(columns.enumerated()), id: \.offset) { _, col in
                VStack(spacing: 3) {
                    ForEach(0..<7, id: \.self) { row in
                        if let date = col[row] {
                            let eval = habit.evaluate(log: logsByDate[DateHelper.string(from: date)])
                            let fill: Color = {
                                if eval.isRest { return Color.cyan.opacity(0.45) }
                                if eval.isSlip { return Color.red.opacity(0.85) }
                                if eval.ratio <= 0 { return emptyColor }
                                return habit.color.opacity(eval.ratio >= 1 ? 1.0 : (0.35 + 0.5 * eval.ratio))
                            }()
                            RoundedRectangle(cornerRadius: tileShape == .circle ? 8 : 2.5, style: .continuous)
                                .fill(fill)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
            }
        }
    }
}

struct HabitGridWidget: Widget {
    let kind = "HabitGridWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: HabitWidgetConfigIntent.self, provider: HabitTimelineProvider()) { entry in
            HabitGridWidgetView(entry: entry)
        }
        .configurationDisplayName("BitHabit Commit Grid")
        .description("GitHub-style streak grid with streak badge & quick check-in.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Widget 2: Today Checklist + Lock Screen Widgets

struct TodaySummaryWidgetView: View {
    let entry: HabitWidgetEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemScheme

    var body: some View {
        let palette = resolvePalette(config: entry.config, payload: entry.payload, systemScheme: systemScheme)
        let summary = entry.todayProgress

        Group {
            switch family {
            case .accessoryCircular:
                let total = max(1, summary.total)
                Gauge(value: Double(summary.done), in: 0...Double(total)) {
                    Image(systemName: "flame.fill")
                } currentValueLabel: {
                    Text("\(summary.done)/\(summary.total)")
                        .font(.caption2.weight(.bold))
                }
                .gaugeStyle(.accessoryCircular)
                .containerBackground(.clear, for: .widget)

            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Text("BitHabit • \(summary.done)/\(summary.total)")
                        .font(.headline)
                    if let next = summary.nextRemaining {
                        Text("Next: \(next.name)")
                            .font(.caption)
                            .lineLimit(1)
                    } else if entry.errorMessage != nil {
                        Text("Setup required")
                            .font(.caption)
                    } else {
                        Text("All habits complete!")
                            .font(.caption)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .containerBackground(.clear, for: .widget)

            case .accessoryInline:
                Label("\(summary.done)/\(summary.total) habits", systemImage: "flame.fill")
                    .containerBackground(.clear, for: .widget)

            default:
                mediumChecklistView(palette: palette)
                    .containerBackground(for: .widget) {
                        palette.background
                    }
            }
        }
    }

    @ViewBuilder
    private func mediumChecklistView(palette: WidgetPalette) -> some View {
        if let error = entry.errorMessage {
            Text(error)
                .font(.caption2)
                .foregroundStyle(palette.secondaryText)
                .multilineTextAlignment(.center)
                .padding()
        } else {
            let topHabits = Array(entry.activeHabits.prefix(4))
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Today's Habits")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.secondaryText)
                    Spacer()
                    Text("\(entry.todayProgress.done)/\(entry.todayProgress.total)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.secondaryText)
                }

                ForEach(topHabits) { habit in
                    let log = entry.logsMap(for: habit.id)[DateHelper.todayString]
                    let eval = habit.evaluate(log: log)
                    HStack(spacing: 8) {
                        Link(destination: URL(string: "bithabit://habit/\(habit.id)")!) {
                            HStack(spacing: 8) {
                                Image(systemName: habit.icon)
                                    .font(.caption)
                                    .foregroundStyle(habit.color)
                                    .frame(width: 16)
                                Text(habit.name)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(1)
                                Spacer()
                            }
                        }
                        Button(intent: QuickCheckInIntent(
                            scriptURL: entry.config.scriptURL,
                            apiToken: entry.config.apiToken,
                            habitId: habit.id,
                            delta: 1
                        )) {
                            Image(systemName: eval.isRest ? "moon.zzz.fill" : (eval.isSuccess ? "checkmark.circle.fill" : "circle"))
                                .foregroundStyle(eval.isRest ? Color.cyan : (eval.isSuccess ? habit.color : palette.secondaryText))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
        }
    }
}

struct TodaySummaryWidget: Widget {
    let kind = "TodaySummaryWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: HabitWidgetConfigIntent.self, provider: HabitTimelineProvider()) { entry in
            TodaySummaryWidgetView(entry: entry)
        }
        .configurationDisplayName("Today's Checklist & Lock Screen")
        .description("Home & Lock Screen progress tracker with quick check-ins.")
        .supportedFamilies([.systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Widget 3: Multi-Habit 7-Day Streak Matrix Widget

struct MultiHabitMatrixView: View {
    let entry: HabitWidgetEntry
    @Environment(\.colorScheme) private var systemScheme

    var body: some View {
        let palette = resolvePalette(config: entry.config, payload: entry.payload, systemScheme: systemScheme)
        let tileShape = entry.payload?.settings.tileShape ?? .rounded
        let last7 = DateHelper.daysBack(7)

        Group {
            if let error = entry.errorMessage {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(palette.secondaryText)
                    .multilineTextAlignment(.center)
                    .padding()
            } else {
                let topHabits = Array(entry.activeHabits.prefix(3))
                VStack(alignment: .leading, spacing: 8) {
                    Text("7-Day Streak Matrix")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.secondaryText)

                    ForEach(topHabits) { habit in
                        let map = entry.logsMap(for: habit.id)
                        let streakLabel = StreakCalculator.streakLabel(for: habit, logsByDate: map)
                        Link(destination: URL(string: "bithabit://habit/\(habit.id)")!) {
                            HStack(spacing: 6) {
                                Image(systemName: habit.icon)
                                    .font(.caption2)
                                    .foregroundStyle(habit.color)
                                    .frame(width: 14)
                                Text(habit.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                HStack(spacing: 4) {
                                    ForEach(last7, id: \.self) { day in
                                        let eval = habit.evaluate(log: map[DateHelper.string(from: day)])
                                        let fill: Color = {
                                            if eval.isRest { return Color.cyan.opacity(0.45) }
                                            if eval.isSlip { return Color.red.opacity(0.85) }
                                            if eval.ratio <= 0 { return palette.emptyCell }
                                            return habit.color.opacity(eval.ratio >= 1 ? 1.0 : 0.45)
                                        }()
                                        RoundedRectangle(cornerRadius: tileShape == .circle ? 7 : 3, style: .continuous)
                                            .fill(fill)
                                            .frame(width: 14, height: 14)
                                    }
                                }

                                Text("🔥\(streakLabel)")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(habit.color)
                                    .frame(width: 34, alignment: .trailing)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
            }
        }
        .containerBackground(for: .widget) {
            palette.background
        }
    }
}

struct MultiHabitGridWidget: Widget {
    let kind = "MultiHabitGridWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: HabitWidgetConfigIntent.self, provider: HabitTimelineProvider()) { entry in
            MultiHabitMatrixView(entry: entry)
        }
        .configurationDisplayName("Multi-Habit Streak Matrix")
        .description("Side-by-side 7-day history and streaks for your top 3 habits.")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: - Live Activity (Focus Timer)

#if canImport(ActivityKit)
struct FocusLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BitHabitFocusAttributes.self) { context in
            HStack(spacing: 12) {
                Image(systemName: context.attributes.habitIcon)
                    .font(.title2)
                    .foregroundStyle(Color(hex: context.attributes.colorHex))
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.habitName)
                        .font(.headline)
                    Text(context.state.isPaused ? "Paused" : "Focus session active")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if !context.state.isPaused {
                    Text(timerInterval: Date()...context.state.endDate, countsDown: true)
                        .font(.title3.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color(hex: context.attributes.colorHex))
                }
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.habitName, systemImage: context.attributes.habitIcon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(hex: context.attributes.colorHex))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if !context.state.isPaused {
                        Text(timerInterval: Date()...context.state.endDate, countsDown: true)
                            .font(.caption.weight(.bold).monospacedDigit())
                    }
                }
            } compactLeading: {
                Image(systemName: context.attributes.habitIcon)
                    .foregroundStyle(Color(hex: context.attributes.colorHex))
            } compactTrailing: {
                if !context.state.isPaused {
                    Text(timerInterval: Date()...context.state.endDate, countsDown: true)
                        .font(.caption2.monospacedDigit())
                }
            } minimal: {
                Image(systemName: context.attributes.habitIcon)
                    .foregroundStyle(Color(hex: context.attributes.colorHex))
            }
        }
    }
}
#endif

// MARK: - Widget Bundle

@main
struct HabitTrackerWidgetBundle: WidgetBundle {
    var body: some Widget {
        HabitGridWidget()
        TodaySummaryWidget()
        MultiHabitGridWidget()
        #if canImport(ActivityKit)
        FocusLiveActivityWidget()
        #endif
    }
}
