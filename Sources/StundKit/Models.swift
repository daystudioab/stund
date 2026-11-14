import Foundation

public struct Client: Codable, Identifiable, Hashable {
    public var id: String
    public var name: String

    public init(id: String = UUID().uuidString, name: String) {
        self.id = id
        self.name = name
    }
}

public struct Project: Codable, Identifiable, Hashable {
    public var id: String
    public var clientId: String
    public var name: String
    /// Timpris i kronor exkl. moms. nil = inget pris.
    public var rate: Double?
    public var archived: Bool
    public var harvestId: Int?

    public init(id: String = UUID().uuidString, clientId: String, name: String, rate: Double? = nil, archived: Bool = false, harvestId: Int? = nil) {
        self.id = id
        self.clientId = clientId
        self.name = name
        self.rate = rate
        self.archived = archived
        self.harvestId = harvestId
    }
}

public struct TimeEntry: Codable, Identifiable, Hashable {
    public var id: String
    public var projectId: String
    /// Dag i lokal tid, ÅÅÅÅ-MM-DD.
    public var date: String
    /// Sparad tid i sekunder. Går klockan läggs tiden sedan `runningSince` till.
    public var seconds: Int
    public var comment: String
    public var task: String?
    /// Timpriset som gällde när posten skapades.
    public var rate: Double?
    public var billable: Bool
    public var runningSince: Date?
    public var harvestId: Int?
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: String = UUID().uuidString, projectId: String, date: String, seconds: Int = 0, comment: String = "", task: String? = nil,
                rate: Double? = nil, billable: Bool = true, runningSince: Date? = nil, harvestId: Int? = nil, createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.projectId = projectId
        self.date = date
        self.seconds = seconds
        self.comment = comment
        self.task = task
        self.rate = rate
        self.billable = billable
        self.runningSince = runningSince
        self.harvestId = harvestId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var isRunning: Bool { runningSince != nil }
}

public struct AppSettings: Codable, Hashable {
    public var senderName: String
    public var senderDetails: String
    public var template: String
    public var showAmounts: Bool

    public init(senderName: String = "", senderDetails: String = "", template: String = "Standard", showAmounts: Bool = true) {
        self.senderName = senderName
        self.senderDetails = senderDetails
        self.template = template
        self.showAmounts = showAmounts
    }
}

public struct StundData: Codable {
    public var version: Int
    public var clients: [Client]
    public var projects: [Project]
    public var entries: [TimeEntry]
    public var settings: AppSettings

    public init(version: Int = 1, clients: [Client] = [], projects: [Project] = [], entries: [TimeEntry] = [], settings: AppSettings = AppSettings()) {
        self.version = version
        self.clients = clients
        self.projects = projects
        self.entries = entries
        self.settings = settings
    }
}

/// Dagar som text (ÅÅÅÅ-MM-DD) i lokal tid.
public enum Day {
    private static func formatter() -> DateFormatter {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }

    public static func string(from date: Date) -> String { formatter().string(from: date) }

    public static func date(from string: String) -> Date? { formatter().date(from: string) }

    public static func offset(_ day: String, by days: Int) -> String {
        guard let d = date(from: day), let moved = Calendar.current.date(byAdding: .day, value: days, to: d) else { return day }
        return string(from: moved)
    }

    /// "lör 14 nov"
    public static func label(_ day: String) -> String {
        guard let d = date(from: day) else { return day }
        let f = DateFormatter()
        f.locale = Locale(identifier: "sv_SE")
        f.dateFormat = "EEE d MMM"
        return f.string(from: d).replacingOccurrences(of: ".", with: "")
    }
}

public enum TimeText {
    /// 5400 → "1:30"
    public static func clock(_ seconds: Int) -> String {
        let minutes = max(0, seconds) / 60
        return String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    /// 5400 → "1:30:00"
    public static func clockWithSeconds(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }

    /// Tolkar "1:30", "1,5", "1.5", "90m" och "45 min". nil om texten inte går att tolka.
    public static func parse(_ text: String) -> Int? {
        var t = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !t.isEmpty else { return nil }
        if t.contains(":") {
            let parts = t.split(separator: ":", omittingEmptySubsequences: false).map { Int($0.trimmingCharacters(in: .whitespaces)) }
            guard parts.count == 2 || parts.count == 3, !parts.contains(where: { $0 == nil }) else { return nil }
            let h = parts[0] ?? 0, m = parts[1] ?? 0, s = parts.count == 3 ? (parts[2] ?? 0) : 0
            guard h >= 0, (0..<60).contains(m), (0..<60).contains(s) else { return nil }
            return h * 3600 + m * 60 + s
        }
        var minutes = false
        for suffix in ["minuter", "min", "m"] where t.hasSuffix(suffix) {
            t = String(t.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
            minutes = true
            break
        }
        if !minutes, t.hasSuffix("h") { t = String(t.dropLast()).trimmingCharacters(in: .whitespaces) }
        guard let value = Double(t.replacingOccurrences(of: ",", with: ".")), value >= 0, value.isFinite else { return nil }
        return Int((minutes ? value * 60 : value * 3600).rounded())
    }
}
