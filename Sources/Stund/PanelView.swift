import SwiftUI
import StundKit

struct PanelActions {
    var openTimes: () -> Void
    var openReport: () -> Void
    var openProjects: () -> Void
    var openSettings: () -> Void
    var quit: () -> Void
}

/// Panelen som fälls ut från menyraden.
struct PanelView: View {
    static let size = CGSize(width: 380, height: 540)

    @EnvironmentObject private var store: Store
    let actions: PanelActions

    @State private var day = Day.string(from: Date())
    @State private var draftProject = ""
    @State private var draftComment = ""
    @State private var draftTime = ""
    @State private var editing: String?

    /// Valt projekt i "ny tid", med senast använda projekt som utgångsläge.
    private var selectedProject: String {
        let active = store.activeProjects
        if active.contains(where: { $0.id == draftProject }) { return draftProject }
        if let last = store.data.entries.max(by: { $0.updatedAt < $1.updatedAt }), active.contains(where: { $0.id == last.projectId }) { return last.projectId }
        return active.first?.id ?? ""
    }

    private var draftSeconds: Int? { TimeText.parse(draftTime) }
    private var isToday: Bool { day == store.today }
    private var canAdd: Bool {
        if selectedProject.isEmpty { return false }
        if draftTime.trimmingCharacters(in: .whitespaces).isEmpty { return isToday }
        return draftSeconds != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.activeProjects.isEmpty {
                emptyState
            } else {
                newEntry
                Divider()
                dayHeader
                Divider()
                entryList
            }
            Divider()
            footer
        }
        .frame(width: PanelView.size.width, height: PanelView.size.height)
    }

    // MARK: Ny tid

    private var newEntry: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Projekt", selection: Binding(get: { selectedProject }, set: { draftProject = $0 })) {
                ForEach(store.activeProjects) { project in
                    Text(projectLabel(project)).tag(project.id)
                }
            }
            .labelsHidden()

            HStack(spacing: 8) {
                TextField("Kommentar", text: $draftComment)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addDraft)
                TextField("0:00", text: $draftTime)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 58)
                    .onSubmit(addDraft)
                    .help("Lämna tomt för att starta klockan. Skriv en tid, t.ex. 1:30 eller 1,5, för att lägga in den direkt.")
                Button(action: addDraft) {
                    Image(systemName: draftTime.trimmingCharacters(in: .whitespaces).isEmpty ? "play.fill" : "plus")
                        .frame(width: 18, height: 16)
                }
                .disabled(!canAdd)
                .help(isToday ? "Starta klockan" : "Skriv en tid för att lägga in den på den valda dagen")
            }
        }
        .padding(12)
    }

    private func addDraft() {
        guard canAdd else { return }
        if draftTime.trimmingCharacters(in: .whitespaces).isEmpty {
            store.start(projectId: selectedProject, comment: draftComment)
        } else if let seconds = draftSeconds {
            store.addEntry(projectId: selectedProject, date: day, seconds: seconds, comment: draftComment)
        }
        draftComment = ""
        draftTime = ""
    }

    private func projectLabel(_ project: Project) -> String {
        let client = store.clientName(forProject: project.id)
        return client.isEmpty ? project.name : "\(client) – \(project.name)"
    }

    // MARK: Dagen

    private var dayHeader: some View {
        HStack(spacing: 6) {
            Button { day = Day.offset(day, by: -1) } label: { Image(systemName: "chevron.left") }
                .buttonStyle(.borderless)
            Text(isToday ? "Idag" : Day.label(day))
                .font(.system(size: 13, weight: .semibold))
                .frame(minWidth: 84)
            Button { day = Day.offset(day, by: 1) } label: { Image(systemName: "chevron.right") }
                .buttonStyle(.borderless)
            if !isToday {
                Button("Idag") { day = store.today }
                    .buttonStyle(.link)
            }
            Spacer()
            TimelineView(.periodic(from: Date(), by: 1)) { _ in
                Text(TimeText.clock(store.totalSeconds(on: day)))
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var entryList: some View {
        let entries = store.entries(on: day)
        return ScrollView {
            if entries.isEmpty {
                Text(isToday ? "Ingen tid idag ännu." : "Ingen tid den här dagen.")
                    .foregroundColor(.secondary)
                    .padding(.top, 40)
            } else {
                VStack(spacing: 0) {
                    ForEach(entries) { entry in
                        EntryRow(entry: entry, editing: $editing)
                        Divider().padding(.leading, 12)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "clock").font(.system(size: 34)).foregroundColor(.secondary)
            Text("Lägg till ditt första projekt").font(.headline)
            Text("Sedan startar du klockan härifrån eller med play-knappen i menyraden.")
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
                .padding(.horizontal, 40)
            Button("Kunder och projekt…", action: actions.openProjects)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        HStack {
            Button("Tider…", action: actions.openTimes)
                .help("Lägg till, ändra och ta bort tider")
            Button("Rapport…", action: actions.openReport)
            Button("Projekt…", action: actions.openProjects)
            Spacer()
            Menu {
                Button("Inställningar…", action: actions.openSettings)
                Divider()
                Button("Avsluta Stund", action: actions.quit)
            } label: {
                Image(systemName: "gearshape")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(10)
    }
}

/// En tidspost i listan, med klocka, start/stopp och redigering.
struct EntryRow: View {
    @EnvironmentObject private var store: Store
    let entry: TimeEntry
    @Binding var editing: String?

    var body: some View {
        if editing == entry.id {
            EntryEditor(entry: entry) { editing = nil }
        } else {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    (Text(store.project(entry.projectId)?.name ?? "Okänt projekt").font(.system(size: 13, weight: .semibold))
                        + Text("  " + store.clientName(forProject: entry.projectId)).font(.system(size: 12)).foregroundColor(.secondary))
                        .lineLimit(1)
                    if !entry.comment.isEmpty {
                        Text(entry.comment)
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                TimelineView(.periodic(from: Date(), by: 1)) { _ in
                    Text(entry.isRunning ? TimeText.clockWithSeconds(store.seconds(of: entry)) : TimeText.clock(entry.seconds))
                        .font(.system(size: 13, weight: entry.isRunning ? .semibold : .regular).monospacedDigit())
                        .foregroundColor(entry.isRunning ? Color.accentColor : Color.primary)
                }
                Button {
                    if entry.isRunning { store.stop() } else { store.resume(entry.id) }
                } label: {
                    Image(systemName: entry.isRunning ? "stop.fill" : "play.fill").frame(width: 16)
                }
                .buttonStyle(.borderless)
                .help(entry.isRunning ? "Stoppa" : "Fortsätt")
                Menu {
                    Button("Redigera") { editing = entry.id }
                    Button("Ta bort", role: .destructive) { store.deleteEntry(entry.id) }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(entry.isRunning ? Color.accentColor.opacity(0.08) : Color.clear)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { editing = entry.id }
        }
    }
}

struct EntryEditor: View {
    @EnvironmentObject private var store: Store
    let entry: TimeEntry
    let done: () -> Void

    @State private var projectId: String
    @State private var comment: String
    @State private var time: String
    @State private var date: Date

    init(entry: TimeEntry, done: @escaping () -> Void) {
        self.entry = entry
        self.done = done
        _projectId = State(initialValue: entry.projectId)
        _comment = State(initialValue: entry.comment)
        _time = State(initialValue: "")
        _date = State(initialValue: Day.date(from: entry.date) ?? Date())
    }

    private var choices: [Project] {
        var list = store.activeProjects
        if !list.contains(where: { $0.id == entry.projectId }), let current = store.project(entry.projectId) { list.append(current) }
        return list
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Projekt", selection: $projectId) {
                ForEach(choices) { project in
                    let client = store.clientName(forProject: project.id)
                    Text(client.isEmpty ? project.name : "\(client) – \(project.name)").tag(project.id)
                }
            }
            .labelsHidden()
            TextField("Kommentar", text: $comment)
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)
            HStack {
                DatePicker("Datum", selection: $date, displayedComponents: .date)
                    .labelsHidden()
                TextField("1:30", text: $time)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 64)
                    .onSubmit(save)
                Spacer()
                Button("Avbryt", action: done)
                    .keyboardShortcut(.cancelAction)
                Button("Spara", action: save)
                    .disabled(TimeText.parse(time) == nil)
            }
        }
        .padding(12)
        .background(Color.secondary.opacity(0.08))
        .onAppear { time = TimeText.clock(store.seconds(of: entry)) }
    }

    private func save() {
        guard let seconds = TimeText.parse(time) else { return }
        // Har tiden inte ändrats i fältet behålls sekunderna exakt.
        let current = store.seconds(of: entry)
        let unchanged = TimeText.clock(current) == TimeText.clock(seconds) && seconds % 60 == 0
        store.updateEntry(entry.id, projectId: projectId, date: Day.string(from: date), seconds: unchanged ? current : seconds, comment: comment)
        done()
    }
}
