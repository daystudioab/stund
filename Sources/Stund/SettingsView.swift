import SwiftUI
import ServiceManagement
import StundKit

struct SettingsView: View {
    @EnvironmentObject private var store: Store

    @State private var senderName = ""
    @State private var senderDetails = ""
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchError: String?

    @State private var harvestAccount = ""
    @State private var harvestToken = ""
    @State private var importing = false
    @State private var importMessage: String?
    @State private var importFailed = false

    var body: some View {
        Form {
            Section("Avsändare på tidsrapporten") {
                TextField("Företag", text: $senderName)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Adress, organisationsnummer och liknande. En uppgift per rad.").font(.caption).foregroundColor(.secondary)
                    TextEditor(text: $senderDetails)
                        .font(.body)
                        .frame(height: 70)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.3)))
                }
            }

            Section("Allmänt") {
                Toggle("Starta Stund när jag loggar in", isOn: $launchAtLogin)
                if let launchError {
                    Text(launchError).font(.caption).foregroundColor(.red)
                }
                HStack {
                    Button("Visa datafilen i Finder") { NSWorkspace.shared.activateFileViewerSelecting([store.fileURL]) }
                    Button("Öppna mallmappen") { NSWorkspace.shared.open(Paths.templatesDir) }
                }
            }

            Section("Hämta historik från Harvest") {
                Text("Hämtar alla projekt och tidsposter från ditt Harvest-konto. Det går att köra flera gånger: poster som redan finns uppdateras i stället för att dubbleras. Konto-id och token skapar du på id.getharvest.com/developers. Token sparas inte i appen.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                TextField("Konto-id", text: $harvestAccount)
                SecureField("Personlig token", text: $harvestToken)
                HStack {
                    Button(importing ? "Hämtar…" : "Hämta från Harvest", action: runImport)
                        .disabled(importing || harvestAccount.trimmingCharacters(in: .whitespaces).isEmpty || harvestToken.trimmingCharacters(in: .whitespaces).isEmpty)
                    if importing { ProgressView().controlSize(.small) }
                }
                if let importMessage {
                    Text(importMessage).font(.callout).foregroundColor(importFailed ? .red : .primary).textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 480, minHeight: 520)
        .onAppear {
            senderName = store.data.settings.senderName
            senderDetails = store.data.settings.senderDetails
        }
        .onChange(of: senderName) { value in store.updateSettings { $0.senderName = value } }
        .onChange(of: senderDetails) { value in store.updateSettings { $0.senderDetails = value } }
        .onChange(of: launchAtLogin) { enabled in
            do {
                if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                launchError = nil
            } catch {
                launchError = "Det gick inte att ändra. Lägg appen i mappen Program och försök igen."
            }
        }
    }

    private func runImport() {
        importing = true
        importMessage = nil
        let account = harvestAccount, token = harvestToken
        Task { @MainActor in
            do {
                let items = try await HarvestImporter.fetchAll(accountId: account, token: token)
                let result = store.importHarvest(items)
                importFailed = false
                importMessage = "Klart. \(result.added) nya tidsposter, \(result.updated) uppdaterade och \(result.projects) nya projekt."
                harvestToken = ""
            } catch {
                importFailed = true
                importMessage = error.localizedDescription
            }
            importing = false
        }
    }
}
