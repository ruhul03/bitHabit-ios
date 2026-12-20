import SwiftUI
#if canImport(ActivityKit)
import ActivityKit
#endif

struct FocusTimerView: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.dismiss) private var dismiss

    let habit: Habit

    enum TimerMode: String, CaseIterable, Identifiable {
        case countdown = "Countdown"
        case stopwatch = "Stopwatch"
        var id: String { rawValue }
    }

    @State private var mode: TimerMode = .countdown
    @State private var targetMinutes: Int = 10
    @State private var elapsedSeconds: Int = 0
    @State private var isRunning: Bool = false
    @State private var timerTask: Task<Void, Never>?
    @State private var savedBanner: Bool = false

    #if canImport(ActivityKit)
    @State private var currentActivity: Activity<BitHabitFocusAttributes>?
    #endif

    private let presets = [5, 10, 15, 20, 25, 45]

    private var remainingSeconds: Int {
        max(0, targetMinutes * 60 - elapsedSeconds)
    }

    private var displayedSeconds: Int {
        mode == .countdown ? remainingSeconds : elapsedSeconds
    }

    private var progress: Double {
        guard mode == .countdown, targetMinutes > 0 else { return 0 }
        return min(1.0, Double(elapsedSeconds) / Double(targetMinutes * 60))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                HStack(spacing: 10) {
                    Image(systemName: habit.icon)
                        .foregroundStyle(habit.color)
                    Text(habit.name)
                        .font(.headline)
                }
                .padding(.top, 8)

                Picker("Mode", selection: $mode) {
                    ForEach(TimerMode.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .disabled(isRunning || elapsedSeconds > 0)

                ZStack {
                    Circle()
                        .stroke(habit.color.opacity(0.16), lineWidth: 14)
                    if mode == .countdown {
                        Circle()
                            .trim(from: 0, to: progress)
                            .stroke(habit.color, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 0.4), value: progress)
                    }
                    VStack(spacing: 6) {
                        Text(formatTime(displayedSeconds))
                            .font(.system(size: 46, weight: .bold, design: .rounded).monospacedDigit())
                        Text(isRunning ? "Focusing..." : (elapsedSeconds > 0 ? "Paused" : "Ready"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 220, height: 220)

                if mode == .countdown && !isRunning && elapsedSeconds == 0 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(presets, id: \.self) { mins in
                                Button("\(mins)m") {
                                    targetMinutes = mins
                                }
                                .buttonStyle(.bordered)
                                .tint(targetMinutes == mins ? habit.color : Color.secondary)
                            }
                        }
                        .padding(.horizontal)
                    }
                }

                HStack(spacing: 16) {
                    Button {
                        if isRunning { pauseTimer() } else { startTimer() }
                    } label: {
                        Label(isRunning ? "Pause" : (elapsedSeconds > 0 ? "Resume" : "Start"),
                              systemImage: isRunning ? "pause.fill" : "play.fill")
                            .font(.headline)
                            .frame(minWidth: 130)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(habit.color)

                    if elapsedSeconds > 0 {
                        Button {
                            finishAndLog()
                        } label: {
                            Label("Log Session", systemImage: "checkmark")
                                .font(.headline)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.bordered)
                    }
                }

                if savedBanner {
                    Text("Session logged to today's progress!")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.green)
                }

                Spacer()
            }
            .navigationTitle("Focus Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") {
                        stopLiveActivity()
                        timerTask?.cancel()
                        dismiss()
                    }
                }
            }
            .onAppear {
                if habit.unit.lowercased().contains("min") && habit.dailyTarget >= 1 {
                    targetMinutes = Int(habit.dailyTarget)
                }
            }
            .onDisappear {
                timerTask?.cancel()
            }
        }
    }

    private func startTimer() {
        isRunning = true
        startOrUpdateLiveActivity(isPaused: false)
        timerTask?.cancel()
        timerTask = Task {
            while !Task.isCancelled && isRunning {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled || !isRunning { break }
                elapsedSeconds += 1
                if mode == .countdown && remainingSeconds == 0 {
                    finishAndLog()
                    break
                }
            }
        }
    }

    private func pauseTimer() {
        isRunning = false
        timerTask?.cancel()
        startOrUpdateLiveActivity(isPaused: true)
    }

    private func finishAndLog() {
        isRunning = false
        timerTask?.cancel()
        stopLiveActivity()

        let minutesLogged = max(1, Int((Double(elapsedSeconds) / 60.0).rounded()))
        let today = DateHelper.todayString
        let existing = store.log(habitId: habit.id, date: today)

        let nextVal: Double
        if habit.trackingType == .count {
            let addVal: Double = habit.unit.lowercased().contains("min") ? Double(minutesLogged) : 1
            nextVal = (existing?.value ?? 0) + addVal
        } else {
            nextVal = max(1, (existing?.value ?? 0) + 1)
        }

        store.upsertLog(
            habitId: habit.id,
            date: today,
            value: nextVal,
            isRestDay: false,
            completedSteps: existing?.completedSteps ?? [],
            isStarred: existing?.isStarred ?? false,
            note: existing?.note ?? ""
        )
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        savedBanner = true
    }

    private func startOrUpdateLiveActivity(isPaused: Bool) {
        #if canImport(ActivityKit)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let endDate = Date().addingTimeInterval(TimeInterval(max(1, remainingSeconds)))
        let state = BitHabitFocusAttributes.ContentState(
            endDate: endDate,
            isPaused: isPaused,
            elapsedSeconds: elapsedSeconds
        )
        if let activity = currentActivity {
            Task { await activity.update(.init(state: state, staleDate: nil)) }
        } else {
            let attrs = BitHabitFocusAttributes(habitName: habit.name, habitIcon: habit.icon, colorHex: habit.colorHex)
            currentActivity = try? Activity.request(attributes: attrs, content: .init(state: state, staleDate: nil))
        }
        #endif
    }

    private func stopLiveActivity() {
        #if canImport(ActivityKit)
        guard let activity = currentActivity else { return }
        let state = BitHabitFocusAttributes.ContentState(endDate: Date(), isPaused: true, elapsedSeconds: elapsedSeconds)
        Task { await activity.end(.init(state: state, staleDate: nil), dismissalPolicy: .immediate) }
        currentActivity = nil
        #endif
    }

    private func formatTime(_ secs: Int) -> String {
        let m = secs / 60
        let s = secs % 60
        return String(format: "%02d:%02d", m, s)
    }
}
