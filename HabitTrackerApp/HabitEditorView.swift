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
    @State private var scheduledDays: Set<Int> = [1, 2, 3, 4, 5, 6, 7]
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
                    daySelector(selection: $scheduledDays)
                } header: {
                    Text("Scheduled Days")
                } footer: {
                    Text("Unselected days become automatic rest days and won't break your streak.")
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
                                    .foregroundStyle(icon == sym ? Color(hex: colorHex) : .primary)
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
                        .foregroundStyle(selected ? .white : .primary)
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
            scheduledDays = Set(h.scheduledDays)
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
            reminderEnabled: reminderEnabled,
            reminderTime: DateHelper.timeString(from: reminderTimeDate),
            reminderDays: reminderDays.sorted(),
            scheduledDays: scheduledDays.sorted(),
            createdAt: existingHabit?.createdAt ?? ISO8601DateFormatter().string(from: Date())
        )
        store.saveHabit(habit)
        dismiss()
    }
}
