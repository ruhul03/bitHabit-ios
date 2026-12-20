import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.dismiss) private var dismiss

    @State private var scriptURL: String = ""
    @State private var apiToken: String = ""
    @State private var theme: AppTheme = .system
    @State private var accentColorHex: String = "#22C55E"
    @State private var tileShape: TileShape = .rounded
    @State private var gridWeeks: Int = 20
    @State private var dailyCheckinEnabled: Bool = false
    @State private var dailyCheckinDate: Date = DateHelper.dateFromTimeString("21:00")
    @State private var privacyLockEnabled: Bool = false
    @State private var sheetURLString: String = ""
    @State private var newCategory: String = ""
    @State private var statusMessage: String?
    @State private var pingResultMessage: String?
    @State private var isTestingPing: Bool = false
    @State private var csvBackupURL: URL?
    @State private var jsonBackupURL: URL?
    @State private var showingImporter: Bool = false
    @State private var showingOnboarding: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("App & Widget Theme", selection: $theme) {
                        ForEach(AppTheme.allCases) { t in
                            Text(t.label).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: theme) { _, newValue in
                        guard newValue != store.settings.theme else { return }
                        var copy = store.settings
                        copy.theme = newValue
                        store.updateSettings(copy)
                    }

                    Picker("Grid Tile Style", selection: $tileShape) {
                        ForEach(TileShape.allCases) { s in
                            Text(s.label).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: tileShape) { _, newValue in
                        guard newValue != store.settings.tileShape else { return }
                        var copy = store.settings
                        copy.tileShape = newValue
                        store.updateSettings(copy)
                    }

                    Picker("Home Grid Range", selection: $gridWeeks) {
                        Text("12w").tag(12)
                        Text("20w").tag(20)
                        Text("26w").tag(26)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: gridWeeks) { _, newValue in
                        guard newValue != store.settings.gridWeeks else { return }
                        var copy = store.settings
                        copy.gridWeeks = newValue
                        store.updateSettings(copy)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("App Accent Color")
                            .font(.subheadline)
                        HStack(spacing: 12) {
                            ForEach(HabitPalette.appAccentOptions, id: \.hex) { opt in
                                Circle()
                                    .fill(Color(hex: opt.hex))
                                    .frame(width: 28, height: 28)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.primary, lineWidth: accentColorHex == opt.hex ? 2.5 : 0)
                                            .padding(-3)
                                    )
                                    .onTapGesture {
                                        accentColorHex = opt.hex
                                        var copy = store.settings
                                        copy.accentColorHex = opt.hex
                                        store.updateSettings(copy)
                                    }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    Text("Appearance")
                } footer: {
                    Text("OLED uses pure black backgrounds for dark mode. Applies across app and widgets.")
                }

                Section {
                    Toggle("Daily Check-In Reminder", isOn: $dailyCheckinEnabled)
                    if dailyCheckinEnabled {
                        DatePicker("Reminder Time", selection: $dailyCheckinDate, displayedComponents: .hourAndMinute)
                    }
                    Button("Save Reminder Settings") {
                        var copy = store.settings
                        copy.dailyCheckinEnabled = dailyCheckinEnabled
                        copy.dailyCheckinTime = DateHelper.timeString(from: dailyCheckinDate)
                        store.updateSettings(copy)
                        statusMessage = "Daily check-in reminder updated."
                    }
                } header: {
                    Text("Daily Check-In")
                }

                Section {
                    Toggle("Lock with Face ID / Passcode", isOn: $privacyLockEnabled)
                        .onChange(of: privacyLockEnabled) { _, newValue in
                            guard newValue != store.settings.privacyLockEnabled else { return }
                            var copy = store.settings
                            copy.privacyLockEnabled = newValue
                            store.updateSettings(copy)
                        }
                } header: {
                    Text("Privacy")
                }

                Section {
                    if store.isVacationActive {
                        HStack {
                            Text("Paused through \(DateHelper.displayString(from: store.settings.vacationModeUntil))")
                                .font(.subheadline)
                            Spacer()
                            Button("Resume") {
                                store.endVacationMode()
                                statusMessage = "Vacation Mode ended."
                            }
                            .buttonStyle(.bordered)
                        }
                    } else {
                        Menu("Pause All Habits (Rest Days)") {
                            Button("Pause Today Only") {
                                store.activateVacationMode(days: 1)
                                statusMessage = "All habits marked rest for today."
                            }
                            Button("Pause 3 Days") {
                                store.activateVacationMode(days: 3)
                                statusMessage = "Vacation Mode active for 3 days."
                            }
                            Button("Pause 7 Days") {
                                store.activateVacationMode(days: 7)
                                statusMessage = "Vacation Mode active for 7 days."
                            }
                        }
                    }
                } header: {
                    Text("Vacation Mode")
                } footer: {
                    Text("Marks rest days across all active habits so travel or sick days won't break your streaks.")
                }

                Section {
                    ForEach(store.settings.categories, id: \.self) { cat in
                        HStack {
                            Text(cat)
                            Spacer()
                            if store.settings.categories.count > 1 {
                                Button(role: .destructive) {
                                    store.removeCategory(cat)
                                } label: {
                                    Image(systemName: "minus.circle")
                                }
                            }
                        }
                    }
                    HStack {
                        TextField("New category...", text: $newCategory)
                        Button("Add") {
                            store.addCategory(newCategory)
                            newCategory = ""
                        }
                        .disabled(newCategory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                } header: {
                    Text("Categories")
                }

                Section("Backup & Export") {
                    if let csvBackupURL {
                        ShareLink(item: csvBackupURL) {
                            Label("Export Logs as CSV", systemImage: "tablecells")
                        }
                    }
                    if let jsonBackupURL {
                        ShareLink(item: jsonBackupURL) {
                            Label("Export Full Backup (JSON)", systemImage: "doc.text")
                        }
                    }
                    Button {
                        showingImporter = true
                    } label: {
                        Label("Restore from JSON Backup", systemImage: "arrow.down.doc")
                    }
                    Button {
                        showingOnboarding = true
                    } label: {
                        Label("Open Setup Walkthrough", systemImage: "sparkles")
                    }
                    if store.habits.isEmpty {
                        Button {
                            store.loadDemoHabits()
                            statusMessage = "Loaded 4 starter habits!"
                        } label: {
                            Label("Load Demo Habits", systemImage: "wand.and.stars")
                        }
                    }
                }

                Section {
                    Label("Say \"Hey Siri, log Read in BitHabit\"", systemImage: "mic.fill")
                        .font(.subheadline)
                    Text("To auto-log Apple Health metrics (Steps, Workouts, Sleep) for free without paid Apple entitlements, open Apple Shortcuts -> Automation -> run BitHabit's \"Log Habit\" action.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Siri & Apple Health Automations")
                }

                Section {
                    TextField("Apps Script Web App URL", text: $scriptURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    SecureField("API Token", text: $apiToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Google Sheet Link (optional, quick open)", text: $sheetURLString)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .onSubmit { saveSheetLinkIfChanged() }

                    if let url = URL(string: sheetURLString), !sheetURLString.isEmpty {
                        Link(destination: url) {
                            Label("Open Raw Google Sheet", systemImage: "arrow.up.right.square")
                        }
                    }

                    HStack {
                        Button("Save & Sync") {
                            saveSheetLinkIfChanged()
                            let cfg = APIConfig(scriptURL: scriptURL, apiToken: apiToken)
                            store.saveAPIConfig(cfg)
                            Task {
                                await store.syncFromCloud()
                                statusMessage = store.lastError == nil
                                    ? "Synced successfully with Google Sheets!"
                                    : store.lastError
                            }
                        }
                        .fontWeight(.semibold)

                        Spacer()

                        Button {
                            testConnection()
                        } label: {
                            if isTestingPing {
                                ProgressView()
                            } else {
                                Text("Test Ping")
                            }
                        }
                        .buttonStyle(.bordered)
                    }

                    HStack(spacing: 12) {
                        Button("Copy Script URL") {
                            UIPasteboard.general.string = scriptURL
                            statusMessage = "Copied Script URL for widget setup."
                        }
                        .font(.caption)
                        .buttonStyle(.bordered)

                        Button("Copy Token") {
                            UIPasteboard.general.string = apiToken
                            statusMessage = "Copied API Token for widget setup."
                        }
                        .font(.caption)
                        .buttonStyle(.bordered)
                    }

                    if let synced = store.lastSyncedAt {
                        Text("Last synced: \(synced.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if !store.pendingOps.isEmpty {
                        HStack {
                            Text("\(store.pendingOps.count) queued offline operation(s)")
                                .font(.caption)
                                .foregroundStyle(.orange)
                            Spacer()
                            Button("Clear Queue", role: .destructive) {
                                store.clearPendingQueue()
                            }
                            .font(.caption)
                        }
                    }

                    if let pingResultMessage {
                        Text(pingResultMessage)
                            .font(.caption)
                            .foregroundStyle(pingResultMessage.hasPrefix("Connected") ? Color.green : Color.red)
                    }

                    if let statusMessage {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(store.lastError == nil ? Color.green : Color.red)
                    }
                } header: {
                    Text("Google Sheets Database")
                } footer: {
                    Text("Paste your deployed Google Apps Script Web App URL and API_TOKEN. Offline changes queue automatically and sync when back online.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                scriptURL = store.apiConfig.scriptURL
                apiToken = store.apiConfig.apiToken
                theme = store.settings.theme
                accentColorHex = store.settings.accentColorHex
                tileShape = store.settings.tileShape
                gridWeeks = store.settings.gridWeeks
                dailyCheckinEnabled = store.settings.dailyCheckinEnabled
                dailyCheckinDate = DateHelper.dateFromTimeString(store.settings.dailyCheckinTime)
                privacyLockEnabled = store.settings.privacyLockEnabled
                sheetURLString = store.settings.sheetURL
                csvBackupURL = store.exportCSVFileURL()
                jsonBackupURL = store.exportJSONFileURL()
            }
            .sheet(isPresented: $showingOnboarding) {
                OnboardingView()
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleRestore(result)
            }
        }
    }

    private func handleRestore(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                try store.restoreFromJSONData(data)
                csvBackupURL = store.exportCSVFileURL()
                jsonBackupURL = store.exportJSONFileURL()
                statusMessage = "Restored backup successfully!"
            } catch {
                statusMessage = "Restore failed: \(error.localizedDescription)"
            }
        case .failure(let err):
            statusMessage = err.localizedDescription
        }
    }

    private func saveSheetLinkIfChanged() {
        let trimmed = sheetURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != store.settings.sheetURL else { return }
        var copy = store.settings
        copy.sheetURL = trimmed
        store.updateSettings(copy)
    }

    private func testConnection() {
        let cfg = APIConfig(scriptURL: scriptURL, apiToken: apiToken)
        guard cfg.isValid else {
            pingResultMessage = "Enter a valid Apps Script URL and API Token first."
            return
        }
        isTestingPing = true
        pingResultMessage = nil
        let start = Date()
        Task {
            defer { isTestingPing = false }
            do {
                _ = try await SheetsClient(config: cfg).ping()
                let ms = Int(Date().timeIntervalSince(start) * 1000)
                pingResultMessage = "Connected (\(ms) ms)"
            } catch {
                pingResultMessage = error.localizedDescription
            }
        }
    }
}
