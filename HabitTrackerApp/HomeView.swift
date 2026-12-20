import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: HabitStore

    @AppStorage("bithabit_compact_mode") private var isCompactMode: Bool = false
    @AppStorage("bithabit_group_by_time") private var groupByTime: Bool = false
    @AppStorage("bithabit_sort_mode") private var sortModeRaw: String = HabitSortMode.manual.rawValue
    @AppStorage("bithabit_onboarded") private var hasOnboarded: Bool = false
    @AppStorage("bithabit_tip_dismissed") private var tipDismissed: Bool = false

    @State private var selectedCategory: String = "All"
    @State private var searchText: String = ""
    @State private var selectedDayOffset: Int = 0 // 0 = Today, -1 = Yesterday, ...
    @State private var showRemainingOnly: Bool = false
    @State private var showingEditor: Bool = false
    @State private var editingHabit: Habit?
    @State private var timerHabit: Habit?
    @State private var showingSettings: Bool = false
    @State private var showingArchived: Bool = false
    @State private var showingOnboarding: Bool = false
    @State private var showingDailyReview: Bool = false
    @State private var deepLinkedHabit: Habit?
    @State private var isReordering: Bool = false
    @State private var quickLogTarget: QuickLogTarget?

    private struct QuickLogTarget: Identifiable {
        let id = UUID()
        let habit: Habit
        let date: String
    }

    private var selectedDate: Date {
        Calendar.current.date(byAdding: .day, value: selectedDayOffset, to: Calendar.current.startOfDay(for: Date())) ?? Date()
    }

    private var selectedDateString: String {
        DateHelper.string(from: selectedDate)
    }

    private var selectedDateTitle: String {
        switch selectedDayOffset {
        case 0: return "Today"
        case -1: return "Yesterday"
        default: return DateHelper.displayString(from: selectedDateString)
        }
    }

    private var pageBackground: Color {
        store.settings.theme.isOLED ? .black : Color(.systemGroupedBackground)
    }

    private var cardBackground: Color {
        store.settings.theme.isOLED ? Color(red: 0.07, green: 0.07, blue: 0.09) : Color(.secondarySystemGroupedBackground)
    }

    private var sortMode: HabitSortMode {
        HabitSortMode(rawValue: sortModeRaw) ?? .manual
    }

    private var filteredHabits: [Habit] {
        var list = store.sortedActiveHabits(mode: sortMode, dateString: selectedDateString)
        if selectedCategory != "All" {
            list = list.filter { $0.category == selectedCategory }
        }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            list = list.filter {
                $0.name.lowercased().contains(q) ||
                $0.category.lowercased().contains(q) ||
                $0.stackingCue.lowercased().contains(q)
            }
        }
        if showRemainingOnly {
            list = list.filter { habit in
                let eval = habit.evaluate(log: store.log(habitId: habit.id, date: selectedDateString))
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

                    if store.isVacationActive {
                        HStack(spacing: 8) {
                            Image(systemName: "sun.horizon.fill")
                                .foregroundStyle(.cyan)
                            Text("Vacation Mode active through \(DateHelper.displayString(from: store.settings.vacationModeUntil))")
                                .font(.caption.weight(.medium))
                            Spacer()
                            Button("End") { store.endVacationMode() }
                                .font(.caption.weight(.bold))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color.cyan.opacity(0.14))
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
                        progressAndDateHeader
                        if !tipDismissed {
                            HStack(spacing: 8) {
                                Image(systemName: "lightbulb.fill")
                                    .font(.caption)
                                    .foregroundStyle(.yellow)
                                Text("Tip: Long-press any habit card for Focus Timer, Pin, Pause, or Rest Day.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button {
                                    withAnimation { tipDismissed = true }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(cardBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .padding(.horizontal)
                            .padding(.top, 6)
                        }
                        categoryFilterBar
                    }

                    Group {
                        if filteredHabits.isEmpty {
                            emptyStateView
                        } else if isReordering {
                            reorderListView
                        } else if isCompactMode {
                            compactSwipeListView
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
            .searchable(text: $searchText, prompt: "Search habits")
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
                            withAnimation { groupByTime.toggle() }
                        } label: {
                            Label(groupByTime ? "Flat List" : "Group by Time of Day", systemImage: "clock")
                        }

                        Menu {
                            ForEach(HabitSortMode.allCases) { mode in
                                Button {
                                    withAnimation { sortModeRaw = mode.rawValue }
                                } label: {
                                    if sortMode == mode {
                                        Label(mode.label, systemImage: "checkmark")
                                    } else {
                                        Text(mode.label)
                                    }
                                }
                            }
                        } label: {
                            Label("Sort: \(sortMode.label)", systemImage: "arrow.up.arrow.down.circle")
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
                            showingDailyReview = true
                        } label: {
                            Label("Daily Review Flow", systemImage: "rectangle.stack")
                        }

                        Button {
                            showingOnboarding = true
                        } label: {
                            Label("Setup Walkthrough", systemImage: "sparkles")
                        }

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
            .onAppear {
                if !hasOnboarded && store.habits.isEmpty && !store.apiConfig.isValid {
                    hasOnboarded = true
                    showingOnboarding = true
                }
                if store.pendingQuickAction == .newHabit {
                    showingEditor = true
                    store.pendingQuickAction = nil
                }
                if store.openDailyReviewRequested {
                    showingDailyReview = true
                    store.openDailyReviewRequested = false
                }
                if let dlId = store.deepLinkHabitId,
                   let match = store.habits.first(where: { $0.id == dlId }) {
                    deepLinkedHabit = match
                    store.deepLinkHabitId = nil
                }
            }
            .onChange(of: store.pendingQuickAction) { _, action in
                if action == .newHabit {
                    showingEditor = true
                    store.pendingQuickAction = nil
                }
            }
            .onChange(of: store.openDailyReviewRequested) { _, requested in
                if requested {
                    showingDailyReview = true
                    store.openDailyReviewRequested = false
                }
            }
            .onChange(of: store.deepLinkHabitId) { _, dlId in
                if let dlId, let match = store.habits.first(where: { $0.id == dlId }) {
                    deepLinkedHabit = match
                    store.deepLinkHabitId = nil
                }
            }
            .navigationDestination(item: $deepLinkedHabit) { habit in
                HabitDetailView(habit: habit)
            }
            .sheet(isPresented: $showingOnboarding) {
                OnboardingView()
            }
            .sheet(isPresented: $showingDailyReview) {
                DailyReviewView()
            }
            .sheet(isPresented: $showingEditor) {
                HabitEditorView()
            }
            .sheet(item: $editingHabit) { habit in
                HabitEditorView(existingHabit: habit)
            }
            .sheet(item: $timerHabit) { habit in
                FocusTimerView(habit: habit)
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

    private var progressAndDateHeader: some View {
        let progress = store.progress(for: selectedDate)
        let ratio = progress.total > 0 ? Double(progress.done) / Double(progress.total) : 0

        return VStack(spacing: 10) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .stroke(Color.primary.opacity(0.1), lineWidth: 5)
                    Circle()
                        .trim(from: 0, to: ratio)
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.35), value: ratio)
                    Text("\(Int(ratio * 100))%")
                        .font(.caption2.weight(.bold))
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 2) {
                    Text(progress.done == progress.total && progress.total > 0
                         ? "All done for \(selectedDateTitle.lowercased())!"
                         : "\(selectedDateTitle)'s Progress")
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
                    Text(showRemainingOnly ? "Left" : "Remaining")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(showRemainingOnly ? Color.accentColor : Color.primary.opacity(0.08))
                        .foregroundStyle(showRemainingOnly ? Color.white : Color.primary)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                Button {
                    withAnimation { selectedDayOffset = max(-14, selectedDayOffset - 1) }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.bold))
                        .padding(6)
                        .background(Color.primary.opacity(0.07))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

                Text(selectedDateTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(selectedDayOffset == 0 ? Color.primary : Color.orange)

                if selectedDayOffset < 0 {
                    Button {
                        withAnimation { selectedDayOffset = min(0, selectedDayOffset + 1) }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .padding(6)
                            .background(Color.primary.opacity(0.07))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button("Back to Today") {
                        withAnimation { selectedDayOffset = 0 }
                    }
                    .font(.caption.weight(.semibold))
                } else {
                    Spacer()
                    Button("Daily Review") {
                        showingDailyReview = true
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    Text("•")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Log Yesterday") {
                        withAnimation { selectedDayOffset = -1 }
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                }
            }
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
            showingOnboarding = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "tablecells.badge.ellipsis")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect Google Sheets")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("Tap to open guided setup or paste your Apps Script URL")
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

    private var compactSwipeListView: some View {
        List {
            ForEach(filteredHabits) { habit in
                habitRowLink(for: habit)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            store.quickCheckIn(habit: habit, date: selectedDateString)
                        } label: {
                            Label("Done", systemImage: "checkmark")
                        }
                        .tint(habit.color)
                    }
                    .swipeActions(edge: .trailing) {
                        Button {
                            store.toggleRestDay(habit: habit, date: selectedDateString)
                        } label: {
                            Label("Rest", systemImage: "moon.zzz")
                        }
                        .tint(.cyan)

                        Button {
                            quickLogTarget = QuickLogTarget(habit: habit, date: selectedDateString)
                        } label: {
                            Label("Note", systemImage: "square.and.pencil")
                        }
                        .tint(.indigo)
                    }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .refreshable {
            await store.syncFromCloud()
        }
    }

    private var habitFeedView: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if groupByTime {
                    ForEach(TimeOfDay.allCases) { slot in
                        let slotHabits = filteredHabits.filter { $0.timeOfDay == slot }
                        if !slotHabits.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: slot.icon)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text(slot.label)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                            .padding(.top, 6)

                            ForEach(slotHabits) { habit in
                                habitRowLink(for: habit)
                            }
                        }
                    }
                } else {
                    ForEach(filteredHabits) { habit in
                        habitRowLink(for: habit)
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

    @ViewBuilder
    private func habitRowLink(for habit: Habit) -> some View {
        NavigationLink {
            HabitDetailView(habit: habit)
        } label: {
            HabitCardView(
                habit: habit,
                logsByDate: store.logsMap(for: habit.id),
                streakText: store.streakLabel(for: habit),
                targetDateString: selectedDateString,
                completedGoalDays: store.completedDaysCount(for: habit),
                isCompact: isCompactMode,
                gridWeeks: store.settings.gridWeeks,
                tileShape: store.settings.tileShape,
                cardBackground: cardBackground,
                onQuickCheckIn: {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    if habit.trackingType == .count {
                        quickLogTarget = QuickLogTarget(habit: habit, date: selectedDateString)
                    } else {
                        store.quickCheckIn(habit: habit, date: selectedDateString)
                    }
                },
                onInlineIncrement: {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    store.incrementCountHabit(habit: habit, delta: 1, date: selectedDateString)
                }
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                store.quickCheckIn(habit: habit, date: selectedDateString)
            } label: {
                Label("Quick Check-In (+1)", systemImage: "checkmark.circle")
            }

            Button {
                quickLogTarget = QuickLogTarget(habit: habit, date: selectedDateString)
            } label: {
                Label("Log Value / Add Note", systemImage: "square.and.pencil")
            }

            Button {
                timerHabit = habit
            } label: {
                Label("Start Focus Timer", systemImage: "timer")
            }

            Button {
                store.toggleRestDay(habit: habit, date: selectedDateString)
            } label: {
                Label("Toggle Rest Day", systemImage: "moon.zzz")
            }

            Button {
                store.resetDay(habit: habit, date: selectedDateString)
            } label: {
                Label("Reset Day", systemImage: "arrow.uturn.backward")
            }

            Divider()

            Button {
                store.togglePinned(habit)
            } label: {
                Label(habit.isPinned ? "Unpin from Top" : "Pin to Top", systemImage: habit.isPinned ? "pin.slash" : "pin")
            }

            if habit.isPaused(on: selectedDate) {
                Button {
                    store.unpauseHabit(habit)
                } label: {
                    Label("Resume Habit", systemImage: "play.circle")
                }
            } else {
                Menu {
                    Button("Pause 3 Days") { store.pauseHabit(habit, days: 3) }
                    Button("Pause 7 Days") { store.pauseHabit(habit, days: 7) }
                } label: {
                    Label("Pause Habit", systemImage: "pause.circle")
                }
            }

            Button {
                editingHabit = habit
            } label: {
                Label("Edit Habit", systemImage: "pencil")
            }

            Button {
                store.duplicateHabit(habit)
            } label: {
                Label("Duplicate Habit", systemImage: "plus.square.on.square")
            }

            Button {
                store.setArchived(habit, archived: true)
            } label: {
                Label("Archive Habit", systemImage: "archivebox")
            }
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
                .foregroundStyle(showRemainingOnly ? Color.green : Color.secondary)
            Text(showRemainingOnly ? "Everything completed!" : "No habits match")
                .font(.headline)
            Text(showRemainingOnly
                 ? "You've finished all remaining habits for \(selectedDateTitle.lowercased())."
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
                HStack(spacing: 12) {
                    Button {
                        showingEditor = true
                    } label: {
                        Label("New Habit", systemImage: "plus")
                            .fontWeight(.semibold)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)

                    if store.habits.isEmpty {
                        Button("Load Demo") {
                            store.loadDemoHabits()
                        }
                        .buttonStyle(.bordered)
                    }
                }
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
    let streakText: String
    var targetDateString: String = DateHelper.todayString
    var completedGoalDays: Int = 0
    var isCompact: Bool = false
    var gridWeeks: Int = 20
    var tileShape: TileShape = .rounded
    var cardBackground: Color = Color(.secondarySystemGroupedBackground)
    let onQuickCheckIn: () -> Void
    var onInlineIncrement: (() -> Void)? = nil

    private var targetLog: HabitLog? {
        logsByDate[targetDateString]
    }

    private var targetEval: Habit.Evaluation {
        habit.evaluate(log: targetLog)
    }

    private var progressLabel: String {
        if habit.isPaused(on: DateHelper.date(from: targetDateString) ?? Date()) {
            return "Paused until \(DateHelper.displayString(from: habit.pausedUntil))"
        }
        if targetEval.isRest { return "Rest day" }
        if !habit.checklistItems.isEmpty {
            let doneCount = targetLog?.completedSteps.count ?? 0
            return "\(doneCount)/\(habit.checklistItems.count) steps"
        }
        let val = targetLog?.value ?? 0
        if habit.mode == .quit && habit.trackingType == .yesNo {
            if targetEval.isSuccess { return "Clean" }
            if targetEval.isSlip { return "Slipped" }
            return "Tap to log"
        }
        if habit.trackingType == .yesNo {
            return "\(Int(val))/\(Int(habit.effectiveTarget))"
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
                        if habit.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.caption2)
                                .foregroundStyle(habit.color)
                        }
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
                        if !(targetLog?.note.isEmpty ?? true) {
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
                            .foregroundStyle(targetEval.isRest ? Color.cyan : Color.secondary)
                        if streakText != "0d" && streakText != "0w" {
                            Text("• 🔥 \(streakText)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(habit.color)
                        }
                        if habit.goalDays > 0 {
                            Text("• 🏁 \(completedGoalDays)/\(habit.goalDays)d")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Spacer()

                HStack(spacing: 6) {
                    if habit.trackingType == .count, let onInlineIncrement {
                        Button(action: onInlineIncrement) {
                            Text("+1")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(habit.color)
                                .frame(width: 34, height: 40)
                                .background(habit.color.opacity(0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    Button(action: onQuickCheckIn) {
                        Image(systemName: buttonIconName)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(buttonForeground)
                            .frame(width: 40, height: 40)
                            .background(buttonBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .symbolEffect(.bounce, value: targetLog?.value ?? 0)
                    }
                    .buttonStyle(.plain)
                }
            }

            if !isCompact {
                if !habit.stackingCue.isEmpty {
                    Text("↳ \(habit.stackingCue)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(habit.color)
                        .lineLimit(1)
                } else if !habit.description.isEmpty {
                    Text(habit.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    ContributionGridView(
                        habit: habit,
                        logsByDate: logsByDate,
                        weeks: gridWeeks,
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
        if targetEval.isRest { return "moon.zzz.fill" }
        if targetEval.isSlip { return "exclamationmark.triangle.fill" }
        if targetEval.isSuccess { return "checkmark" }
        return habit.trackingType == .count ? "slider.horizontal.3" : "plus"
    }

    private var buttonForeground: Color {
        if targetEval.isRest || targetEval.isSlip || targetEval.isSuccess { return .white }
        return habit.color
    }

    private var buttonBackground: Color {
        if targetEval.isRest { return .cyan }
        if targetEval.isSlip { return .red }
        if targetEval.isSuccess { return habit.color }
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
