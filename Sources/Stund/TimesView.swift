import SwiftUI
import StundKit

/// Fönstret "Tider": lägg till, ändra och ta bort tidsposter för hand.
struct TimesView: View {
    @EnvironmentObject private var store: Store

    @State private var period: ReportPeriod = .thisMonth
    @State private var customFrom = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    @State private var customTo = Date()
    @State private var projectId = ""
    @State private var form: EntryFormTarget?
    @State private var deleting: TimeEntry?

    private var range: (from: String, to: String) {
        if let r = period.range(today: Date()) { return (Day.string(from: r.from), Day.string(from: r.to)) }
        let a = Day.string(from: customFrom), b = Day.string(from: customTo)
        return a <= b ? (a, b) : (b, a)
    }

    private var entries: [TimeEntry] {
        let r = range
        return store.entries(from: r.from, to: r.to, projectId: projectId.isEmpty ? nil : projectId)
    }

    /// Dagar med poster, senaste dagen först.
    private var days: [(day: String, entries: [TimeEntry])] {
        Dictionary(grouping: entries, by: { $0.date })
            .map { (day: $0.key, entries: $0.value.sorted { $0.createdAt < $1.createdAt }) }
            .sorted { $0.day > $1.day }
    }

    private var allProjects: [Project] {
        store.data.projects.sorted {
            let a = store.clientName(forProject: $0.id), b = store.clientName(forProject: $1.id)
            if a != b { return a.localizedStandardCompare(b) == .orderedAscending }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if store.activeProjects.isEmpty && store.data.entries.isEmpty {
                message("Lägg till ett projekt först", "Det gör du under Projekt… i panelen i menyraden.")
            } else if entries.isEmpty {
                message("Inga tider i urvalet", "Välj en annan period eller lägg till en tid.")
            } else {
                List {
                    ForEach(days, id: \.day) { group in
                        Section {
                            ForEach(group.entries) { entry in
                                TimesRow(entry: entry, edit: { form = EntryFormTarget(entry: entry) }, delete: { deleting = entry })
                            }
                        } header: {
                            HStack {
                                Text(Day.label(group.day) + (group.day == store.today ? " · idag" : ""))
                                Spacer()
                                Text(TimeText.clock(group.entries.reduce(0) { $0 + store.seconds(of: $1) }))
                                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .frame(minWidth: 620, minHeight: 440)
        .sheet(item: $form) { target in
            EntryFormView(entry: target.entry).environmentObject(store)
        }
        .alert("Ta bort tiden?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { entry in
            Button("Ta bort", role: .destructive) { store.deleteEntry(entry.id) }
            Button("Avbryt", role: .cancel) {}
        } message: { entry in
            Text("\(store.project(entry.projectId)?.name ?? "Posten"), \(Day.label(entry.date)), \(TimeText.clock(store.seconds(of: entry))). Det går inte att ångra.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Picker("Period", selection: $period) {
                    ForEach(ReportPeriod.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden()
                .frame(width: 200)
                Picker("Projekt", selection: $projectId) {
                    Text("Alla projekt").tag("")
                    ForEach(allProjects) { project in
                        Text(projectLabel(project)).tag(project.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 240)
                Spacer()
                Button {
                    form = EntryFormTarget(entry: nil)
                } label: {
                    Label("Lägg till tid", systemImage: "plus")
                }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(store.activeProjects.isEmpty)
            }
            HStack(spacing: 10) {
                if period == .custom {
                    DatePicker("Från", selection: $customFrom, displayedComponents: .date)
                    DatePicker("Till", selection: $customTo, displayedComponents: .date)
                } else {
                    Text("\(range.from) – \(range.to)").foregroundColor(.secondary)
                }
                Spacer()
                Text("Summa \(TimeText.clock(entries.reduce(0) { $0 + store.seconds(of: $1) }))")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
            }
            .font(.callout)
        }
        .padding(14)
    }

    private func projectLabel(_ project: Project) -> String {
        let client = store.clientName(forProject: project.id)
        return client.isEmpty ? project.name : "\(client) – \(project.name)"
    }

    private func message(_ title: String, _ text: String) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.headline)
            Text(text).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Vad formuläret ska visa: en befintlig post, eller nil för en ny.
struct EntryFormTarget: Identifiable {
    let id = UUID()
    let entry: TimeEntry?
}

struct TimesRow: View {
    @EnvironmentObject private var store: Store
    let entry: TimeEntry
    let edit: () -> Void
    let delete: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                (Text(store.project(entry.projectId)?.name ?? "Okänt projekt").font(.system(size: 13, weight: .semibold))
                    + Text("  " + store.clientName(forProject: entry.projectId)).font(.system(size: 12)).foregroundColor(.secondary))
                    .lineLimit(1)
                if !entry.comment.isEmpty {
                    Text(entry.comment).font(.system(size: 12)).foregroundColor(.secondary)
                }
            }
            Spacer(minLength: 12)
            if entry.isRunning {
                Text("klockan går").font(.caption).foregroundColor(.accentColor)
            }
            TimelineView(.periodic(from: Date(), by: 1)) { _ in
                Text(TimeText.clock(store.seconds(of: entry)))
                    .font(.system(size: 13).monospacedDigit())
            }
            Button("Ändra", action: edit)
            Button(action: delete) {
                Image(systemName: "trash")
            }
            .help("Ta bort")
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: edit)
    }
}

/// Formulär för att lägga till eller ändra en tid.
struct EntryFormView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let entry: TimeEntry?

    @State private var projectId = ""
    @State private var date = Date()
    @State private var time = ""
    @State private var comment = ""

    private var choices: [Project] {
        var list = store.activeProjects
        if let entry, !list.contains(where: { $0.id == entry.projectId }), let current = store.project(entry.projectId) { list.append(current) }
        return list
    }

    private var seconds: Int? { TimeText.parse(time) }
    private var canSave: Bool { seconds != nil && !projectId.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(entry == nil ? "Lägg till tid" : "Ändra tid").font(.headline)
            Form {
                Picker("Projekt", selection: $projectId) {
                    ForEach(choices) { project in
                        let client = store.clientName(forProject: project.id)
                        Text(client.isEmpty ? project.name : "\(client) – \(project.name)").tag(project.id)
                    }
                }
                DatePicker("Datum", selection: $date, displayedComponents: .date)
                TextField("Tid", text: $time, prompt: Text("1:30"))
                    .onSubmit(save)
                TextField("Kommentar", text: $comment)
                    .onSubmit(save)
            }
            Text("Skriv tiden som 1:30, 1,5 eller 90m.")
                .font(.caption)
                .foregroundColor(time.isEmpty || seconds != nil ? .secondary : .red)
            HStack {
                Spacer()
                Button("Avbryt") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(entry == nil ? "Lägg till" : "Spara", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
        }
        .padding(20)
        .frame(width: 400)
        .onAppear {
            if let entry {
                projectId = entry.projectId
                date = Day.date(from: entry.date) ?? Date()
                time = TimeText.clock(store.seconds(of: entry))
                comment = entry.comment
            } else {
                let last = store.data.entries.max(by: { $0.updatedAt < $1.updatedAt })?.projectId
                projectId = choices.first { $0.id == last }?.id ?? choices.first?.id ?? ""
            }
        }
    }

    private func save() {
        guard canSave, let seconds else { return }
        let day = Day.string(from: date)
        if let entry {
            // Har tiden inte ändrats i fältet behålls sekunderna exakt.
            let current = store.seconds(of: entry)
            let unchanged = TimeText.clock(current) == TimeText.clock(seconds) && seconds % 60 == 0
            store.updateEntry(entry.id, projectId: projectId, date: day, seconds: unchanged ? current : seconds, comment: comment)
        } else {
            store.addEntry(projectId: projectId, date: day, seconds: seconds, comment: comment)
        }
        dismiss()
    }
}
