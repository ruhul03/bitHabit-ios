import Charts
import SwiftUI

private struct DailyConsistencyPoint: Identifiable {
    let id = UUID()
    let date: Date
    let completionPercent: Double
}

private struct JournalEditTarget: Identifiable {
    let id = UUID()
    let habit: Habit
    let date: String
}

private struct SelectedMasterDay: Identifiable {
    let id = UUID()
    let date: Date
}

struct StatsView: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var searchText: String = ""
    @State private var starredOnly: Bool = false
    @State private var journalEditTarget: JournalEditTarget?
    @State private var selectedMasterDay: SelectedMasterDay?
    @State private var showingWrapped: Bool = false

    private var pageBackground: Color {
        store.settings.theme.isOLED ? .black : Color(.systemGroupedBackground)
    }

    private var cardBackground: Color {
        store.settings.theme.isOLED ? Color(red: 0.07, green: 0.07, blue: 0.09) : Color(.secondarySystemGroupedBackground)
    }

    private var consistencySeries: [DailyConsistencyPoint] {
        let active = store.activeHabits
        guard !active.isEmpty else { return [] }
        return DateHelper.daysBack(30).map { day in
            DailyConsistencyPoint(date: day, completionPercent: store.masterDailyRatio(on: day) * 100.0)
        }
    }

    private var average30DayRate: Int {
        let pts = consistencySeries
        guard !pts.isEmpty else { return 0 }
        let avg = pts.map(\.completionPercent).reduce(0, +) / Double(pts.count)
        return Int(avg.rounded())
    }

    private var bestCurrentStreak: Int {
        store.activeHabits.map { store.currentStreak(for: $0) }.max() ?? 0
    }

    private var totalSuccesses: Int {
        let habitMap = Dictionary(uniqueKeysWithValues: store.habits.map { ($0.id, $0) })
        return store.logs.filter { log in
            guard let h = habitMap[log.habitId] else { return false }
            return h.evaluate(log: log).isSuccess
        }.count
    }

    private var masterGridColumns: [[Date?]] {
        let weeks = 52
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

    private var journalEntries: [(habit: Habit, log: HabitLog)] {
        let habitMap = Dictionary(uniqueKeysWithValues: store.habits.map { ($0.id, $0) })
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return store.logs
            .filter { !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .filter { !starredOnly || $0.isStarred }
            .sorted { $0.date > $1.date }
            .compactMap { log -> (Habit, HabitLog)? in
                guard let h = habitMap[log.habitId] else { return nil }
                if !query.isEmpty {
                    let matches = h.name.lowercased().contains(query) || log.note.lowercased().contains(query)
                    if !matches { return nil }
                }
                return (h, log)
            }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    LazyVGrid(columns: [
                        GridItem(.flexible()),
                        GridItem(.flexible()),
                        GridItem(.flexible())
                    ], spacing: 10) {
                        summaryBox(title: "30d Avg", value: "\(average30DayRate)%", color: .green)
                        summaryBox(title: "Top Streak", value: "\(bestCurrentStreak)d", color: .orange)
                        summaryBox(title: "Check-Ins", value: "\(totalSuccesses)", color: .blue)
                    }

                    Button {
                        showingWrapped = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "sparkles.rectangle.stack.fill")
                                .font(.title2)
                                .foregroundStyle(.white)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("BitHabit Wrapped")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                Text("View your 30-day & yearly highlight cards")
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .padding(14)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: store.settings.accentColorHex), Color.indigo],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    weeklyDeltaCard
                    masterGridCard

                    VStack(alignment: .leading, spacing: 10) {
                        Text("30-Day Consistency")
                            .font(.headline)
                        if consistencySeries.isEmpty {
                            Text("Create habits to see daily consistency trends.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            Chart(consistencySeries) { pt in
                                BarMark(
                                    x: .value("Date", pt.date, unit: .day),
                                    y: .value("Completion", pt.completionPercent)
                                )
                                .foregroundStyle(Color.green.gradient)
                                .cornerRadius(3)
                            }
                            .chartYScale(domain: 0...100)
                            .frame(height: 165)
                        }
                    }
                    .padding(14)
                    .background(cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    correlationsAndMilestonesCard
                    journalCard
                }
                .padding()
            }
            .background(pageBackground)
            .navigationTitle("Insights")
            .searchable(text: $searchText, prompt: "Search notes or habits")
            .sheet(item: $journalEditTarget) { target in
                DayLogEditorSheet(habit: target.habit, dateString: target.date)
            }
            .sheet(item: $selectedMasterDay) { dayItem in
                MasterDayBreakdownSheet(date: dayItem.date)
            }
            .sheet(isPresented: $showingWrapped) {
                WrappedSummarySheet()
            }
        }
    }

    private var weeklyDeltaCard: some View {
        let stats = store.weeklyDeltaStats()
        let sign = stats.delta >= 0 ? "+" : ""

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("This Week vs. Last Week")
                    .font(.headline)
                Spacer()
                Text("\(sign)\(stats.delta)%")
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background((stats.delta >= 0 ? Color.green : Color.orange).opacity(0.16))
                    .foregroundStyle(stats.delta >= 0 ? Color.green : Color.orange)
                    .clipShape(Capsule())
            }

            Text("This week: \(stats.thisWeekPct)%  •  Last week: \(stats.lastWeekPct)%")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let best = stats.bestHabit {
                HStack(spacing: 6) {
                    Image(systemName: "crown.fill").foregroundStyle(.yellow).font(.caption)
                    Text("Most consistent: **\(best.name)**")
                        .font(.caption)
                }
            }
            if let worst = stats.needsAttention {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange).font(.caption)
                    Text("Needs attention: **\(worst.name)**")
                        .font(.caption)
                }
            }
        }
        .padding(14)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var masterGridCard: some View {
        let cols = masterGridColumns
        let emptyColor = colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07)
        let radius: CGFloat = store.settings.tileShape == .circle ? 5.5 : 2.5

        return VStack(alignment: .leading, spacing: 10) {
            Text("All-Habits Master Grid (52 Weeks)")
                .font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    ForEach(Array(cols.enumerated()), id: \.offset) { _, col in
                        VStack(spacing: 3) {
                            ForEach(0..<7, id: \.self) { row in
                                if let date = col[row] {
                                    let ratio = store.masterDailyRatio(on: date)
                                    let fill = ratio <= 0
                                        ? emptyColor
                                        : Color.green.opacity(0.28 + 0.72 * ratio)
                                    Button {
                                        selectedMasterDay = SelectedMasterDay(date: date)
                                    } label: {
                                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                                            .fill(fill)
                                            .frame(width: 11, height: 11)
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Color.clear.frame(width: 11, height: 11)
                                }
                            }
                        }
                    }
                }
            }
            HStack {
                Text("Tap any square to inspect that day.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 3) {
                    Text("Less").font(.caption2).foregroundStyle(.secondary)
                    ForEach([0.2, 0.45, 0.72, 1.0], id: \.self) { op in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.green.opacity(op))
                            .frame(width: 9, height: 9)
                    }
                    Text("More").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private var correlationsAndMilestonesCard: some View {
        let correlations = store.habitCorrelations()
        let topHabit = store.activeHabits.max {
            max(store.currentStreak(for: $0), store.longestStreak(for: $0)) <
            max(store.currentStreak(for: $1), store.longestStreak(for: $1))
        }
        let maxStreak = topHabit.map { max(store.currentStreak(for: $0), store.longestStreak(for: $0)) } ?? 0
        let earned = StreakCalculator.achievedMilestones(for: maxStreak)

        if !correlations.isEmpty || !earned.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Milestones & Correlations")
                    .font(.headline)

                if !earned.isEmpty, let topHabit {
                    HStack(spacing: 6) {
                        Text("Unlocked (\(topHabit.name)):")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        ForEach(earned, id: \.self) { m in
                            Text("🏅 \(m)d")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.orange.opacity(0.16))
                                .foregroundStyle(.orange)
                                .clipShape(Capsule())
                        }
                    }
                }

                ForEach(correlations) { c in
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(.green)
                        Text("You complete **\(c.targetName)** **+\(c.liftPercent)%** more often on days you finish **\(c.sourceName)**.")
                            .font(.caption)
                    }
                }
            }
            .padding(14)
            .background(cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var journalCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Notes Journal (Tap to Edit)")
                    .font(.headline)
                Spacer()
                Button {
                    withAnimation { starredOnly.toggle() }
                } label: {
                    Label("Starred", systemImage: starredOnly ? "star.fill" : "star")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(starredOnly ? Color.yellow.opacity(0.22) : Color.primary.opacity(0.07))
                        .foregroundStyle(starredOnly ? Color.yellow : Color.secondary)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            if journalEntries.isEmpty {
                Text("Your habit notes across all days will appear here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(journalEntries, id: \.log.id) { item in
                    Button {
                        journalEditTarget = JournalEditTarget(habit: item.habit, date: item.log.date)
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: item.habit.icon)
                                .foregroundStyle(item.habit.color)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(item.habit.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    if item.log.isStarred {
                                        Image(systemName: "star.fill")
                                            .font(.caption2)
                                            .foregroundStyle(.yellow)
                                    }
                                    Spacer()
                                    Text(DateHelper.displayString(from: item.log.date))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Text(item.log.note)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                        .padding(10)
                        .background(Color(.tertiarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func summaryBox(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title2.weight(.bold))
                .foregroundStyle(color)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct MasterDayBreakdownSheet: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.dismiss) private var dismiss

    let date: Date
    @State private var editHabit: Habit?

    private var dateStr: String { DateHelper.string(from: date) }

    var body: some View {
        NavigationStack {
            List {
                let items = store.dailyBreakdown(for: date)
                if items.isEmpty {
                    Text("No active habits.")
                } else {
                    ForEach(items, id: \.habit.id) { item in
                        Button {
                            editHabit = item.habit
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: item.habit.icon)
                                    .foregroundStyle(item.habit.color)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.habit.name).font(.subheadline.weight(.semibold))
                                    if let note = item.log?.note, !note.isEmpty {
                                        Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                                Spacer()
                                statusBadge(item.eval, color: item.habit.color)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle(DateHelper.displayString(from: dateStr))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $editHabit) { habit in
                DayLogEditorSheet(habit: habit, dateString: dateStr)
            }
        }
    }

    @ViewBuilder
    private func statusBadge(_ eval: Habit.Evaluation, color: Color) -> some View {
        if eval.isRest {
            Text("Rest").font(.caption2.weight(.bold)).foregroundStyle(.cyan)
        } else if eval.isSlip {
            Text("Slip").font(.caption2.weight(.bold)).foregroundStyle(.red)
        } else if eval.isSuccess {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(color)
        } else {
            Image(systemName: "circle").foregroundStyle(.secondary)
        }
    }
}

private struct WrappedSummarySheet: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let monthly = store.wrappedSummary(days: 30)
        let yearly = store.wrappedSummary(days: 365)

        NavigationStack {
            TabView {
                wrappedCard(summary: monthly, subtitle: "Last 30 Days", colors: [.green, .teal])
                wrappedCard(summary: yearly, subtitle: "Last 365 Days", colors: [.indigo, .purple])
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .navigationTitle("BitHabit Wrapped")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func wrappedCard(summary: WrappedSummary, subtitle: String, colors: [Color]) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text(subtitle.uppercased())
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.8))
                Text(summary.periodLabel)
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
            }

            VStack(spacing: 14) {
                wrappedStatRow(label: "Completed Check-Ins", value: "\(summary.totalCheckIns)")
                wrappedStatRow(label: "Active Days", value: "\(summary.activeDays)")
                wrappedStatRow(label: "Best Unbroken Streak", value: "\(summary.longestStreak) days")
                wrappedStatRow(label: "Top Category", value: summary.topCategory)
                if summary.totalQuitSavings > 0 {
                    wrappedStatRow(label: "Quit Savings", value: String(format: "$%.2f", summary.totalQuitSavings))
                }
            }
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(20)
    }

    private func wrappedStatRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
            Spacer()
            Text(value)
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
        }
        .padding(12)
        .background(Color.white.opacity(0.14))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
