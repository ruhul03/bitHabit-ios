import Charts
import SwiftUI

private struct SelectedDateItem: Identifiable {
    let id: String // "yyyy-MM-dd"
}

private struct ShareFileItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct HabitDetailView: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.dismiss) private var dismiss

    let habit: Habit

    @State private var displayedMonth: Date = Date()
    @State private var selectedDateItem: SelectedDateItem?
    @State private var showingEditor: Bool = false
    @State private var showingTimer: Bool = false
    @State private var confirmingDelete: Bool = false
    @State private var shareFileItem: ShareFileItem?

    private var currentHabit: Habit {
        store.habits.first(where: { $0.id == habit.id }) ?? habit
    }

    private var logsByDate: [String: HabitLog] {
        store.logsMap(for: currentHabit.id)
    }

    private var notesLogs: [HabitLog] {
        logsByDate.values
            .filter { !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.date > $1.date }
    }

    private var pageBackground: Color {
        store.settings.theme.isOLED ? .black : Color(.systemGroupedBackground)
    }

    private var cardBackground: Color {
        store.settings.theme.isOLED ? Color(red: 0.07, green: 0.07, blue: 0.09) : Color(.secondarySystemGroupedBackground)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerCard
                challengeProgressCard
                quitSavingsCard
                metricsGrid

                VStack(alignment: .leading, spacing: 10) {
                    Text("Yearly Activity (GitHub Grid)")
                        .font(.headline)
                    ScrollView(.horizontal, showsIndicators: false) {
                        ContributionGridView(
                            habit: currentHabit,
                            logsByDate: logsByDate,
                            weeks: 52,
                            cellSize: 12,
                            spacing: 3,
                            tileShape: store.settings.tileShape,
                            showLabels: true,
                            onSelectDate: { dateStr in
                                selectedDateItem = SelectedDateItem(id: dateStr)
                            }
                        )
                    }
                    HStack(spacing: 10) {
                        Text("Tap any tile to log, set rest, or add a note.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        HStack(spacing: 3) {
                            Text("Less").font(.caption2).foregroundStyle(.secondary)
                            ForEach([0.15, 0.4, 0.7, 1.0], id: \.self) { op in
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(currentHabit.color.opacity(op))
                                    .frame(width: 9, height: 9)
                            }
                            Text("More").font(.caption2).foregroundStyle(.secondary)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color.cyan.opacity(0.55))
                                .frame(width: 9, height: 9)
                            Text("Rest").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(14)
                .background(cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                if currentHabit.trackingType == .count {
                    volumeTrendChartCard
                }
                weekdayChartCard

                MonthlyCalendarCard(
                    habit: currentHabit,
                    logsByDate: logsByDate,
                    displayedMonth: $displayedMonth,
                    cardBackground: cardBackground,
                    onSelectDate: { dateStr in
                        selectedDateItem = SelectedDateItem(id: dateStr)
                    }
                )

                notesSection
            }
            .padding()
        }
        .background(pageBackground)
        .navigationTitle(currentHabit.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showingEditor = true
                    } label: {
                        Label("Edit Habit", systemImage: "pencil")
                    }

                    Button {
                        store.duplicateHabit(currentHabit)
                    } label: {
                        Label("Duplicate Habit", systemImage: "plus.square.on.square")
                    }

                    Button {
                        exportSharePoster()
                    } label: {
                        Label("Share Streak Card", systemImage: "square.and.arrow.up")
                    }

                    Button {
                        store.setArchived(currentHabit, archived: !currentHabit.isArchived)
                        dismiss()
                    } label: {
                        Label(
                            currentHabit.isArchived ? "Unarchive Habit" : "Archive Habit",
                            systemImage: "archivebox"
                        )
                    }

                    Divider()

                    Button(role: .destructive) {
                        confirmingDelete = true
                    } label: {
                        Label("Delete Habit", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showingEditor) {
            HabitEditorView(existingHabit: currentHabit)
        }
        .sheet(isPresented: $showingTimer) {
            FocusTimerView(habit: currentHabit)
        }
        .sheet(item: $selectedDateItem) { item in
            DayLogEditorSheet(habit: currentHabit, dateString: item.id)
        }
        .sheet(item: $shareFileItem) { item in
            ShareSheet(items: [item.url])
        }
        .alert("Delete Habit?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) {
                store.deleteHabit(currentHabit)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the habit and all its logs from Google Sheets.")
        }
    }

    private var headerCard: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(currentHabit.color.opacity(0.18))
                    .frame(width: 52, height: 52)
                Image(systemName: currentHabit.icon)
                    .font(.title2)
                    .foregroundStyle(currentHabit.color)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(currentHabit.mode.label)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(currentHabit.color)
                    Text("•")
                        .foregroundStyle(.secondary)
                    Text(currentHabit.category)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !currentHabit.description.isEmpty {
                    Text(currentHabit.description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 16) {
                    Button {
                        selectedDateItem = SelectedDateItem(id: DateHelper.todayString)
                    } label: {
                        Label("Log Today", systemImage: "plus.circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(currentHabit.color)
                    }

                    Button {
                        showingTimer = true
                    } label: {
                        Label("Focus Timer", systemImage: "timer")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(currentHabit.color)
                    }
                }
                .padding(.top, 2)

                let milestones = StreakCalculator.achievedMilestones(
                    for: max(store.currentStreak(for: currentHabit), store.longestStreak(for: currentHabit))
                )
                if !milestones.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(milestones, id: \.self) { m in
                            Text("🏅 \(m)d")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(currentHabit.color.opacity(0.16))
                                .foregroundStyle(currentHabit.color)
                                .clipShape(Capsule())
                        }
                    }
                    .padding(.top, 2)
                }
            }
            Spacer()
        }
        .padding(14)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private var challengeProgressCard: some View {
        if currentHabit.goalDays > 0 {
            let done = store.completedDaysCount(for: currentHabit)
            let ratio = min(1.0, Double(done) / Double(currentHabit.goalDays))
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("\(currentHabit.goalDays)-Day Challenge", systemImage: "flag.checkered")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(done) / \(currentHabit.goalDays) days")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(currentHabit.color)
                }
                ProgressView(value: ratio)
                    .tint(currentHabit.color)
            }
            .padding(14)
            .background(cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    @ViewBuilder
    private var quitSavingsCard: some View {
        if let qs = StreakCalculator.quitStats(for: currentHabit, logsByDate: logsByDate) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Clean Time")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(qs.days)d \(qs.hours)h")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(currentHabit.color)
                }
                if currentHabit.costPerDay > 0 {
                    Divider().frame(height: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Money Saved")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(String(format: "$%.2f", qs.saved))
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.green)
                    }
                }
                Spacer()
                Image(systemName: "shield.checkered")
                    .font(.title2)
                    .foregroundStyle(currentHabit.color.opacity(0.8))
            }
            .padding(14)
            .background(cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var volumeTrendChartCard: some View {
        let series = store.dailyVolumeSeries(for: currentHabit, days: 30)
        return VStack(alignment: .leading, spacing: 10) {
            Text("30-Day Progress Trend (\(currentHabit.unit.isEmpty ? "Count" : currentHabit.unit))")
                .font(.headline)
            Chart {
                ForEach(series) { pt in
                    AreaMark(
                        x: .value("Date", pt.date, unit: .day),
                        y: .value("Amount", pt.value)
                    )
                    .foregroundStyle(currentHabit.color.opacity(0.22).gradient)

                    LineMark(
                        x: .value("Date", pt.date, unit: .day),
                        y: .value("Amount", pt.value)
                    )
                    .foregroundStyle(currentHabit.color)
                    .interpolationMethod(.catmullRom)
                }
                RuleMark(y: .value("Target", currentHabit.dailyTarget))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .foregroundStyle(.secondary)
            }
            .frame(height: 150)
        }
        .padding(14)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @MainActor
    private func exportSharePoster() {
        let streakStr = store.streakLabel(for: currentHabit)
        let rate30 = Int(store.completionRate(for: currentHabit, days: 30).rounded())
        let poster = HabitSharePosterView(
            habit: currentHabit,
            logsByDate: logsByDate,
            streakText: streakStr,
            rate30: rate30,
            tileShape: store.settings.tileShape
        )
        let renderer = ImageRenderer(content: poster)
        renderer.scale = 3.0
        if let uiImage = renderer.uiImage, let data = uiImage.pngData() {
            let safeName = currentHabit.name.replacingOccurrences(of: " ", with: "_")
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("BitHabit-\(safeName).png")
            try? data.write(to: url, options: [.atomic])
            shareFileItem = ShareFileItem(url: url)
        }
    }

    private var metricsGrid: some View {
        let streakLabel = store.streakLabel(for: currentHabit)
        let best = store.longestStreak(for: currentHabit)
        let rate30 = store.completionRate(for: currentHabit, days: 30)
        let rateAll = store.completionRate(for: currentHabit, days: nil)
        let totalVol = store.totalVolume(for: currentHabit)
        let unitLabel = currentHabit.unit.isEmpty ? "logs" : currentHabit.unit

        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            MetricTile(title: "Current Streak", value: streakLabel, icon: "flame.fill", tint: currentHabit.color, background: cardBackground)
            MetricTile(title: "Longest Streak", value: "\(best)d", icon: "trophy.fill", tint: .orange, background: cardBackground)
            MetricTile(title: "30-Day Rate", value: "\(Int(rate30.rounded()))%", icon: "chart.line.uptrend.xyaxis", tint: .green, background: cardBackground)
            MetricTile(
                title: currentHabit.trackingType == .count ? "Total Volume" : "All-Time Rate",
                value: currentHabit.trackingType == .count
                    ? "\(totalVol.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(totalVol)) : String(format: "%.1f", totalVol)) \(unitLabel)"
                    : "\(Int(rateAll.rounded()))%",
                icon: "checkmark.seal.fill",
                tint: .blue,
                background: cardBackground
            )
        }
    }

    private var weekdayChartCard: some View {
        let stats = store.weekdayBreakdown(for: currentHabit)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Consistency by Weekday (90 Days)")
                .font(.headline)
            Chart(stats) { item in
                BarMark(
                    x: .value("Day", item.label),
                    y: .value("Rate", item.rate)
                )
                .foregroundStyle(currentHabit.color.gradient)
                .cornerRadius(5)
            }
            .chartYScale(domain: 0...100)
            .frame(height: 150)
        }
        .padding(14)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Habit Notes")
                    .font(.headline)
                Spacer()
                Button {
                    selectedDateItem = SelectedDateItem(id: DateHelper.todayString)
                } label: {
                    Label("Add Today's Note", systemImage: "square.and.pencil")
                        .font(.caption.weight(.semibold))
                }
            }

            if notesLogs.isEmpty {
                Text("No notes yet. Tap any day on the calendar or grid to write a note.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(notesLogs) { log in
                    Button {
                        selectedDateItem = SelectedDateItem(id: log.date)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(DateHelper.displayString(from: log.date))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(currentHabit.color)
                                if log.isStarred {
                                    Image(systemName: "star.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.yellow)
                                }
                            }
                            Text(log.note)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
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
}

private struct MetricTile: View {
    let title: String
    let value: String
    let icon: String
    let tint: Color
    let background: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.title3.weight(.bold))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct MonthlyCalendarCard: View {
    let habit: Habit
    let logsByDate: [String: HabitLog]
    @Binding var displayedMonth: Date
    var cardBackground: Color = Color(.secondarySystemGroupedBackground)
    let onSelectDate: (String) -> Void

    private let cal = Calendar.current
    private let weekdaySymbols = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    private var monthTitle: String {
        let df = DateFormatter()
        df.dateFormat = "MMMM yyyy"
        return df.string(from: displayedMonth)
    }

    private var monthDays: [Date?] {
        guard let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: displayedMonth)),
              let range = cal.range(of: .day, in: .month, for: monthStart) else {
            return []
        }
        let firstWeekday = cal.component(.weekday, from: monthStart)
        var days: [Date?] = Array(repeating: nil, count: firstWeekday - 1)
        for day in range {
            if let date = cal.date(byAdding: .day, value: day - 1, to: monthStart) {
                days.append(date)
            }
        }
        return days
    }

    private var monthSummaryText: String {
        let todayEnd = cal.startOfDay(for: Date()).addingTimeInterval(86399)
        var eligible = 0
        var done = 0
        for case let d? in monthDays where d <= todayEnd {
            let eval = habit.evaluate(log: logsByDate[DateHelper.string(from: d)])
            if eval.isRest || !habit.isScheduled(on: d) { continue }
            eligible += 1
            if eval.isSuccess { done += 1 }
        }
        let pct = eligible > 0 ? Int(((Double(done) / Double(eligible)) * 100.0).rounded()) : 0
        return "\(done)/\(eligible) days • \(pct)%"
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(monthTitle)
                        .font(.headline)
                    Text(monthSummaryText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    displayedMonth = cal.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
                } label: {
                    Image(systemName: "chevron.left")
                        .padding(6)
                }
                Button {
                    displayedMonth = cal.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
                } label: {
                    Image(systemName: "chevron.right")
                        .padding(6)
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 8) {
                ForEach(weekdaySymbols, id: \.self) { sym in
                    Text(sym)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                ForEach(Array(monthDays.enumerated()), id: \.offset) { _, dateOpt in
                    if let date = dateOpt {
                        let dateStr = DateHelper.string(from: date)
                        let log = logsByDate[dateStr]
                        let eval = habit.evaluate(log: log)
                        let hasNote = !(log?.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
                        let isFuture = date > cal.startOfDay(for: Date()).addingTimeInterval(86399)

                        Button {
                            onSelectDate(dateStr)
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                Text("\(cal.component(.day, from: date))")
                                    .font(.subheadline.weight(eval.isSuccess ? .bold : .regular))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 36)
                                    .background(dayBackground(eval: eval))
                                    .foregroundStyle(dayForeground(eval: eval, isFuture: isFuture))
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(cal.isDateInToday(date) ? Color.primary.opacity(0.5) : Color.clear, lineWidth: 1.5)
                                    )

                                if hasNote {
                                    Circle()
                                        .fill(Color.primary)
                                        .frame(width: 5, height: 5)
                                        .padding(4)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(isFuture)
                    } else {
                        Color.clear.frame(height: 36)
                    }
                }
            }
        }
        .padding(14)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func dayBackground(eval: Habit.Evaluation) -> Color {
        if eval.isRest { return Color.cyan.opacity(0.45) }
        if eval.isSlip { return Color.red.opacity(0.85) }
        if eval.ratio <= 0 { return Color(.tertiarySystemGroupedBackground) }
        let opacity = eval.ratio >= 1.0 ? 0.95 : (0.3 + 0.5 * eval.ratio)
        return habit.color.opacity(opacity)
    }

    private func dayForeground(eval: Habit.Evaluation, isFuture: Bool) -> Color {
        if eval.isRest || eval.isSlip || eval.ratio >= 0.6 { return .white }
        return isFuture ? .secondary.opacity(0.45) : .primary
    }
}

private struct HabitSharePosterView: View {
    let habit: Habit
    let logsByDate: [String: HabitLog]
    let streakText: String
    let rate30: Int
    let tileShape: TileShape

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(habit.color.opacity(0.22))
                        .frame(width: 44, height: 44)
                    Image(systemName: habit.icon)
                        .font(.title3)
                        .foregroundStyle(habit.color)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(habit.name)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                    Text("BitHabit • 🔥 \(streakText) streak • \(rate30)% (30d)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.75))
                }
                Spacer()
            }

            ContributionGridView(
                habit: habit,
                logsByDate: logsByDate,
                weeks: 20,
                cellSize: 12,
                spacing: 4,
                tileShape: tileShape
            )
            .environment(\.colorScheme, .dark)
        }
        .padding(20)
        .background(
            LinearGradient(
                colors: [Color(red: 0.07, green: 0.09, blue: 0.15), Color(red: 0.04, green: 0.05, blue: 0.09)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .frame(width: 360)
    }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct DayLogEditorSheet: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.dismiss) private var dismiss

    let habit: Habit
    let dateString: String

    @State private var value: Double = 0
    @State private var isRestDay: Bool = false
    @State private var completedSteps: Set<String> = []
    @State private var isStarred: Bool = false
    @State private var note: String = ""
    @FocusState private var isCountFieldFocused: Bool

    private let noteChips = ["High Energy", "Tired", "Busy Day", "PR!", "Grateful"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Date") {
                    Text(DateHelper.displayString(from: dateString))
                        .font(.headline)
                    Toggle("Mark as Rest Day (preserves streak)", isOn: $isRestDay)
                }

                if !isRestDay {
                    if !habit.checklistItems.isEmpty {
                        Section("Routine Steps") {
                            ForEach(habit.checklistItems, id: \.self) { step in
                                let checked = completedSteps.contains(step)
                                Button {
                                    if checked { completedSteps.remove(step) }
                                    else { completedSteps.insert(step) }
                                    value = (Double(completedSteps.count) / Double(max(1, habit.checklistItems.count))) * habit.effectiveTarget
                                } label: {
                                    HStack {
                                        Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(checked ? habit.color : Color.secondary)
                                        Text(step)
                                            .foregroundStyle(.primary)
                                            .strikethrough(checked)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Section("Progress") {
                        if habit.mode == .quit && habit.trackingType == .yesNo {
                            Picker("Status", selection: $value) {
                                Text("Unlogged").tag(0.0)
                                Text("Clean Day").tag(1.0)
                                Text("Slipped").tag(-1.0)
                            }
                            .pickerStyle(.segmented)
                        } else if habit.trackingType == .yesNo {
                            Stepper("Completed: \(Int(value)) / \(Int(habit.effectiveTarget))", value: $value, in: 0...100, step: 1)
                        } else {
                            HStack {
                                Text(habit.unit.isEmpty ? "Count" : habit.unit.capitalized)
                                Spacer()
                                TextField("0", value: $value, format: .number)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .focused($isCountFieldFocused)
                                    .frame(width: 100)
                            }
                            HStack(spacing: 10) {
                                Button("+1") { value += 1 }
                                Button("+5") { value += 5 }
                                Button("Target (\(Int(habit.dailyTarget)))") { value = habit.dailyTarget }
                                Button("Reset") { value = 0 }
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }

                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(noteChips, id: \.self) { chip in
                                Button(chip) {
                                    if note.isEmpty {
                                        note = chip
                                    } else {
                                        note += " • \(chip)"
                                    }
                                }
                                .font(.caption)
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                    TextEditor(text: $note)
                        .frame(minHeight: 110)
                    Toggle(isOn: $isStarred) {
                        Label("Star this note", systemImage: isStarred ? "star.fill" : "star")
                    }
                } header: {
                    Text("Note")
                }
            }
            .navigationTitle(habit.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let finalVal = isRestDay ? 0 : value
                        let eval = habit.evaluate(logValue: finalVal)
                        if !isRestDay && eval.isSuccess {
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                        }
                        store.upsertLog(
                            habitId: habit.id,
                            date: dateString,
                            value: finalVal,
                            isRestDay: isRestDay,
                            completedSteps: isRestDay ? [] : Array(completedSteps),
                            isStarred: isStarred,
                            note: note
                        )
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                if let existing = store.log(habitId: habit.id, date: dateString) {
                    value = existing.value
                    isRestDay = existing.isRestDay
                    completedSteps = Set(existing.completedSteps)
                    isStarred = existing.isStarred
                    note = existing.note
                }
                if habit.trackingType == .count && !isRestDay {
                    isCountFieldFocused = true
                }
            }
        }
    }
}
