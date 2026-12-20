import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.dismiss) private var dismiss

    @State private var scriptURL: String = ""
    @State private var apiToken: String = ""
    @State private var theme: AppTheme = .system
    @State private var tileShape: TileShape = .rounded
    @State private var dailyCheckinEnabled: Bool = false
    @State private var dailyCheckinDate: Date = DateHelper.dateFromTimeString("21:00")
    @State private var privacyLockEnabled: Bool = false
    @State private var newCategory: String = ""
    @State private var statusMessage: String?
    @State private var csvBackupURL: URL?
    @State private var jsonBackupURL: URL?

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
                        var copy = store.settings
                        copy.tileShape = newValue
                        store.updateSettings(copy)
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
                            var copy = store.settings
                            copy.privacyLockEnabled = newValue
                            store.updateSettings(copy)
                        }
                } header: {
                    Text("Privacy")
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
                }

                Section {
                    TextField("Apps Script Web App URL", text: $scriptURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    SecureField("API Token", text: $apiToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("Save & Sync Google Sheet") {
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

                    if let statusMessage {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(store.lastError == nil ? .green : .red)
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
                tileShape = store.settings.tileShape
                dailyCheckinEnabled = store.settings.dailyCheckinEnabled
                dailyCheckinDate = DateHelper.dateFromTimeString(store.settings.dailyCheckinTime)
                privacyLockEnabled = store.settings.privacyLockEnabled
                csvBackupURL = store.exportCSVFileURL()
                jsonBackupURL = store.exportJSONFileURL()
            }
        }
    }
}
