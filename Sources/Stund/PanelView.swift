import SwiftUI
import StundKit

struct PanelActions {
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
    @State private var editing: String?
    @State private var adding = false

    /// Valt projekt för nästa tid, med senast använda projekt som utgångsläge.
    private var selectedProject: String {
        let active = store.activeProjects
        if active.contains(where: { $0.id == draftProject }) { return draftProject }
        if let last = store.data.entries.max(by: { $0.updatedAt < $1.updatedAt }), active.contains(where: { $0.id == last.projectId }) { return last.projectId }
        return active.first?.id ?? ""
    }

    private var isToday: Bool { day == store.today }

    var body: some View {
        VStack(spacing: 10) {
            if store.activeProjects.isEmpty {
                emptyState
            } else {
                if let running = store.running {
                    runningCard(running)
                } else {
                    startRow
                }
                dayHeader
                listCard
            }
            footer
        }
        .padding(12)
        .frame(width: PanelView.size.width, height: PanelView.size.height)
        .background(Theme.soft)
        .preferredColorScheme(.light)
    }

    // MARK: Överst

    private func runningCard(_ entry: TimeEntry) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                MonoLabel(text: "Klockan går · " + store.clientName(forProject: entry.projectId))
                TimelineView(.periodic(from: Date(), by: 1)) { _ in
                    let seconds = store.seconds(of: entry)
                    (Text(TimeText.clock(seconds)).font(Theme.sum(52))
                        + Text(String(format: ":%02d", seconds % 60)).font(Theme.sum(28)).foregroundColor(Theme.faint))
                        .foregroundColor(Theme.fg)
                        .lineLimit(1)
                }
                Text(runningSubtitle(entry))
                    .font(Theme.ui(12.5))
                    .foregroundColor(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button { store.stop() } label: {
                Image(systemName: "stop.fill").font(.system(size: 18, weight: .semibold)).frame(width: 54, height: 54)
            }
            .buttonStyle(PrimaryButtonStyle(radius: 16))
            .help("Stoppa klockan")
            .accessibilityLabel("Stoppa klockan")
        }
        .padding(.leading, 18)
        .padding(.trailing, 16)
        .padding(.vertical, 14)
        .card()
    }

    private func runningSubtitle(_ entry: TimeEntry) -> String {
        let project = store.project(entry.projectId)?.name ?? ""
        return entry.comment.isEmpty ? project : "\(project) · \(entry.comment)"
    }

    /// De tre senast använda projekten, med det valda alltid synligt.
    private var recentProjects: [Project] {
        let active = store.activeProjects
        var lastUsed: [String: Date] = [:]
        for entry in store.data.entries where (lastUsed[entry.projectId] ?? .distantPast) < entry.updatedAt {
            lastUsed[entry.projectId] = entry.updatedAt
        }
        // Stabil ordning: senast använda först, övriga i bokstavsordning efter dem.
        let used = active.filter { lastUsed[$0.id] != nil }.sorted { (lastUsed[$0.id] ?? .distantPast) > (lastUsed[$1.id] ?? .distantPast) }
        var list = Array((used + active.filter { lastUsed[$0.id] == nil }).prefix(3))
        if let chosen = active.first(where: { $0.id == selectedProject }), !list.contains(where: { $0.id == chosen.id }) {
            if list.count == 3 { list.removeLast() }
            list.append(chosen)
        }
        return list
    }

    /// Kundens namn om kunden bara har ett aktivt projekt, annars kund och projekt.
    private func chipLabel(_ project: Project) -> String {
        let client = store.clientName(forProject: project.id)
        if client.isEmpty { return project.name }
        let siblings = store.activeProjects.filter { $0.clientId == project.clientId }.count
        return siblings > 1 ? "\(client) – \(project.name)" : client
    }

    private var startRow: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(recentProjects) { project in
                    let chosen = project.id == selectedProject
                    Button { draftProject = project.id } label: {
                        Text(chipLabel(project))
                            .font(Theme.ui(12, .semibold))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .foregroundColor(chosen ? .white : Theme.fg2)
                            .padding(.horizontal, 11)
                            .frame(height: 30)
                            .frame(maxWidth: 104)
                            .fixedSize(horizontal: true, vertical: false)
                            .background(Capsule().fill(chosen ? Theme.ink : Color.white))
                            .overlay(Capsule().stroke(chosen ? Theme.ink : Theme.lineStrong, lineWidth: 1))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(store.clientName(forProject: project.id) + " – " + project.name)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
                Spacer(minLength: 0)
                if store.activeProjects.count > recentProjects.count {
                    Menu {
                        ForEach(store.activeProjects) { project in
                            Button(store.clientName(forProject: project.id) + " – " + project.name) { draftProject = project.id }
                        }
                    } label: {
                        Text("Fler").font(Theme.ui(12, .semibold)).foregroundColor(Theme.muted)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .accessibilityLabel("Fler projekt")
                }
            }
            HStack(spacing: 8) {
                TextField("Vad jobbar du med?", text: $draftComment)
                    .textFieldStyle(.plain)
                    .font(Theme.ui(13))
                    .foregroundColor(Theme.fg)
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.soft))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.lineStrong, lineWidth: 1))
                    .onSubmit(start)
                Button(action: start) {
                    Image(systemName: "play.fill").font(.system(size: 14)).frame(width: 44, height: 44)
                }
                .buttonStyle(PrimaryButtonStyle(radius: 12))
                .disabled(selectedProject.isEmpty)
                .help("Starta klockan")
                .accessibilityLabel("Starta klockan")
            }
        }
        .padding(12)
        .card()
    }

    private func start() {
        guard !selectedProject.isEmpty else { return }
        store.start(projectId: selectedProject, comment: draftComment)
        draftComment = ""
        day = store.today
    }

    // MARK: Dagen

    private var dayHeader: some View {
        HStack(spacing: 10) {
            VStack(spacing: 0) {
                Text(DayText.month(day)).font(Theme.mono(9.5, .semibold)).tracking(1.1).foregroundColor(Theme.blue).padding(.top, 3)
                Text(DayText.dayNumber(day)).font(Theme.sum(19)).foregroundColor(Theme.fg).padding(.bottom, 2)
            }
            .frame(width: 46)
            .card(radius: 10)

            VStack(alignment: .leading, spacing: 1) {
                Text(isToday ? "Idag, \(DayText.weekday(day))" : DayText.weekday(day).capitalized)
                    .font(Theme.ui(13.5, .semibold))
                    .foregroundColor(Theme.fg)
                TimelineView(.periodic(from: Date(), by: 30)) { _ in
                    Text("Vecka \(DayText.weekNumber(day)) · \(TimeText.clock(weekSeconds.reduce(0, +)))")
                        .font(Theme.ui(12))
                        .foregroundColor(Theme.muted)
                }
            }
            Spacer(minLength: 4)
            weekBars
            HStack(spacing: 0) {
                Button { day = Day.offset(day, by: -1) } label: {
                    Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold)).frame(width: 30, height: 32)
                }
                .buttonStyle(OutlineButtonStyle(radius: 8))
                .accessibilityLabel("Föregående dag")
                Button { day = Day.offset(day, by: 1) } label: {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).frame(width: 30, height: 32)
                }
                .buttonStyle(OutlineButtonStyle(radius: 8))
                .accessibilityLabel("Nästa dag")
            }
        }
        .padding(.horizontal, 4)
    }

    /// Veckans dagar, måndag först.
    private var weekDays: [String] { DayText.week(containing: day) }
    private var weekSeconds: [Int] { weekDays.map { store.totalSeconds(on: $0) } }

    private var weekBars: some View {
        let seconds = weekSeconds
        let top = max(8 * 3600, seconds.max() ?? 0)
        return HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(weekDays.enumerated()), id: \.offset) { index, weekDay in
                Button { day = weekDay } label: {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        UnevenBar()
                            .fill(Theme.blue.opacity(weekDay == day ? 1 : 0.3))
                            .frame(height: max(2, CGFloat(seconds[index]) / CGFloat(top) * 26))
                    }
                    .frame(width: 8, height: 26)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("\(DayText.weekday(weekDay)): \(TimeText.clock(seconds[index]))")
            }
        }
        .accessibilityLabel("Veckans tid per dag")
    }

    // MARK: Listan

    private var listCard: some View {
        let entries = store.entries(on: day)
        return VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    if adding {
                        EntryForm(title: "Lägg till tid", entry: nil, day: day, defaultProject: selectedProject) { adding = false }
                        Divider().overlay(Theme.line)
                    }
                    if entries.isEmpty && !adding {
                        Text(isToday ? "Ingen tid idag ännu." : "Ingen tid den här dagen.")
                            .font(Theme.ui(13))
                            .foregroundColor(Theme.muted)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 44)
                    }
                    ForEach(entries) { entry in
                        if editing == entry.id {
                            EntryForm(title: "Ändra tid", entry: entry, day: day, defaultProject: entry.projectId) { editing = nil }
                        } else {
                            EntryRow(entry: entry) {
                                adding = false
                                editing = entry.id
                            }
                        }
                        if entry.id != entries.last?.id { Divider().overlay(Theme.line) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().overlay(Theme.line)
            HStack {
                Button {
                    editing = nil
                    adding = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus").font(.system(size: 11, weight: .bold))
                        Text("Lägg till tid").font(Theme.ui(13, .semibold))
                    }
                    .padding(.horizontal, 6)
                    .frame(height: 34)
                }
                .buttonStyle(GhostButtonStyle(color: Theme.blue))
                Spacer()
                MonoLabel(text: "Summa")
                TimelineView(.periodic(from: Date(), by: 1)) { _ in
                    Text(TimeText.clock(store.totalSeconds(on: day))).font(Theme.sum(17)).foregroundColor(Theme.fg)
                }
            }
            .padding(.leading, 10)
            .padding(.trailing, 16)
            .padding(.vertical, 6)
        }
        .card()
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "clock").font(.system(size: 30)).foregroundColor(Theme.faint)
            Text("Lägg till ditt första projekt").font(Theme.ui(15, .semibold)).foregroundColor(Theme.fg)
            Text("Sedan startar du klockan härifrån eller med play-knappen i menyraden.")
                .font(Theme.ui(12.5))
                .multilineTextAlignment(.center)
                .foregroundColor(Theme.muted)
                .padding(.horizontal, 36)
            Button(action: actions.openProjects) {
                Text("Kunder och projekt…").padding(.horizontal, 16).frame(height: 38)
            }
            .buttonStyle(PrimaryButtonStyle())
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .card()
    }

    // MARK: Nederst

    private var footer: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                Text("Tider")
                    .font(Theme.ui(12.5, .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 13)
                    .frame(height: 36)
                    .background(Theme.ink)
                Rectangle().fill(Theme.lineStrong).frame(width: 1, height: 36)
                Button(action: actions.openReport) {
                    Text("Rapport").font(Theme.ui(12.5, .semibold)).padding(.horizontal, 13).frame(height: 36)
                }
                .buttonStyle(GhostButtonStyle(color: Theme.fg2))
                Rectangle().fill(Theme.lineStrong).frame(width: 1, height: 36)
                Button(action: actions.openProjects) {
                    Text("Projekt").font(Theme.ui(12.5, .semibold)).padding(.horizontal, 13).frame(height: 36)
                }
                .buttonStyle(GhostButtonStyle(color: Theme.fg2))
            }
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.lineStrong, lineWidth: 1))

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
            .accessibilityLabel("Inställningar och avsluta")
        }
    }
}

/// Stapel med rundade övre hörn.
struct UnevenBar: Shape {
    func path(in rect: CGRect) -> Path {
        let r = min(3, rect.height / 2, rect.width / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Datumtexter på svenska för panelen.
enum DayText {
    private static func formatted(_ day: String, _ format: String) -> String {
        guard let date = Day.date(from: day) else { return day }
        let f = DateFormatter()
        f.locale = Locale(identifier: "sv_SE")
        f.dateFormat = format
        return f.string(from: date).replacingOccurrences(of: ".", with: "")
    }

    static func month(_ day: String) -> String { String(formatted(day, "MMM").prefix(3)).uppercased() }
    static func dayNumber(_ day: String) -> String { formatted(day, "d") }
    static func weekday(_ day: String) -> String { formatted(day, "EEEE") }

    static func weekNumber(_ day: String) -> Int {
        guard let date = Day.date(from: day) else { return 0 }
        return ReportPeriod.swedishCalendar.component(.weekOfYear, from: date)
    }

    static func week(containing day: String) -> [String] {
        let calendar = ReportPeriod.swedishCalendar
        guard let date = Day.date(from: day), let interval = calendar.dateInterval(of: .weekOfYear, for: date) else { return [day] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: interval.start) }.map { Day.string(from: $0) }
    }
}

/// Projektväljare som ser ut som text med en liten pil.
struct ProjectMenu: View {
    @EnvironmentObject private var store: Store
    @Binding var selection: String
    let projects: [Project]

    private func label(_ project: Project) -> String {
        let client = store.clientName(forProject: project.id)
        return client.isEmpty ? project.name : "\(client) – \(project.name)"
    }

    var body: some View {
        Menu {
            ForEach(projects) { project in
                Button(label(project)) { selection = project.id }
            }
        } label: {
            Text(projects.first { $0.id == selection }.map(label) ?? "Välj projekt")
                .font(Theme.ui(13, .semibold))
                .foregroundColor(Theme.fg)
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .accessibilityLabel("Projekt")
    }
}

/// En tidspost i listan.
struct EntryRow: View {
    @EnvironmentObject private var store: Store
    let entry: TimeEntry
    let edit: () -> Void

    private var subtitle: String {
        let client = store.clientName(forProject: entry.projectId)
        if entry.comment.isEmpty { return client }
        return client.isEmpty ? entry.comment : "\(client) · \(entry.comment)"
    }

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 8) {
                    Text(store.project(entry.projectId)?.name ?? "Okänt projekt")
                        .font(Theme.ui(13.5, .semibold))
                        .foregroundColor(Theme.fg)
                        .lineLimit(1)
                    if entry.isRunning { Pill(text: "Går") }
                }
                if !subtitle.isEmpty {
                    Text(subtitle).font(Theme.ui(12)).foregroundColor(Theme.muted).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            TimelineView(.periodic(from: Date(), by: 1)) { _ in
                Text(TimeText.clock(store.seconds(of: entry))).font(Theme.sum(15)).foregroundColor(Theme.fg).fixedSize()
            }
            .fixedSize()
            if entry.isRunning {
                Button { store.stop() } label: {
                    Image(systemName: "stop.fill").font(.system(size: 10)).frame(width: 32, height: 32)
                }
                .buttonStyle(PrimaryButtonStyle())
                .help("Stoppa")
                .accessibilityLabel("Stoppa")
            } else {
                Button { store.resume(entry.id) } label: {
                    Image(systemName: "play.fill").font(.system(size: 10)).frame(width: 32, height: 32)
                }
                .buttonStyle(OutlineButtonStyle())
                .help("Fortsätt")
                .accessibilityLabel("Fortsätt")
            }
            Button(action: edit) {
                Image(systemName: "pencil").font(.system(size: 13, weight: .medium)).frame(width: 28, height: 32)
            }
            .buttonStyle(GhostButtonStyle())
            .help("Ändra eller ta bort")
            .accessibilityLabel("Ändra eller ta bort")
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: edit)
    }
}

/// Formulär i listan för att lägga till eller ändra en tid.
struct EntryForm: View {
    @EnvironmentObject private var store: Store
    let title: String
    let entry: TimeEntry?
    let done: () -> Void

    @State private var projectId: String
    @State private var comment: String
    @State private var time: String
    @State private var date: Date

    init(title: String, entry: TimeEntry?, day: String, defaultProject: String, done: @escaping () -> Void) {
        self.title = title
        self.entry = entry
        self.done = done
        _projectId = State(initialValue: entry?.projectId ?? defaultProject)
        _comment = State(initialValue: entry?.comment ?? "")
        _time = State(initialValue: "")
        _date = State(initialValue: Day.date(from: entry?.date ?? day) ?? Date())
    }

    private var choices: [Project] {
        var list = store.activeProjects
        if let entry, !list.contains(where: { $0.id == entry.projectId }), let current = store.project(entry.projectId) { list.append(current) }
        return list
    }

    private var seconds: Int? { TimeText.parse(time) }
    private var canSave: Bool { seconds != nil && !projectId.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                MonoLabel(text: title, color: Theme.blue)
                Spacer()
                let client = store.clientName(forProject: projectId)
                if !client.isEmpty { Pill(text: client, ink: Theme.blue, background: Theme.blueSoft) }
            }
            field("Projekt") {
                ProjectMenu(selection: $projectId, projects: choices)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.soft))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.lineStrong, lineWidth: 1))
            }
            field("Kommentar") {
                TextField("", text: $comment).modifier(SoftField()).onSubmit(save)
            }
            HStack(alignment: .bottom, spacing: 10) {
                field("Datum") {
                    DatePicker("Datum", selection: $date, displayedComponents: .date)
                        .labelsHidden()
                        .frame(height: 34)
                }
                Spacer(minLength: 0)
                field("Tid") {
                    TextField("1:30", text: $time)
                        .multilineTextAlignment(.trailing)
                        .modifier(SoftField())
                        .frame(width: 92)
                        .onSubmit(save)
                }
            }
            HStack(spacing: 8) {
                if let entry {
                    Button {
                        store.deleteEntry(entry.id)
                        done()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "trash").font(.system(size: 12, weight: .medium))
                            Text("Ta bort").font(Theme.ui(13, .semibold))
                        }
                        .padding(.horizontal, 6)
                        .frame(height: 36)
                    }
                    .buttonStyle(GhostButtonStyle(color: Theme.redInk))
                }
                Spacer()
                Button(action: done) {
                    Text("Avbryt").padding(.horizontal, 14).frame(height: 36)
                }
                .buttonStyle(OutlineButtonStyle())
                .keyboardShortcut(.cancelAction)
                Button(action: save) {
                    Text(entry == nil ? "Lägg till" : "Spara").padding(.horizontal, 16).frame(height: 36)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canSave)
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Theme.formBackground)
        .onAppear {
            if let entry { time = TimeText.clock(store.seconds(of: entry)) }
        }
    }

    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(Theme.ui(12, .medium)).foregroundColor(Theme.muted)
            content()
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
        done()
    }
}
