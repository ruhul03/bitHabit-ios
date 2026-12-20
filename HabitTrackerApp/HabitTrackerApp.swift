import SwiftUI

@main
struct HabitTrackerApp: App {
    @UIApplicationDelegateAdaptor(BitHabitAppDelegate.self) private var appDelegate
    @StateObject private var store = HabitStore.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ZStack {
                TabView {
                    HomeView()
                        .tabItem {
                            Label("Habits", systemImage: "square.grid.3x3.fill")
                        }

                    StatsView()
                        .tabItem {
                            Label("Insights", systemImage: "chart.bar.xaxis")
                        }
                }
                .environmentObject(store)

                if store.settings.privacyLockEnabled && !store.isUnlocked {
                    PrivacyLockView {
                        Task { await store.authenticate() }
                    }
                    .transition(.opacity)
                }
            }
            .tint(Color(hex: store.settings.accentColorHex))
            .preferredColorScheme(store.settings.theme.colorScheme)
            .task {
                if store.settings.privacyLockEnabled && !store.isUnlocked {
                    await store.authenticate()
                }
                await store.syncFromCloud()
            }
            .onChange(of: scenePhase) { _, newPhase in
                switch newPhase {
                case .active:
                    Task {
                        if store.settings.privacyLockEnabled && !store.isUnlocked {
                            await store.authenticate()
                        }
                        await store.syncFromCloud()
                    }
                case .background:
                    store.lockIfNeeded()
                default:
                    break
                }
            }
        }
    }
}

private struct PrivacyLockView: View {
    let onUnlock: () -> Void

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(.green)
                Text("BitHabit Locked")
                    .font(.title2.weight(.bold))
                Text("Authenticate with Face ID or Passcode to view your habits and notes.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 36)
                Button(action: onUnlock) {
                    Label("Unlock", systemImage: "faceid")
                        .fontWeight(.semibold)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .onAppear(perform: onUnlock)
    }
}
