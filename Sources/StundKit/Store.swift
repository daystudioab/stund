import Foundation
import Combine

/// All data i appen. Sparas som en JSON-fil som även bryggan till Claude läser.
public final class Store: ObservableObject {
    @Published public private(set) var data: StundData
    public let fileURL: URL
    /// Kan bytas i tester.
    public var now: () -> Date = { Date() }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    public init(fileURL: URL = Paths.dataFile) {
        self.fileURL = fileURL
        let fm = FileManager.default
        if let raw = try? Data(contentsOf: fileURL) {
            if let decoded = try? Store.decoder.decode(StundData.self, from: raw) {
                data = decoded
            } else {
                // Filen finns men går inte att läsa: spara undan den i stället för att skriva över.
                let stamp = Int(Date().timeIntervalSince1970)
                let backup = fileURL.deletingLastPathComponent().appendingPathComponent("stund-oläsbar-\(stamp).json")
                try? fm.copyItem(at: fileURL, to: backup)
                data = StundData()
            }
        } else {
            data = StundData()
        }
    }

    // MARK: Spara

    private func commit(_ change: (inout StundData) -> Void) {
        var copy = data
        change(&copy)
        data = copy
        save()
    }

    public func save() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Store.encoder.encode(data).write(to: fileURL, options: .atomic)
        } catch {
            NSLog("Stund: kunde inte spara – \(error.localizedDescription)")
        }
    }

    // MARK: Uppslag

    public var today: String { Day.string(from: now()) }

    public func client(_ id: String) -> Client? { data.clients.first { $0.id == id } }
    public func project(_ id: String) -> Project? { data.projects.first { $0.id == id } }
    public func entry(_ id: String) -> TimeEntry? { data.entries.first { $0.id == id } }

    public func clientName(forProject id: String) -> String {
        guard let p = project(id), let c = client(p.clientId) else { return "" }
        return c.name
    }

    public var activeProjects: [Project] {
        data.projects.filter { !$0.archived }.sorted {
            let a = clientName(forProject: $0.id), b = clientName(forProject: $1.id)
            if a != b { return a.localizedStandardCompare(b) == .orderedAscending }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    public var sortedClients: [Client] {
        data.clients.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func projects(forClient id: String) -> [Project] {
        data.projects.filter { $0.clientId == id }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func entries(on day: String) -> [TimeEntry] {
        data.entries.filter { $0.date == day }.sorted { $0.createdAt < $1.createdAt }
    }

    public func entries(from: String, to: String, clientId: String? = nil, projectId: String? = nil) -> [TimeEntry] {
        data.entries.filter { e in
            guard e.date >= from, e.date <= to else { return false }
            if let projectId, e.projectId != projectId { return false }
            if let clientId, project(e.projectId)?.clientId != clientId { return false }
            return true
        }
    }

    public var running: TimeEntry? { data.entries.first { $0.isRunning } }

    /// Postens tid just nu, inklusive tiden sedan klockan startade.
    public func seconds(of entry: TimeEntry) -> Int {
        guard let since = entry.runningSince else { return entry.seconds }
        return entry.seconds + max(0, Int(now().timeIntervalSince(since)))
    }

    public func totalSeconds(on day: String) -> Int {
        entries(on: day).reduce(0) { $0 + seconds(of: $1) }
    }

    public func hasEntries(projectId: String) -> Bool { data.entries.contains { $0.projectId == projectId } }

    // MARK: Klockan

    private func stopRunning(in d: inout StundData) {
        let t = now()
        for i in d.entries.indices {
            if let since = d.entries[i].runningSince {
                d.entries[i].seconds += max(0, Int(t.timeIntervalSince(since)))
                d.entries[i].runningSince = nil
                d.entries[i].updatedAt = t
            }
        }
    }

    /// Startar en ny post idag. En klocka som redan går stoppas först.
    @discardableResult
    public func start(projectId: String, comment: String = "") -> TimeEntry? {
        guard let p = project(projectId) else { return nil }
        let t = now()
        let entry = TimeEntry(projectId: projectId, date: Day.string(from: t), comment: comment.trimmingCharacters(in: .whitespacesAndNewlines),
                              rate: p.rate, runningSince: t, createdAt: t, updatedAt: t)
        commit { d in
            stopRunning(in: &d)
            d.entries.append(entry)
        }
        return entry
    }

    /// Fortsätter en post. Är posten från en annan dag skapas en ny idag med samma projekt och kommentar.
    public func resume(_ id: String) {
        guard let e = entry(id) else { return }
        if e.isRunning { return }
        if e.date != today {
            start(projectId: e.projectId, comment: e.comment)
            return
        }
        let t = now()
        commit { d in
            stopRunning(in: &d)
            if let i = d.entries.firstIndex(where: { $0.id == id }) {
                d.entries[i].runningSince = t
                d.entries[i].updatedAt = t
            }
        }
    }

    public func stop() {
        guard running != nil else { return }
        commit { d in stopRunning(in: &d) }
    }

    /// Snabbknappen i menyraden: stoppar om klockan går, annars fortsätter den senaste posten.
    /// Returnerar false om det inte finns något att starta.
    @discardableResult
    public func toggle() -> Bool {
        if running != nil {
            stop()
            return true
        }
        guard let last = data.entries.max(by: { $0.updatedAt < $1.updatedAt }), let p = project(last.projectId), !p.archived else { return false }
        resume(last.id)
        return true
    }

    // MARK: Poster

    /// Lägger till en post utan klocka, t.ex. tid som skrivs in i efterhand.
    @discardableResult
    public func addEntry(projectId: String, date: String, seconds: Int, comment: String) -> TimeEntry? {
        guard let p = project(projectId) else { return nil }
        let t = now()
        let entry = TimeEntry(projectId: projectId, date: date, seconds: max(0, seconds), comment: comment.trimmingCharacters(in: .whitespacesAndNewlines),
                              rate: p.rate, createdAt: t, updatedAt: t)
        commit { $0.entries.append(entry) }
        return entry
    }

    /// Ändrar projekt, datum, kommentar och tid. Går klockan på posten räknas den vidare från den nya tiden.
    public func updateEntry(_ id: String, projectId: String, date: String, seconds: Int, comment: String) {
        let t = now()
        let newRate = project(projectId)?.rate
        commit { d in
            guard let i = d.entries.firstIndex(where: { $0.id == id }) else { return }
            if d.entries[i].projectId != projectId {
                d.entries[i].projectId = projectId
                d.entries[i].rate = newRate
            }
            d.entries[i].date = date
            d.entries[i].seconds = max(0, seconds)
            if d.entries[i].runningSince != nil { d.entries[i].runningSince = t }
            d.entries[i].comment = comment.trimmingCharacters(in: .whitespacesAndNewlines)
            d.entries[i].updatedAt = t
        }
    }

    public func setComment(_ id: String, _ comment: String) {
        commit { d in
            if let i = d.entries.firstIndex(where: { $0.id == id }) { d.entries[i].comment = comment }
        }
    }

    public func deleteEntry(_ id: String) {
        commit { d in d.entries.removeAll { $0.id == id } }
    }

    // MARK: Kunder och projekt

    /// Hittar kunden på namn (oavsett versaler) eller skapar den.
    private func clientId(named name: String, in d: inout StundData) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let c = d.clients.first(where: { $0.name.compare(trimmed, options: .caseInsensitive) == .orderedSame }) { return c.id }
        let c = Client(name: trimmed)
        d.clients.append(c)
        return c.id
    }

    @discardableResult
    public func addProject(clientName: String, name: String, rate: Double?) -> Project? {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let c = clientName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, !c.isEmpty else { return nil }
        var created: Project?
        commit { d in
            let cid = clientId(named: c, in: &d)
            let p = Project(clientId: cid, name: n, rate: rate)
            d.projects.append(p)
            created = p
        }
        return created
    }

    public func updateProject(_ project: Project) {
        commit { d in
            if let i = d.projects.firstIndex(where: { $0.id == project.id }) { d.projects[i] = project }
        }
    }

    public func renameClient(_ id: String, to name: String) {
        commit { d in
            if let i = d.clients.firstIndex(where: { $0.id == id }) { d.clients[i].name = name }
        }
    }

    /// Tar bort ett projekt som saknar tidsposter. Kunden tas bort när den inte har några projekt kvar.
    @discardableResult
    public func deleteProject(_ id: String) -> Bool {
        guard !hasEntries(projectId: id), let p = project(id) else { return false }
        commit { d in
            d.projects.removeAll { $0.id == id }
            if !d.projects.contains(where: { $0.clientId == p.clientId }) { d.clients.removeAll { $0.id == p.clientId } }
        }
        return true
    }

    public func updateSettings(_ change: (inout AppSettings) -> Void) {
        commit { d in change(&d.settings) }
    }

    // MARK: Import från Harvest

    public struct ImportResult: Equatable {
        public var added = 0
        public var updated = 0
        public var projects = 0
    }

    /// Lägger in poster från Harvest. Poster som redan importerats känns igen på sitt Harvest-id och uppdateras.
    @discardableResult
    public func importHarvest(_ items: [HarvestEntry]) -> ImportResult {
        var result = ImportResult()
        let t = now()
        commit { d in
            var projectByHarvestId: [Int: Int] = [:]
            for (i, p) in d.projects.enumerated() { if let h = p.harvestId { projectByHarvestId[h] = i } }
            var entryByHarvestId: [Int: Int] = [:]
            for (i, e) in d.entries.enumerated() { if let h = e.harvestId { entryByHarvestId[h] = i } }

            for item in items.sorted(by: { $0.spentDate < $1.spentDate }) {
                let projectIndex: Int
                if let i = projectByHarvestId[item.project.id] {
                    projectIndex = i
                } else {
                    let cid = clientId(named: item.client.name, in: &d)
                    d.projects.append(Project(clientId: cid, name: item.project.name, rate: item.billableRate, harvestId: item.project.id))
                    projectIndex = d.projects.count - 1
                    projectByHarvestId[item.project.id] = projectIndex
                    result.projects += 1
                }
                // Projektet får det senaste timpriset från Harvest.
                if let rate = item.billableRate { d.projects[projectIndex].rate = rate }

                let seconds = Int((item.hours * 3600).rounded())
                if let i = entryByHarvestId[item.id] {
                    d.entries[i].projectId = d.projects[projectIndex].id
                    d.entries[i].date = item.spentDate
                    d.entries[i].seconds = seconds
                    d.entries[i].comment = item.notes ?? ""
                    d.entries[i].task = item.task?.name
                    d.entries[i].rate = item.billableRate
                    d.entries[i].billable = item.billable
                    result.updated += 1
                } else {
                    let created = Day.date(from: item.spentDate).map { $0.addingTimeInterval(12 * 3600) } ?? t
                    d.entries.append(TimeEntry(projectId: d.projects[projectIndex].id, date: item.spentDate, seconds: seconds, comment: item.notes ?? "",
                                               task: item.task?.name, rate: item.billableRate, billable: item.billable, harvestId: item.id,
                                               createdAt: created, updatedAt: created))
                    entryByHarvestId[item.id] = d.entries.count - 1
                    result.added += 1
                }
            }
        }
        return result
    }
}
