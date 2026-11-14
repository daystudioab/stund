import SwiftUI
import StundKit

/// Textfält som sparar när man trycker retur eller lämnar fältet, inte vid varje tangenttryck.
struct CommitField: View {
    let placeholder: String
    let value: String
    let onCommit: (String) -> Void

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.roundedBorder)
            .focused($focused)
            .onAppear { text = value }
            .onChange(of: value) { text = $0 }
            .onSubmit(commit)
            .onChange(of: focused) { isFocused in
                if !isFocused { commit() }
            }
    }

    private func commit() {
        if text != value { onCommit(text) }
    }
}

enum RateText {
    static func string(_ rate: Double?) -> String {
        guard let rate else { return "" }
        return rate == rate.rounded() ? String(Int(rate)) : String(rate).replacingOccurrences(of: ".", with: ",")
    }

    /// Tom text ger inget pris. Ogiltig text ger nil i `valid`.
    static func parse(_ text: String) -> (valid: Bool, rate: Double?) {
        let cleaned = text.replacingOccurrences(of: "kr", with: "").replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{00a0}", with: "").replacingOccurrences(of: ",", with: ".")
        if cleaned.isEmpty { return (true, nil) }
        guard let value = Double(cleaned), value >= 0, value.isFinite else { return (false, nil) }
        return (true, value)
    }
}

struct ProjectsView: View {
    @EnvironmentObject private var store: Store
    @State private var newClient = ""
    @State private var newName = ""
    @State private var newRate = ""

    private var canAdd: Bool {
        !newClient.trimmingCharacters(in: .whitespaces).isEmpty && !newName.trimmingCharacters(in: .whitespaces).isEmpty && RateText.parse(newRate).valid
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.data.projects.isEmpty {
                VStack(spacing: 8) {
                    Text("Inga projekt ännu").font(.headline)
                    Text("Lägg till ett här nedanför, eller hämta projekt och historik från Harvest under Inställningar.")
                        .multilineTextAlignment(.center)
                        .foregroundColor(.secondary)
                }
                .padding(40)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(store.sortedClients) { client in
                        Section {
                            ForEach(store.projects(forClient: client.id)) { project in
                                ProjectRow(project: project)
                            }
                        } header: {
                            CommitField(placeholder: "Kund", value: client.name) { name in
                                let trimmed = name.trimmingCharacters(in: .whitespaces)
                                if !trimmed.isEmpty { store.renameClient(client.id, to: trimmed) }
                            }
                            .font(.headline)
                            .frame(maxWidth: 260)
                        }
                    }
                }
            }

            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("Nytt projekt").font(.headline)
                HStack {
                    TextField("Kund", text: $newClient).textFieldStyle(.roundedBorder)
                    TextField("Projekt", text: $newName).textFieldStyle(.roundedBorder).onSubmit(add)
                    TextField("Timpris", text: $newRate).textFieldStyle(.roundedBorder).frame(width: 80).onSubmit(add)
                    Button("Lägg till", action: add)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canAdd)
                }
                Text("Timpriset anges i kronor exklusive moms. Lämna tomt om projektet inte debiteras per timme.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(14)
        }
        .frame(minWidth: 560, minHeight: 420)
    }

    private func add() {
        guard canAdd else { return }
        store.addProject(clientName: newClient, name: newName, rate: RateText.parse(newRate).rate)
        newName = ""
        newRate = ""
    }
}

struct ProjectRow: View {
    @EnvironmentObject private var store: Store
    let project: Project

    var body: some View {
        HStack(spacing: 10) {
            CommitField(placeholder: "Projekt", value: project.name) { name in
                let trimmed = name.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { return }
                var changed = project
                changed.name = trimmed
                store.updateProject(changed)
            }
            CommitField(placeholder: "Timpris", value: RateText.string(project.rate)) { text in
                let parsed = RateText.parse(text)
                guard parsed.valid else { return }
                var changed = project
                changed.rate = parsed.rate
                store.updateProject(changed)
            }
            .frame(width: 80)
            .help("Timpris i kronor exkl. moms. Gäller nya tidsposter.")
            Toggle("Arkiverat", isOn: Binding(get: { project.archived }, set: { value in
                var changed = project
                changed.archived = value
                store.updateProject(changed)
            }))
            .toggleStyle(.checkbox)
            Button {
                store.deleteProject(project.id)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .disabled(store.hasEntries(projectId: project.id))
            .help(store.hasEntries(projectId: project.id) ? "Projektet har tidsposter. Arkivera det i stället." : "Ta bort projektet")
        }
        .padding(.vertical, 2)
    }
}
