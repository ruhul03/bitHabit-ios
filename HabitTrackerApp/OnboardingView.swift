import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.dismiss) private var dismiss

    @State private var page: Int = 0
    @State private var selectedTemplates: Set<String> = ["Drink Water", "Read", "Meditate"]
    @State private var scriptURL: String = ""
    @State private var apiToken: String = ""
    @State private var pingMessage: String?
    @State private var isPinging: Bool = false
    @State private var dailyCheckinEnabled: Bool = true
    @State private var dailyCheckinDate: Date = DateHelper.dateFromTimeString("21:00")

    var body: some View {
        NavigationStack {
            TabView(selection: $page) {
                welcomePage.tag(0)
                sheetsSetupPage.tag(1)
                remindersPage.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Skip") { dismiss() }
                }
            }
            .onAppear {
                scriptURL = store.apiConfig.scriptURL
                apiToken = store.apiConfig.apiToken
                dailyCheckinEnabled = store.settings.dailyCheckinEnabled
                dailyCheckinDate = DateHelper.dateFromTimeString(store.settings.dailyCheckinTime)
            }
        }
    }

    private var welcomePage: some View {
        VStack(spacing: 18) {
            Image(systemName: "square.grid.3x3.fill")
                .font(.system(size: 54))
                .foregroundStyle(Color(hex: store.settings.accentColorHex))
                .padding(.top, 16)

            Text("Welcome to BitHabit")
                .font(.title.bold())
            Text("Pick a few starter habits to track right away, or start blank.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            VStack(spacing: 8) {
                ForEach(HabitTemplate.presets) { tpl in
                    let isSelected = selectedTemplates.contains(tpl.name)
                    Button {
                        if isSelected { selectedTemplates.remove(tpl.name) }
                        else { selectedTemplates.insert(tpl.name) }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: tpl.icon)
                                .foregroundStyle(Color(hex: tpl.colorHex))
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(tpl.name).font(.subheadline.weight(.semibold))
                                Text(tpl.stackingCue).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isSelected ? Color.green : Color.secondary)
                        }
                        .padding(12)
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)

            Spacer()

            Button {
                withAnimation { page = 1 }
            } label: {
                Text("Continue")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
    }

    private var sheetsSetupPage: some View {
        VStack(spacing: 16) {
            Image(systemName: "tablecells.badge.ellipsis")
                .font(.system(size: 48))
                .foregroundStyle(.green)
                .padding(.top, 16)

            Text("Free Google Sheets Sync")
                .font(.title2.bold())

            Text("1. Open your Sheet → Extensions → Apps Script\n2. Paste backend/Code.gs & run setupDatabase()\n3. Deploy as Web App & paste URL + API_TOKEN below")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .padding(12)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal)

            VStack(spacing: 10) {
                TextField("Apps Script Web App URL", text: $scriptURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)

                SecureField("API Token", text: $apiToken)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)

                Button {
                    testPing()
                } label: {
                    if isPinging {
                        ProgressView()
                    } else {
                        Label("Test Connection", systemImage: "bolt.horizontal.circle")
                    }
                }
                .buttonStyle(.bordered)

                if let pingMessage {
                    Text(pingMessage)
                        .font(.caption)
                        .foregroundStyle(pingMessage.hasPrefix("Connected") ? Color.green : Color.red)
                }
            }
            .padding(.horizontal)

            Spacer()

            HStack(spacing: 12) {
                Button("Skip for Now") {
                    withAnimation { page = 2 }
                }
                .buttonStyle(.bordered)

                Button {
                    let cfg = APIConfig(scriptURL: scriptURL, apiToken: apiToken)
                    if cfg.isValid { store.saveAPIConfig(cfg) }
                    withAnimation { page = 2 }
                } label: {
                    Text("Next")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
    }

    private var remindersPage: some View {
        VStack(spacing: 18) {
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 50))
                .foregroundStyle(.orange)
                .padding(.top, 16)

            Text("Daily Check-In")
                .font(.title2.bold())
            Text("Get a gentle daily reminder to wrap up any remaining habits.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            VStack(spacing: 12) {
                Toggle("Daily Check-In Reminder", isOn: $dailyCheckinEnabled)
                if dailyCheckinEnabled {
                    DatePicker("Time", selection: $dailyCheckinDate, displayedComponents: .hourAndMinute)
                }
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal)

            Spacer()

            Button {
                finishOnboarding()
            } label: {
                Text("Start Tracking")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
    }

    private func testPing() {
        let cfg = APIConfig(scriptURL: scriptURL, apiToken: apiToken)
        guard cfg.isValid else {
            pingMessage = "Enter a valid URL and API Token first."
            return
        }
        isPinging = true
        pingMessage = nil
        let start = Date()
        Task {
            defer { isPinging = false }
            do {
                _ = try await SheetsClient(config: cfg).ping()
                let ms = Int(Date().timeIntervalSince(start) * 1000)
                pingMessage = "Connected (\(ms) ms)"
            } catch {
                pingMessage = error.localizedDescription
            }
        }
    }

    private func finishOnboarding() {
        if store.habits.isEmpty {
            let chosen = HabitTemplate.presets.filter { selectedTemplates.contains($0.name) }
            for tpl in chosen {
                let habit = Habit(
                    name: tpl.name,
                    description: tpl.description,
                    icon: tpl.icon,
                    colorHex: tpl.colorHex,
                    mode: tpl.mode,
                    trackingType: tpl.trackingType,
                    unit: tpl.unit,
                    dailyTarget: tpl.dailyTarget,
                    category: tpl.category,
                    timeOfDay: tpl.timeOfDay,
                    stackingCue: tpl.stackingCue
                )
                store.saveHabit(habit)
            }
        }

        var copy = store.settings
        copy.dailyCheckinEnabled = dailyCheckinEnabled
        copy.dailyCheckinTime = DateHelper.timeString(from: dailyCheckinDate)
        store.updateSettings(copy)

        if store.apiConfig.isValid {
            Task { await store.syncFromCloud() }
        }
        dismiss()
    }
}
