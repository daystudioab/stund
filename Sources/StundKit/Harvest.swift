import Foundation

/// En tidspost så som Harvests API (v2) beskriver den. Bara fälten appen använder.
public struct HarvestEntry: Decodable, Equatable {
    public struct Ref: Decodable, Equatable {
        public var id: Int
        public var name: String
        public init(id: Int, name: String) { self.id = id; self.name = name }
    }

    public var id: Int
    public var spentDate: String
    public var hours: Double
    public var notes: String?
    public var billable: Bool
    public var billableRate: Double?
    public var client: Ref
    public var project: Ref
    public var task: Ref?

    enum CodingKeys: String, CodingKey {
        case id, hours, notes, billable, client, project, task
        case spentDate = "spent_date"
        case billableRate = "billable_rate"
    }

    public init(id: Int, spentDate: String, hours: Double, notes: String? = nil, billable: Bool = true, billableRate: Double? = nil, client: Ref, project: Ref, task: Ref? = nil) {
        self.id = id
        self.spentDate = spentDate
        self.hours = hours
        self.notes = notes
        self.billable = billable
        self.billableRate = billableRate
        self.client = client
        self.project = project
        self.task = task
    }
}

struct HarvestPage: Decodable {
    var timeEntries: [HarvestEntry]
    var nextPage: Int?

    enum CodingKeys: String, CodingKey {
        case timeEntries = "time_entries"
        case nextPage = "next_page"
    }
}

public enum HarvestError: LocalizedError {
    case badCredentials
    case http(Int)
    case unreadable

    public var errorDescription: String? {
        switch self {
        case .badCredentials: return "Harvest godkände inte konto-id eller token. Kontrollera båda."
        case .http(let code): return "Harvest svarade med fel \(code)."
        case .unreadable: return "Svaret från Harvest gick inte att tolka."
        }
    }
}

public enum HarvestImporter {
    public static func decodePage(_ data: Data) throws -> (entries: [HarvestEntry], nextPage: Int?) {
        guard let page = try? JSONDecoder().decode(HarvestPage.self, from: data) else { throw HarvestError.unreadable }
        return (page.timeEntries, page.nextPage)
    }

    /// Hämtar alla tidsposter på kontot, sida för sida.
    public static func fetchAll(accountId: String, token: String, progress: @escaping @Sendable (Int) -> Void = { _ in }) async throws -> [HarvestEntry] {
        var all: [HarvestEntry] = []
        var page: Int? = 1
        while let current = page {
            var components = URLComponents(string: "https://api.harvestapp.com/v2/time_entries")!
            components.queryItems = [URLQueryItem(name: "page", value: String(current)), URLQueryItem(name: "per_page", value: "2000")]
            var request = URLRequest(url: components.url!)
            request.setValue("Bearer " + token.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "Authorization")
            request.setValue(accountId.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "Harvest-Account-Id")
            request.setValue("Stund (DAY Studio AB)", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 401 || status == 403 { throw HarvestError.badCredentials }
            guard status == 200 else { throw HarvestError.http(status) }
            let decoded = try decodePage(data)
            all.append(contentsOf: decoded.entries)
            progress(all.count)
            page = decoded.nextPage
        }
        return all
    }
}
