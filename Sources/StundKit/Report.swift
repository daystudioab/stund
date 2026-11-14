import Foundation
import JavaScriptCore

public struct ReportRequest: Equatable {
    public var from: String
    public var to: String
    public var clientId: String?
    public var projectId: String?
    public var showAmounts: Bool
    public var title: String

    public init(from: String, to: String, clientId: String? = nil, projectId: String? = nil, showAmounts: Bool = true, title: String = "Tidsrapport") {
        self.from = from
        self.to = to
        self.clientId = clientId
        self.projectId = projectId
        self.showAmounts = showAmounts
        self.title = title
    }
}

public enum ReportError: LocalizedError {
    case engineMissing
    case script(String)

    public var errorDescription: String? {
        switch self {
        case .engineMissing: return "Rapportmotorn (render.js) saknas i appen."
        case .script(let message): return message
        }
    }
}

public enum ReportRenderer {
    /// Rådata till mallen. All formatering och summering görs i render.js.
    public static func payload(store: Store, request: ReportRequest) -> [String: Any] {
        let iso = ISO8601DateFormatter()
        let entries: [[String: Any]] = store.entries(from: request.from, to: request.to, clientId: request.clientId, projectId: request.projectId).map { e in
            let project = store.project(e.projectId)
            var row: [String: Any] = [
                "date": e.date,
                "seconds": store.seconds(of: e),
                "comment": e.comment,
                "project": project?.name ?? "",
                "client": store.clientName(forProject: e.projectId),
                "billable": e.billable,
                "createdAt": iso.string(from: e.createdAt),
            ]
            if let rate = e.rate ?? project?.rate { row["rate"] = rate }
            if let task = e.task { row["task"] = task }
            return row
        }
        var payload: [String: Any] = [
            "title": request.title,
            "from": request.from,
            "to": request.to,
            "generated": store.today,
            "showAmounts": request.showAmounts,
            "sender": ["name": store.data.settings.senderName, "details": store.data.settings.senderDetails],
            "entries": entries,
        ]
        if let id = request.clientId, let c = store.client(id) { payload["clientName"] = c.name }
        if let id = request.projectId, let p = store.project(id) { payload["projectName"] = p.name }
        return payload
    }

    /// Kör mallen genom render.js och ger tillbaka färdig HTML.
    public static func render(template: String, payload: [String: Any], engine: URL = Paths.reportEngine) throws -> String {
        guard let source = try? String(contentsOf: engine, encoding: .utf8), let context = JSContext() else { throw ReportError.engineMissing }
        var scriptError: String?
        context.exceptionHandler = { _, exception in scriptError = exception?.toString() ?? "Okänt fel i mallen" }
        context.evaluateScript(source)
        let json = String(data: try JSONSerialization.data(withJSONObject: payload), encoding: .utf8) ?? "{}"
        guard let function = context.objectForKeyedSubscript("stundRender"), !function.isUndefined else { throw ReportError.engineMissing }
        let result = function.call(withArguments: [template, json])
        if let scriptError { throw ReportError.script(scriptError.replacingOccurrences(of: "Error: ", with: "")) }
        guard let result, result.isString, let html = result.toString() else { throw ReportError.script("Mallen gav inget resultat.") }
        return html
    }

    /// Sidmarginalen i millimeter ur mallens <meta name="stund:margin" content="18">.
    public static func marginMM(inTemplate template: String, fallback: Double = 16) -> Double {
        guard let regex = try? NSRegularExpression(pattern: "<meta[^>]*name=[\"']stund:margin[\"'][^>]*content=[\"']\\s*([0-9]+(?:[.,][0-9]+)?)", options: [.caseInsensitive]) else { return fallback }
        let range = NSRange(template.startIndex..., in: template)
        guard let match = regex.firstMatch(in: template, range: range), let r = Range(match.range(at: 1), in: template),
              let value = Double(template[r].replacingOccurrences(of: ",", with: ".")), value >= 0, value <= 60 else { return fallback }
        return value
    }

    /// Förslag på filnamn: "Tidsrapport Videotech 2026-11-01–2026-11-15.pdf"
    public static func fileName(store: Store, request: ReportRequest) -> String {
        var parts = [request.title]
        if let id = request.clientId, let c = store.client(id) { parts.append(c.name) }
        parts.append(request.from == request.to ? request.from : "\(request.from)–\(request.to)")
        return parts.joined(separator: " ").replacingOccurrences(of: "/", with: "-") + ".pdf"
    }
}

/// Färdiga perioder i rapportfönstret.
public enum ReportPeriod: String, CaseIterable, Identifiable {
    case firstHalf, secondHalfPrevious, thisMonth, lastMonth, thisWeek, lastWeek, custom

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .firstHalf: return "1–15 den här månaden"
        case .secondHalfPrevious: return "16–sista förra månaden"
        case .thisMonth: return "Den här månaden"
        case .lastMonth: return "Förra månaden"
        case .thisWeek: return "Den här veckan"
        case .lastWeek: return "Förra veckan"
        case .custom: return "Eget intervall"
        }
    }

    /// Första och sista dag. nil för eget intervall.
    public func range(today: Date, calendar: Calendar = ReportPeriod.swedishCalendar) -> (from: Date, to: Date)? {
        let start = calendar.startOfDay(for: today)
        guard let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: start)),
              let nextMonth = calendar.date(byAdding: .month, value: 1, to: monthStart),
              let prevMonth = calendar.date(byAdding: .month, value: -1, to: monthStart),
              let monthEnd = calendar.date(byAdding: .day, value: -1, to: nextMonth),
              let prevMonthEnd = calendar.date(byAdding: .day, value: -1, to: monthStart),
              let week = calendar.dateInterval(of: .weekOfYear, for: start),
              let weekEnd = calendar.date(byAdding: .day, value: 6, to: week.start),
              let lastWeekStart = calendar.date(byAdding: .day, value: -7, to: week.start),
              let lastWeekEnd = calendar.date(byAdding: .day, value: -1, to: week.start) else { return nil }
        switch self {
        case .firstHalf: return (monthStart, calendar.date(byAdding: .day, value: 14, to: monthStart) ?? monthStart)
        case .secondHalfPrevious: return (calendar.date(byAdding: .day, value: 15, to: prevMonth) ?? prevMonth, prevMonthEnd)
        case .thisMonth: return (monthStart, monthEnd)
        case .lastMonth: return (prevMonth, prevMonthEnd)
        case .thisWeek: return (week.start, weekEnd)
        case .lastWeek: return (lastWeekStart, lastWeekEnd)
        case .custom: return nil
        }
    }

    public static var swedishCalendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "sv_SE")
        c.firstWeekday = 2
        c.minimumDaysInFirstWeek = 4
        c.timeZone = TimeZone.current
        return c
    }
}
