import SwiftUI

@MainActor
struct SettingsView: View {
    @Environment(GameModel.self) private var model
    @AppStorage(AppKeys.haptics) private var hapticsOn = true
    @AppStorage(AppKeys.reminderOn) private var reminderOn = false
    @AppStorage(AppKeys.reminderHour) private var reminderHour = 8
    @AppStorage(AppKeys.reminderMinute) private var reminderMinute = 0

    @State private var reminderTime = Date()
    @State private var showRemoveAds = false

    var body: some View {
        Form {
            Section {
                if model.store.hasRemoveAds {
                    Label("Ads removed. Thank you!", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(Palette.correct)
                } else {
                    Button {
                        showRemoveAds = true
                    } label: {
                        HStack {
                            Text("Remove Ads")
                            Spacer()
                            if let price = model.store.removeAdsProduct?.displayPrice {
                                Text(price)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Button {
                    Task { await model.store.restorePurchases() }
                } label: {
                    HStack {
                        Text("Restore Purchases")
                        if model.store.isRestoring {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(model.store.isRestoring)
                if let error = model.store.lastError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Purchases")
            }

            Section {
                Toggle("Haptics", isOn: $hapticsOn)
            } header: {
                Text("Play")
            }

            Section {
                Toggle("Daily reminder", isOn: $reminderOn)
                if reminderOn {
                    DatePicker("Time", selection: $reminderTime, displayedComponents: .hourAndMinute)
                }
            } header: {
                Text("Reminder")
            } footer: {
                Text("A gentle nudge when the new verse is ready.")
            }

            Section {
                Link("Privacy policy", destination: Links.privacyPolicy)
                Link("Contact", destination: Links.contact)
                LabeledContent("Version", value: appVersion)
            } header: {
                Text("About")
            }
        }
        .navigationTitle("Settings")
        .sheet(isPresented: $showRemoveAds) {
            RemoveAdsView()
        }
        .onAppear {
            reminderTime = Calendar.current.date(bySettingHour: reminderHour, minute: reminderMinute, second: 0, of: Date()) ?? Date()
        }
        .onChange(of: reminderOn) { _, isOn in
            if isOn {
                Task { await enableReminder() }
            } else {
                Reminders.cancel()
            }
        }
        .onChange(of: reminderTime) { _, time in
            let components = Calendar.current.dateComponents([.hour, .minute], from: time)
            reminderHour = components.hour ?? 8
            reminderMinute = components.minute ?? 0
            if reminderOn {
                Reminders.schedule(hour: reminderHour, minute: reminderMinute)
            }
        }
        .overlay(alignment: .top) { MessageToast() }
    }

    private func enableReminder() async {
        UserDefaults.standard.set(true, forKey: AppKeys.reminderOffered)
        let granted = await Reminders.requestPermission()
        if granted {
            Reminders.schedule(hour: reminderHour, minute: reminderMinute)
        } else {
            reminderOn = false
            model.message = "Notifications are off. You can turn them on in iOS Settings."
        }
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }
}
