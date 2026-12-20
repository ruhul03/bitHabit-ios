import AppIntents
import Foundation
import SwiftUI
import UserNotifications

enum NotificationID {
    static let habitReminderCategory = "BITHABIT_REMINDER"
    static let actionDone = "ACTION_MARK_DONE"
    static let actionSnooze = "ACTION_SNOOZE_1H"
    static let actionRest = "ACTION_REST_DAY"
}

final class BitHabitAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        registerNotificationCategories(center: center)
        registerQuickActions(application)
        return true
    }

    private func registerQuickActions(_ application: UIApplication) {
        application.shortcutItems = [
            UIApplicationShortcutItem(
                type: AppQuickAction.newHabit.rawValue,
                localizedTitle: "New Habit",
                localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "plus.circle.fill")
            ),
            UIApplicationShortcutItem(
                type: AppQuickAction.insights.rawValue,
                localizedTitle: "Insights & Journal",
                localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "chart.bar.xaxis")
            ),
            UIApplicationShortcutItem(
                type: AppQuickAction.logToday.rawValue,
                localizedTitle: "Log Today",
                localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "checkmark.circle.fill")
            )
        ]
    }

    func application(
        _ application: UIApplication,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        Task { @MainActor in
            HabitStore.shared.pendingQuickAction = AppQuickAction(rawValue: shortcutItem.type)
            completionHandler(true)
        }
    }

    private func registerNotificationCategories(center: UNUserNotificationCenter) {
        let done = UNNotificationAction(
            identifier: NotificationID.actionDone,
            title: "Mark Done",
            options: []
        )
        let snooze = UNNotificationAction(
            identifier: NotificationID.actionSnooze,
            title: "Snooze 1 hr",
            options: []
        )
        let rest = UNNotificationAction(
            identifier: NotificationID.actionRest,
            title: "Rest Day",
            options: []
        )
        let category = UNNotificationCategory(
            identifier: NotificationID.habitReminderCategory,
            actions: [done, snooze, rest],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .badge]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        if (info["openDailyReview"] as? Bool) == true {
            await MainActor.run {
                HabitStore.shared.openDailyReviewRequested = true
            }
            return
        }
        guard let habitId = info["habitId"] as? String else { return }

        switch response.actionIdentifier {
        case NotificationID.actionDone:
            await MainActor.run {
                if let habit = HabitStore.shared.habits.first(where: { $0.id == habitId }) {
                    HabitStore.shared.quickCheckIn(habit: habit)
                }
            }
        case NotificationID.actionRest:
            await MainActor.run {
                if let habit = HabitStore.shared.habits.first(where: { $0.id == habitId }) {
                    HabitStore.shared.toggleRestDay(habit: habit)
                }
            }
        case NotificationID.actionSnooze:
            let content = UNMutableNotificationContent()
            content.title = response.notification.request.content.title
            content.body = response.notification.request.content.body
            content.sound = .default
            content.categoryIdentifier = NotificationID.habitReminderCategory
            content.userInfo = info
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false)
            let req = UNNotificationRequest(identifier: "snooze_\(habitId)_\(UUID().uuidString)", content: content, trigger: trigger)
            try? await center.add(req)
        default:
            break
        }
    }
}

// MARK: - Siri & Apple Shortcuts AppIntent

struct LogHabitByNameIntent: AppIntent {
    static var title: LocalizedStringResource = "Log Habit in BitHabit"
    static var description = IntentDescription("Logs a check-in or amount for a habit by name.")

    @Parameter(title: "Habit Name")
    var habitName: String

    @Parameter(title: "Amount (optional)", default: 1)
    var amount: Double

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let query = habitName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else {
            return .result(dialog: "Please specify which habit you want to log.")
        }

        let message: String = await MainActor.run {
            let store = HabitStore.shared
            guard let habit = store.activeHabits.first(where: { $0.name.lowercased() == query })
                ?? store.activeHabits.first(where: { $0.name.lowercased().contains(query) }) else {
                return "Could not find an active habit named \(habitName)."
            }

            let today = DateHelper.todayString
            let existing = store.log(habitId: habit.id, date: today)
            let nextValue: Double
            if habit.trackingType == .count {
                nextValue = (existing?.value ?? 0) + max(0, amount)
            } else if habit.mode == .quit {
                nextValue = 1
            } else {
                nextValue = (existing?.value ?? 0) + max(1, amount)
            }
            store.upsertLog(
                habitId: habit.id,
                date: today,
                value: nextValue,
                isRestDay: false,
                completedSteps: existing?.completedSteps ?? [],
                note: existing?.note ?? ""
            )
            return "Logged \(habit.name) for today!"
        }

        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

struct BitHabitShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor = .green

    @AppShortcutsBuilder
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogHabitByNameIntent(),
            phrases: [
                "Log \(\.$habitName) in \(.applicationName)",
                "Check in \(\.$habitName) with \(.applicationName)",
                "Track a habit in \(.applicationName)"
            ],
            shortTitle: "Log Habit",
            systemImageName: "checkmark.square.fill"
        )
    }
}
