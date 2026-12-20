import Charts
import SwiftUI

private struct DailyConsistencyPoint: Identifiable {
    let id = UUID()
    let date: Date
    let completionPercent: Double
}

struct StatsView: View {
    @EnvironmentObject private var store: HabitStore
    @State private var searchText: String = ""

    private var pageBackground: Color {
        store.settings.theme.isOLED ? .black : Color(.systemGroupedBackground)
    }

    private var cardBackground: Color {
        store.settings.theme.isOLED ? Color(red: 0.07, green: 0.07, blue: 0.09) : Color(.secondarySystemGroupedBackground)
    }

    private var consistencySeries: [DailyConsistencyPoint] {
        let active = store.activeHabits
        guard !active.isEmpty else { return [] }
        let days = DateHelper.daysBack(30)

        return days.map { day in
            let key = DateHelper.string(from: day)
            var eligible = 0
            var done = 0
            for h in active {
                let log = store.log(habitId: h.id, date: key)
                let eval = h.evaluate(log: log)
                if eval.isRest || !h.isScheduled(on: day) { continue }
                eligible += 1
                if eval.isSuccess { done += 1 }
            }
            let pct = eligible > 0 ? (Double(done) / Double(eligible)) * 100.0 : 0
            return DailyConsistencyPoint(date: day, completionPercent: pct)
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

    private var journalEntries: [(habit: Habit, log: HabitLog)] {
        let habitMap = Dictionary(uniqueKeysWithValues: store.habits.map { ($0.id, $0) })
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return store.logs
            .filter { !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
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
                            .frame(height: 170)
                        }
                    }
                    .padding(14)
                    .background(cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Notes Journal")
                            .font(.headline)

                        if journalEntries.isEmpty {
                            Text("Your habit notes across all days will appear here.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(journalEntries, id: \.log.id) { item in
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: item.habit.icon)
                                        .foregroundStyle(item.habit.color)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack {
                                            Text(item.habit.name)
                                                .font(.subheadline.weight(.semibold))
                                            Spacer()
                                            Text(DateHelper.displayString(from: item.log.date))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(item.log.note)
                                            .font(.subheadline)
                                            .foregroundStyle(.primary)
                                    }
                                }
                                .padding(10)
                                .background(Color(.tertiarySystemGroupedBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        }
                    }
                    .padding(14)
                    .background(cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .padding()
            }
            .background(pageBackground)
            .navigationTitle("Insights")
            .searchable(text: $searchText, prompt: "Search notes or habits")
        }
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
