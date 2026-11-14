import SwiftUI
import ServiceManagement
import StundKit

struct SettingsView: View {
    @EnvironmentObject private var store: Store

    @State private var senderName = ""
    @State private var senderDetails = ""
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchError: String?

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

        }
        .formStyle(.grouped)
        .frame(minWidth: 480, minHeight: 360)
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

}
