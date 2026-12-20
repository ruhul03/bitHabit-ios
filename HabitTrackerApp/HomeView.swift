import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: HabitStore

    @AppStorage("bithabit_compact_mode") private var isCompactMode: Bool = false

    @State private var selectedCategory: String = "All"
    @State private var showRemainingOnly: Bool = false
    @State private var showingEditor: Bool = false
    @State private var editingHabit: Habit?
    @State private var showingSettings: Bool = false
    @State private var showingArchived: Bool = false
    @State private var isReordering: Bool = false
    @State private var quickLogTarget: QuickLogTarget?

    private struct QuickLogTarget: Identifiable {
        let id = UUID()
        let habit: Habit
        let date: String
    }

    private var pageBackground: Color {
        store.settings.theme.isOLED ? .black : Color(.systemGroupedBackground)
    }

    private var cardBackground: Color {
        store.settings.theme.isOLED ? Color(red: 0.07, green: 0.07, blue: 0.09) : Color(.secondarySystemGroupedBackground)
    }

    private var filteredHabits: [Habit] {
        var list = store.activeHabits
        if selectedCategory != "All" {
            list = list.filter { $0.category == selectedCategory }
        }
        if showRemainingOnly {
            list = list.filter { habit in
                let eval = habit.evaluate(log: store.log(habitId: habit.id, date: DateHelper.todayString))
                return !eval.isSuccess && !eval.isRest
            }
        }
        return list
    }

    private var availableCategories: [String] {
        var cats = ["All"]
        cats.append(contentsOf: store.settings.categories)
        for h in store.activeHabits where !cats.contains(h.category) {
            cats.append(h.category)
        }
        return cats
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    if !store.apiConfig.isValid {
                        setupBanner
                    }

                    if !store.pendingOps.isEmpty {
                        pendingSyncBanner
                    } else if let err = store.lastError {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .padding(.horizontal)
                            .padding(.vertical, 6)
                    }

                    if !isReordering && !store.activeHabits.isEmpty {
                        todayProgressHeader
                        categoryFilterBar
                    }

                    Group {
                        if filteredHabits.isEmpty {
                            emptyStateView
                        } else if isReordering {
                            reorderListView
                        } else {
                            habitFeedView
                        }
                    }
                }
                .background(pageBackground)

                if let banner = store.undoBanner {
                    undoToastView(banner)
                        .padding(.horizontal)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationTitle("BitHabit")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button {
                            withAnimation {
                                isReordering.toggle()
                                if isReordering {
                                    selectedCategory = "All"
                                    showRemainingOnly = false
                                }
                            }
                        } label: {
                            Label(isReordering ? "Done Reordering" : "Reorder Habits", systemImage: "arrow.up.arrow.down")
                        }

                        Button {
                            withAnimation { isCompactMode.toggle() }
                        } label: {
                            Label(isCompactMode ? "Show Commit Grids" : "Compact Checklist", systemImage: isCompactMode ? "square.grid.3x3" : "list.bullet")
                        }

                        Button {
                            showingArchived = true
                        } label: {
                            Label("Archived Habits (\(store.archivedHabits.count))", systemImage: "archivebox")
                        }

                        Button {
                            Task { await store.syncFromCloud() }
                        } label: {
                            Label("Sync Google Sheet", systemImage: "arrow.triangle.2.circlepath")
                        }

                        Divider()

                        Button {
                            showingSettings = true
                        } label: {
                            Label("Settings, Theme & Backup", systemImage: "gearshape")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        if store.isSyncing {
                            ProgressView()
                        }
                        if isReordering {
                            Button("Done") {
                                withAnimation { isReordering = false }
                            }
                            .fontWeight(.semibold)
                        } else {
                            Button {
                                withAnimation { isCompactMode.toggle() }
                            } label: {
                                Image(systemName: isCompactMode ? "square.grid.2x2" : "checklist")
                            }

                            Button {
                                showingEditor = true
                            } label: {
                                Image(systemName: "plus.circle.fill")
                                    .font(.title3)
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: $showingEditor) {
                HabitEditorView()
            }
            .sheet(item: $editingHabit) { habit in
                HabitEditorView(existingHabit: habit)
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showingArchived) {
                ArchivedHabitsView()
            }
            .sheet(item: $quickLogTarget) { target in
                DayLogEditorSheet(habit: target.habit, dateString: target.date)
            }
        }
    }

    private var todayProgressHeader: some View {
        let progress = store.todayProgress
        let ratio = progress.total > 0 ? Double(progress.done) / Double(progress.total) : 0

        return HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.1), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: ratio)
                    .stroke(Color.green, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.35), value: ratio)
                Text("\(Int(ratio * 100))%")
                    .font(.caption2.weight(.bold))
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 2) {
                Text(progress.done == progress.total && progress.total > 0 ? "All done for today!" : "Today's Progress")
                    .font(.subheadline.weight(.semibold))
                Text("\(progress.done) of \(progress.total) scheduled habits completed")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.15)) {
                    showRemainingOnly.toggle()
                }
            } label: {
                Text(showRemainingOnly ? "Showing Left" : "Remaining")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(showRemainingOnly ? Color.accentColor : Color.primary.opacity(0.08))
                    .foregroundStyle(showRemainingOnly ? .white : .primary)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private var pendingSyncBanner: some View {
        Button {
            Task { await store.syncFromCloud() }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "icloud.and.arrow.up")
                    .foregroundStyle(.orange)
                Text("\(store.pendingOps.count) offline change(s) queued — tap to sync")
                    .font(.caption.weight(.medium))
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Color.orange.opacity(0.12))
        }
        .buttonStyle(.plain)
    }

    private var setupBanner: some View {
        Button {
            showingSettings = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "tablecells.badge.ellipsis")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect Google Sheets")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("Tap to paste your Apps Script URL & API Token")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .background(cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.horizontal)
            .padding(.top, 8)
        }
        .buttonStyle(.plain)
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(availableCategories, id: \.self) { cat in
                    let isSelected = selectedCategory == cat
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            selectedCategory = cat
                        }
                    } label: {
                        Text(cat)
                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(isSelected ? Color.accentColor : cardBackground)
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
    }

    private var habitFeedView: some View {
        ScrollView {
            LazyVStack(spacing: isCompactMode ? 8 : 12) {
                ForEach(filteredHabits) { habit in
                    NavigationLink {
                        HabitDetailView(habit: habit)
                    } label: {
                        HabitCardView(
                            habit: habit,
                            logsByDate: store.logsMap(for: habit.id),
                            streak: store.currentStreak(for: habit),
                            isCompact: isCompactMode,
                            tileShape: store.settings.tileShape,
                            cardBackground: cardBackground,
                            onQuickCheckIn: {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                if habit.trackingType == .count {
                                    quickLogTarget = QuickLogTarget(habit: habit, date: DateHelper.todayString)
                                } else {
                                    store.quickCheckIn(habit: habit)
                                }
                            }
                        )
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            store.quickCheckIn(habit: habit)
                        } label: {
                            Label("Quick Check-In (+1)", systemImage: "checkmark.circle")
                        }

                        Button {
                            quickLogTarget = QuickLogTarget(habit: habit, date: DateHelper.todayString)
                        } label: {
                            Label("Log Value / Add Note", systemImage: "square.and.pencil")
                        }

                        Button {
                            store.toggleRestDay(habit: habit)
                        } label: {
                            Label("Toggle Rest Day", systemImage: "moon.zzz")
                        }

                        Button {
                            store.resetDay(habit: habit)
                        } label: {
                            Label("Reset Today", systemImage: "arrow.uturn.backward")
                        }

                        Divider()

                        Button {
                            editingHabit = habit
                        } label: {
                            Label("Edit Habit", systemImage: "pencil")
                        }

                        Button {
                            store.setArchived(habit, archived: true)
                        } label: {
                            Label("Archive Habit", systemImage: "archivebox")
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 76)
        }
        .refreshable {
            await store.syncFromCloud()
        }
    }

    private var reorderListView: some View {
        List {
            ForEach(store.activeHabits) { habit in
                HStack(spacing: 12) {
                    Image(systemName: habit.icon)
                        .foregroundStyle(habit.color)
                        .frame(width: 28)
                    VStack(alignment: .leading) {
                        Text(habit.name).font(.headline)
                        Text(habit.category).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .onMove { source, destination in
                store.reorderActiveHabits(from: source, to: destination)
            }
        }
        .environment(\.editMode, .constant(.active))
    }

    private var emptyStateView: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: showRemainingOnly ? "party.popper.fill" : "square.grid.3x3.fill.badge.plus")
                .font(.system(size: 46))
                .foregroundStyle(showRemainingOnly ? .green : .secondary)
            Text(showRemainingOnly ? "Everything completed!" : "No habits here yet")
                .font(.headline)
            Text(showRemainingOnly
                 ? "You've finished all remaining habits for today."
                 : "Create a Build or Quit habit to start your GitHub-style streak grid.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
            if showRemainingOnly {
                Button("Show All Habits") {
                    withAnimation { showRemainingOnly = false }
                }
                .buttonStyle(.bordered)
            } else {
                Button {
                    showingEditor = true
                } label: {
                    Label("New Habit", systemImage: "plus")
                        .fontWeight(.semibold)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
            }
            Spacer()
        }
    }

    private func undoToastView(_ banner: UndoCheckInBanner) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text("Updated \(banner.habitName)")
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            Spacer()
            Button("Undo") {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                store.performUndo()
            }
            .font(.subheadline.weight(.bold))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThickMaterial)
        .clipShape(Capsule())
        .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
    }
}

struct HabitCardView: View {
    let habit: Habit
    let logsByDate: [String: HabitLog]
    let streak: Int
    var isCompact: Bool = false
    var tileShape: TileShape = .rounded
    var cardBackground: Color = Color(.secondarySystemGroupedBackground)
    let onQuickCheckIn: () -> Void

    private var todayLog: HabitLog? {
        logsByDate[DateHelper.todayString]
    }

    private var todayEval: Habit.Evaluation {
        habit.evaluate(log: todayLog)
    }

    private var progressLabel: String {
        if todayEval.isRest { return "Rest day" }
        let val = todayLog?.value ?? 0
        if habit.mode == .quit && habit.trackingType == .yesNo {
            if todayEval.isSuccess { return "Clean today" }
            if todayEval.isSlip { return "Slipped today" }
            return "Tap to log"
        }
        if habit.trackingType == .yesNo {
            return "\(Int(val))/\(Int(habit.effectiveTarget)) today"
        } else {
            let unitSuffix = habit.unit.isEmpty ? "" : " \(habit.unit)"
            return "\(formatNumber(val))/\(formatNumber(habit.dailyTarget))\(unitSuffix)"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isCompact ? 0 : 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(habit.color.opacity(0.16))
                        .frame(width: 40, height: 40)
                    Image(systemName: habit.icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(habit.color)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(habit.name)
                            .font(.headline)
                            .lineLimit(1)
                        if habit.mode == .quit {
                            Text("QUIT")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.18))
                                .foregroundStyle(.orange)
                                .clipShape(Capsule())
                        }
                        if !(todayLog?.note.isEmpty ?? true) {
                            Image(systemName: "note.text")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack(spacing: 6) {
                        Text(habit.category)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("•")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(progressLabel)
                            .font(.caption)
                            .foregroundStyle(todayEval.isRest ? .cyan : .secondary)
                        if streak > 0 {
                            Text("• 🔥 \(streak)d")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(habit.color)
                        }
                    }
                }

                Spacer()

                Button(action: onQuickCheckIn) {
                    Image(systemName: buttonIconName)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(buttonForeground)
                        .frame(width: 40, height: 40)
                        .background(buttonBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .symbolEffect(.bounce, value: todayLog?.value ?? 0)
                }
                .buttonStyle(.plain)
            }

            if !isCompact {
                if !habit.description.isEmpty {
                    Text(habit.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    ContributionGridView(
                        habit: habit,
                        logsByDate: logsByDate,
                        weeks: 20,
                        cellSize: 11,
                        spacing: 3,
                        tileShape: tileShape
                    )
                }
            }
        }
        .padding(isCompact ? 12 : 14)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var buttonIconName: String {
        if todayEval.isRest { return "moon.zzz.fill" }
        if todayEval.isSlip { return "exclamationmark.triangle.fill" }
        if todayEval.isSuccess { return "checkmark" }
        return habit.trackingType == .count ? "slider.horizontal.3" : "plus"
    }

    private var buttonForeground: Color {
        if todayEval.isRest { return .white }
        if todayEval.isSlip { return .white }
        if todayEval.isSuccess { return .white }
        return habit.color
    }

    private var buttonBackground: Color {
        if todayEval.isRest { return .cyan }
        if todayEval.isSlip { return .red }
        if todayEval.isSuccess { return habit.color }
        return habit.color.opacity(0.14)
    }

    private func formatNumber(_ n: Double) -> String {
        n.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(n)) : String(format: "%.1f", n)
    }
}

struct ArchivedHabitsView: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if store.archivedHabits.isEmpty {
                    ContentUnavailableView(
                        "No Archived Habits",
                        systemImage: "archivebox",
                        description: Text("Archived habits keep all historical logs and notes safely in Google Sheets.")
                    )
                } else {
                    ForEach(store.archivedHabits) { habit in
                        HStack(spacing: 12) {
                            Image(systemName: habit.icon)
                                .foregroundStyle(habit.color)
                                .frame(width: 28)
                            VStack(alignment: .leading) {
                                Text(habit.name).font(.headline)
                                Text(habit.category).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Restore") {
                                store.setArchived(habit, archived: false)
                            }
                            .buttonStyle(.bordered)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                store.deleteHabit(habit)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Archived")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
