import SwiftUI

struct HabitEditorView: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.dismiss) private var dismiss

    var existingHabit: Habit?

    @State private var name: String = ""
    @State private var description: String = ""
    @State private var colorHex: String = HabitPalette.hexColors[0]
    @State private var icon: String = HabitPalette.sfSymbols[0]
    @State private var mode: HabitMode = .build
    @State private var trackingType: TrackingType = .yesNo
    @State private var unit: String = ""
    @State private var dailyTarget: Double = 1
    @State private var category: String = "Health"
    @State private var timeOfDay: TimeOfDay = .anytime
    @State private var stackingCue: String = ""
    @State private var checklistItems: [String] = []
    @State private var newChecklistStep: String = ""
    @State private var frequencyType: FrequencyType = .daily
    @State private var weeklyTarget: Int = 3
    @State private var costPerDay: Double = 0
    @State private var hasQuitStartDate: Bool = false
    @State private var quitStartDate: Date = Date()
    @State private var scheduledDays: Set<Int> = [1, 2, 3, 4, 5, 6, 7]
    @State private var isPinned: Bool = false
    @State private var hasPausedUntil: Bool = false
    @State private var pausedUntilDate: Date = Date()
    @State private var hasChallengeGoal: Bool = false
    @State private var goalDays: Int = 30
    @State private var reminderEnabled: Bool = false
    @State private var reminderTimeDate: Date = DateHelper.dateFromTimeString("09:00")
    @State private var reminderDays: Set<Int> = [1, 2, 3, 4, 5, 6, 7]

    private let weekdayLabels: [(Int, String)] = [
        (1, "S"), (2, "M"), (3, "T"), (4, "W"), (5, "T"), (6, "F"), (7, "S")
    ]

    var body: some View {
        NavigationStack {
            Form {
                if existingHabit == nil {
                    Section("Quick Templates") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(HabitTemplate.presets) { tpl in
                                    Button {
                                        applyTemplate(tpl)
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: tpl.icon)
                                                .foregroundStyle(Color(hex: tpl.colorHex))
                                            Text(tpl.name)
                                                .font(.caption.weight(.semibold))
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Color(.tertiarySystemFill))
                                        .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                Section("Basics") {
                    TextField("Habit name (e.g. Run, Read, No Sugar)", text: $name)
                    TextField("Description (optional)", text: $description)

                    Picker("Goal Type", selection: $mode) {
                        ForEach(HabitMode.allCases) { m in
                            Text(m.label).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker("Category", selection: $category) {
                        ForEach(store.settings.categories, id: \.self) { cat in
                            Text(cat).tag(cat)
                        }
                    }

                    Picker("Time of Day", selection: $timeOfDay) {
                        ForEach(TimeOfDay.allCases) { slot in
                            Label(slot.label, systemImage: slot.icon).tag(slot)
                        }
                    }

                    TextField("Habit stacking cue (e.g. After morning coffee)", text: $stackingCue)
                    Toggle("Pin to Top of Home", isOn: $isPinned)
                }

                Section {
                    ForEach(checklistItems, id: \.self) { step in
                        HStack {
                            Image(systemName: "checklist")
                                .foregroundStyle(Color(hex: colorHex))
                            Text(step)
                            Spacer()
                            Button(role: .destructive) {
                                checklistItems.removeAll { $0 == step }
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                        }
                    }
                    HStack {
                        TextField("Add routine step (e.g. Stretch 5m)", text: $newChecklistStep)
                        Button("Add") {
                            let trimmed = newChecklistStep.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty && !checklistItems.contains(trimmed) {
                                checklistItems.append(trimmed)
                                newChecklistStep = ""
                            }
                        }
                        .disabled(newChecklistStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                } header: {
                    Text("Sub-Checklist Steps (Optional)")
                } footer: {
                    Text("Break a routine into smaller checkable steps.")
                }

                Section("Tracking") {
                    Picker("Tracking Option", selection: $trackingType) {
                        ForEach(TrackingType.allCases) { t in
                            Text(t.label).tag(t)
                        }
                    }

                    if trackingType == .yesNo {
                        if mode == .build {
                            Stepper("Repeat \(Int(dailyTarget))x / day", value: $dailyTarget, in: 1...50, step: 1)
                        } else {
                            Text("Tracks daily Clean vs. Slipped check-ins.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        TextField("Unit (e.g. km, pages, minutes, glasses)", text: $unit)
                        HStack {
                            Text(mode == .build ? "Daily Target" : "Max Daily Limit")
                            Spacer()
                            TextField("Target", value: $dailyTarget, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 90)
                        }
                    }
                }

                Section {
                    Picker("Frequency", selection: $frequencyType) {
                        ForEach(FrequencyType.allCases) { f in
                            Text(f.label).tag(f)
                        }
                    }
                    .pickerStyle(.segmented)

                    if frequencyType == .daily {
                        daySelector(selection: $scheduledDays)
                    } else {
                        Stepper("Target: \(weeklyTarget)x / week", value: $weeklyTarget, in: 1...7)
                    }
                } header: {
                    Text("Schedule & Goal Frequency")
                } footer: {
                    Text(frequencyType == .daily
                         ? "Unselected days become automatic rest days and won't break your streak."
                         : "Complete this habit \(weeklyTarget)x on any days each week to grow your weekly streak.")
                }

                Section("Challenge Goal (Optional)") {
                    Toggle("Set Challenge Target Days", isOn: $hasChallengeGoal)
                    if hasChallengeGoal {
                        Stepper("Goal: \(goalDays) days", value: $goalDays, in: 7...365, step: 1)
                    }
                }

                Section("Pause Habit") {
                    Toggle("Pause Until Date", isOn: $hasPausedUntil)
                    if hasPausedUntil {
                        DatePicker("Resume After", selection: $pausedUntilDate, displayedComponents: .date)
                    }
                }

                if mode == .quit {
                    Section("Quit Tracker Extras") {
                        HStack {
                            Text("Daily Savings ($)")
                            Spacer()
                            TextField("0", value: $costPerDay, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 90)
                        }
                        Toggle("Set Quit Start Date", isOn: $hasQuitStartDate)
                        if hasQuitStartDate {
                            DatePicker("Started On", selection: $quitStartDate, displayedComponents: .date)
                        }
                    }
                }

                Section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(HabitPalette.hexColors, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 34, height: 34)
                                .overlay(
                                    Circle()
                                        .stroke(Color.primary, lineWidth: colorHex == hex ? 3 : 0)
                                        .padding(-3)
                                )
                                .onTapGesture { colorHex = hex }
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
                        ForEach(HabitPalette.sfSymbols, id: \.self) { sym in
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(icon == sym ? Color(hex: colorHex).opacity(0.2) : Color(.tertiarySystemFill))
                                    .frame(height: 40)
                                Image(systemName: sym)
                                    .foregroundStyle(icon == sym ? Color(hex: colorHex) : Color.primary)
                            }
                            .onTapGesture { icon = sym }
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section("Reminder") {
                    Toggle("Enable Reminder", isOn: $reminderEnabled)
                    if reminderEnabled {
                        DatePicker("Time", selection: $reminderTimeDate, displayedComponents: .hourAndMinute)
                        daySelector(selection: $reminderDays)
                    }
                }
            }
            .navigationTitle(existingHabit == nil ? "New Habit" : "Edit Habit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .fontWeight(.semibold)
                }
            }
            .onAppear(perform: loadExisting)
        }
    }

    private func daySelector(selection: Binding<Set<Int>>) -> some View {
        HStack(spacing: 8) {
            ForEach(weekdayLabels, id: \.0) { dayNum, label in
                let selected = selection.wrappedValue.contains(dayNum)
                Button {
                    if selected && selection.wrappedValue.count > 1 {
                        selection.wrappedValue.remove(dayNum)
                    } else {
                        selection.wrappedValue.insert(dayNum)
                    }
                } label: {
                    Text(label)
                        .font(.caption.weight(.bold))
                        .frame(width: 32, height: 32)
                        .background(selected ? Color(hex: colorHex) : Color(.tertiarySystemFill))
                        .foregroundStyle(selected ? Color.white : Color.primary)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func applyTemplate(_ tpl: HabitTemplate) {
        name = tpl.name
        description = tpl.description
        icon = tpl.icon
        colorHex = tpl.colorHex
        mode = tpl.mode
        trackingType = tpl.trackingType
        unit = tpl.unit
        dailyTarget = tpl.dailyTarget
        timeOfDay = tpl.timeOfDay
        stackingCue = tpl.stackingCue
        if store.settings.categories.contains(tpl.category) {
            category = tpl.category
        }
    }

    private func loadExisting() {
        if let h = existingHabit {
            name = h.name
            description = h.description
            colorHex = h.colorHex
            icon = h.icon
            mode = h.mode
            trackingType = h.trackingType
            unit = h.unit
            dailyTarget = h.dailyTarget
            category = h.category
            timeOfDay = h.timeOfDay
            stackingCue = h.stackingCue
            checklistItems = h.checklistItems
            isPinned = h.isPinned
            if !h.pausedUntil.isEmpty, let pd = DateHelper.date(from: h.pausedUntil) {
                hasPausedUntil = true
                pausedUntilDate = pd
            }
            if h.goalDays > 0 {
                hasChallengeGoal = true
                goalDays = h.goalDays
            }
            scheduledDays = Set(h.scheduledDays)
            frequencyType = h.frequencyType
            weeklyTarget = h.weeklyTarget
            costPerDay = h.costPerDay
            if !h.quitStartDate.isEmpty, let d = DateHelper.date(from: h.quitStartDate) {
                hasQuitStartDate = true
                quitStartDate = d
            }
            reminderEnabled = h.reminderEnabled
            reminderTimeDate = DateHelper.dateFromTimeString(h.reminderTime)
            reminderDays = Set(h.reminderDays)
        } else if let firstCat = store.settings.categories.first {
            category = firstCat
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }

        let targetVal = (mode == .quit && trackingType == .yesNo) ? 1 : max(0, dailyTarget)
        let habit = Habit(
            id: existingHabit?.id ?? UUID().uuidString,
            name: trimmedName,
            description: description.trimmingCharacters(in: .whitespacesAndNewlines),
            icon: icon,
            colorHex: colorHex,
            mode: mode,
            trackingType: trackingType,
            unit: unit.trimmingCharacters(in: .whitespacesAndNewlines),
            dailyTarget: targetVal,
            category: category,
            sortOrder: existingHabit?.sortOrder ?? 0,
            isArchived: existingHabit?.isArchived ?? false,
            isPinned: isPinned,
            pausedUntil: hasPausedUntil ? DateHelper.string(from: pausedUntilDate) : "",
            goalDays: hasChallengeGoal ? goalDays : 0,
            reminderEnabled: reminderEnabled,
            reminderTime: DateHelper.timeString(from: reminderTimeDate),
            reminderDays: reminderDays.sorted(),
            scheduledDays: scheduledDays.sorted(),
            frequencyType: frequencyType,
            weeklyTarget: weeklyTarget,
            costPerDay: mode == .quit ? max(0, costPerDay) : 0,
            quitStartDate: (mode == .quit && hasQuitStartDate) ? DateHelper.string(from: quitStartDate) : "",
            timeOfDay: timeOfDay,
            stackingCue: stackingCue.trimmingCharacters(in: .whitespacesAndNewlines),
            checklistItems: checklistItems,
            createdAt: existingHabit?.createdAt ?? ISO8601DateFormatter().string(from: Date())
        )
        store.saveHabit(habit)
        dismiss()
    }
}
