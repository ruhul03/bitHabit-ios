import SwiftUI

struct DailyReviewView: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.dismiss) private var dismiss

    @State private var queue: [Habit] = []
    @State private var currentIndex: Int = 0
    @State private var noteText: String = ""
    @State private var countValue: Double = 0
    @State private var reviewedCount: Int = 0

    private var todayStr: String { DateHelper.todayString }

    private var currentHabit: Habit? {
        guard currentIndex < queue.count else { return nil }
        return queue[currentIndex]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let habit = currentHabit {
                    ProgressView(value: Double(currentIndex), total: Double(max(1, queue.count)))
                        .tint(habit.color)
                        .padding(.horizontal)

                    Text("\(currentIndex + 1) of \(queue.count) remaining today")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    VStack(spacing: 16) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(habit.color.opacity(0.18))
                                .frame(width: 72, height: 72)
                            Image(systemName: habit.icon)
                                .font(.system(size: 32, weight: .semibold))
                                .foregroundStyle(habit.color)
                        }

                        VStack(spacing: 4) {
                            Text(habit.name)
                                .font(.title2.bold())
                            Text("\(habit.category) • \(habit.mode.label)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            if !habit.stackingCue.isEmpty {
                                Text("↳ \(habit.stackingCue)")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(habit.color)
                            }
                        }

                        if habit.trackingType == .count {
                            HStack(spacing: 14) {
                                Button("-1") { countValue = max(0, countValue - 1) }
                                    .buttonStyle(.bordered)
                                Text("\(formatNum(countValue)) / \(formatNum(habit.dailyTarget)) \(habit.unit)")
                                    .font(.headline.monospacedDigit())
                                Button("+1") { countValue += 1 }
                                    .buttonStyle(.bordered)
                            }
                        }

                        TextField("Optional quick note for today...", text: $noteText)
                            .textFieldStyle(.roundedBorder)
                            .padding(.top, 4)
                    }
                    .padding(22)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(.horizontal)

                    VStack(spacing: 10) {
                        Button {
                            completeCurrent(habit)
                        } label: {
                            Label(
                                habit.mode == .quit ? "Stayed Clean Today" : "Mark Completed",
                                systemImage: "checkmark.circle.fill"
                            )
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(habit.color)

                        HStack(spacing: 12) {
                            Button {
                                markRestCurrent(habit)
                            } label: {
                                Label("Rest Day", systemImage: "moon.zzz.fill")
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.bordered)
                            .tint(.cyan)

                            Button {
                                advance()
                            } label: {
                                Text("Skip")
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(.horizontal)

                    Spacer()
                } else {
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 62))
                        .foregroundStyle(.green)
                    Text("Daily Review Complete!")
                        .font(.title2.bold())
                    Text(reviewedCount > 0
                         ? "You updated \(reviewedCount) habit(s) for today."
                         : "All scheduled habits are already taken care of.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    Button("Done") { dismiss() }
                        .buttonStyle(.borderedProminent)
                        .padding(.top, 8)
                    Spacer()
                }
            }
            .padding(.top, 12)
            .navigationTitle("Daily Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear(perform: loadQueue)
        }
    }

    private func loadQueue() {
        let today = Date()
        queue = store.activeHabits.filter { habit in
            if habit.isPaused(on: today) { return false }
            let eval = habit.evaluate(log: store.log(habitId: habit.id, date: todayStr))
            return !eval.isSuccess && !eval.isRest
        }
        currentIndex = 0
        syncFieldsForCurrent()
    }

    private func syncFieldsForCurrent() {
        guard let h = currentHabit else { return }
        let existing = store.log(habitId: h.id, date: todayStr)
        noteText = existing?.note ?? ""
        countValue = existing?.value ?? (h.trackingType == .count ? h.dailyTarget : 1)
    }

    private func completeCurrent(_ habit: Habit) {
        let existing = store.log(habitId: habit.id, date: todayStr)
        let targetVal = habit.trackingType == .count ? countValue : habit.effectiveTarget
        store.upsertLog(
            habitId: habit.id,
            date: todayStr,
            value: targetVal,
            isRestDay: false,
            completedSteps: existing?.completedSteps ?? [],
            isStarred: existing?.isStarred ?? false,
            note: noteText
        )
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        reviewedCount += 1
        advance()
    }

    private func markRestCurrent(_ habit: Habit) {
        let existing = store.log(habitId: habit.id, date: todayStr)
        store.upsertLog(
            habitId: habit.id,
            date: todayStr,
            value: 0,
            isRestDay: true,
            completedSteps: existing?.completedSteps ?? [],
            isStarred: existing?.isStarred ?? false,
            note: noteText
        )
        reviewedCount += 1
        advance()
    }

    private func advance() {
        withAnimation(.easeInOut(duration: 0.2)) {
            currentIndex += 1
        }
        syncFieldsForCurrent()
    }

    private func formatNum(_ n: Double) -> String {
        n.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(n)) : String(format: "%.1f", n)
    }
}
