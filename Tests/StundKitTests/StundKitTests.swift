import XCTest
@testable import StundKit

final class StundKitTests: XCTestCase {
    private func makeStore(_ clock: @escaping () -> Date) -> Store {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("stund-test-\(UUID().uuidString)")
        let store = Store(fileURL: dir.appendingPathComponent("stund.json"))
        store.now = clock
        return store
    }

    func testTimerStartStopResumeAndPersistence() throws {
        var t = Date(timeIntervalSince1970: 1_794_650_000)
        let store = makeStore { t }
        let project = try XCTUnwrap(store.addProject(clientName: "Videotech", name: "Grafiskt arbete", rate: 1175))
        let entry = try XCTUnwrap(store.start(projectId: project.id, comment: " Broschyr "))
        XCTAssertEqual(store.running?.id, entry.id)
        XCTAssertEqual(store.entry(entry.id)?.comment, "Broschyr")
        XCTAssertEqual(store.entry(entry.id)?.rate, 1175)

        t += 90 * 60
        XCTAssertEqual(store.seconds(of: try XCTUnwrap(store.entry(entry.id))), 5400)
        store.stop()
        XCTAssertNil(store.running)
        XCTAssertEqual(store.entry(entry.id)?.seconds, 5400)

        // Snabbknappen fortsätter samma post samma dag.
        t += 600
        XCTAssertTrue(store.toggle())
        XCTAssertEqual(store.running?.id, entry.id)
        t += 300
        XCTAssertTrue(store.toggle())
        XCTAssertEqual(store.entry(entry.id)?.seconds, 5700)
        XCTAssertEqual(store.data.entries.count, 1)

        // En ny klocka stoppar den som går.
        store.resume(entry.id)
        t += 60
        let second = try XCTUnwrap(store.start(projectId: project.id, comment: "Annons"))
        XCTAssertEqual(store.entry(entry.id)?.seconds, 5760)
        XCTAssertNil(store.entry(entry.id)?.runningSince)
        XCTAssertEqual(store.running?.id, second.id)

        // Datafilen går att läsa in igen, med klockan kvar.
        let reloaded = Store(fileURL: store.fileURL)
        XCTAssertEqual(reloaded.data.entries.count, 2)
        XCTAssertEqual(reloaded.running?.id, second.id)
        XCTAssertEqual(reloaded.data.clients.first?.name, "Videotech")
    }

    func testToggleWithoutEntriesDoesNothing() {
        let store = makeStore { Date() }
        XCTAssertFalse(store.toggle())
    }

    func testDurationParsing() {
        XCTAssertEqual(TimeText.parse("1:30"), 5400)
        XCTAssertEqual(TimeText.parse("1,5"), 5400)
        XCTAssertEqual(TimeText.parse("1.25"), 4500)
        XCTAssertEqual(TimeText.parse("90m"), 5400)
        XCTAssertEqual(TimeText.parse("45 min"), 2700)
        XCTAssertEqual(TimeText.parse("2h"), 7200)
        XCTAssertEqual(TimeText.parse("0:05"), 300)
        XCTAssertNil(TimeText.parse("1:75"))
        XCTAssertNil(TimeText.parse("abc"))
        XCTAssertNil(TimeText.parse(""))
        XCTAssertEqual(TimeText.clock(5400), "1:30")
        XCTAssertEqual(TimeText.clockWithSeconds(3725), "1:02:05")
    }

    func testHarvestImportIsRepeatable() throws {
        let json = """
        {"time_entries":[
          {"id":101,"spent_date":"2026-11-09","hours":0.29,"notes":"-Broschyr PDF","billable":true,"billable_rate":1175.0,"is_running":false,
           "client":{"id":1,"name":"Videotech","currency":"SEK"},"project":{"id":34660912,"name":"Grafiskt arbete","code":null},"task":{"id":7,"name":"Design"}},
          {"id":102,"spent_date":"2026-11-10","hours":1.5,"notes":null,"billable":false,"billable_rate":null,"is_running":false,
           "client":{"id":2,"name":"WIO"},"project":{"id":36521583,"name":"Design"},"task":{"id":7,"name":"Design"}}
        ],"per_page":2000,"total_pages":1,"total_entries":2,"next_page":null,"previous_page":null,"page":1}
        """
        let page = try HarvestImporter.decodePage(Data(json.utf8))
        XCTAssertEqual(page.entries.count, 2)
        XCTAssertNil(page.nextPage)

        let store = makeStore { Date() }
        let first = store.importHarvest(page.entries)
        XCTAssertEqual(first, Store.ImportResult(added: 2, updated: 0, projects: 2))
        let again = store.importHarvest(page.entries)
        XCTAssertEqual(again, Store.ImportResult(added: 0, updated: 2, projects: 0))
        XCTAssertEqual(store.data.entries.count, 2)
        XCTAssertEqual(store.data.clients.count, 2)
        let imported = try XCTUnwrap(store.data.entries.first { $0.harvestId == 101 })
        XCTAssertEqual(imported.seconds, 1044)
        XCTAssertEqual(imported.comment, "-Broschyr PDF")
        XCTAssertEqual(imported.task, "Design")
        XCTAssertEqual(store.project(imported.projectId)?.rate, 1175)
    }

    func testReportRendersBundledTemplates() throws {
        var t = try XCTUnwrap(Day.date(from: "2026-11-09")).addingTimeInterval(9 * 3600)
        let store = makeStore { t }
        store.updateSettings { $0.senderName = "DAY Studio AB"; $0.senderDetails = "Skövde\nOrg.nr 000000-0000" }
        let project = try XCTUnwrap(store.addProject(clientName: "Videotech", name: "Grafiskt arbete", rate: 1175))
        store.addEntry(projectId: project.id, date: "2026-11-09", seconds: 5400, comment: "Broschyr <PDF> & annons")
        store.addEntry(projectId: project.id, date: "2026-11-10", seconds: 3600, comment: "Rollup")
        store.addEntry(projectId: project.id, date: "2026-11-20", seconds: 3600, comment: "Utanför perioden")
        t += 86400

        let request = ReportRequest(from: "2026-11-01", to: "2026-11-15")
        let payload = ReportRenderer.payload(store: store, request: request)
        XCTAssertEqual((payload["entries"] as? [[String: Any]])?.count, 2)

        for name in ["Standard", "Per projekt"] {
            let template = try String(contentsOf: Paths.bundled("Mallar/\(name).html"), encoding: .utf8)
            let html = try ReportRenderer.render(template: template, payload: payload)
            XCTAssertFalse(html.contains("{{"), "\(name): kvarlämnade taggar")
            XCTAssertTrue(html.contains("1–15 november 2026"), name)
            XCTAssertTrue(html.contains("2,50"), name)
            XCTAssertTrue(html.contains("2\u{00a0}937,50\u{00a0}kr"), name)
            XCTAssertTrue(html.contains("Broschyr &lt;PDF&gt; &amp; annons"), name)
            XCTAssertFalse(html.contains("Utanför perioden"), name)
            XCTAssertEqual(ReportRenderer.marginMM(inTemplate: template), name == "Standard" ? 18 : 20)
        }
        XCTAssertEqual(ReportRenderer.fileName(store: store, request: request), "Tidsrapport 2026-11-01–2026-11-15.pdf")
    }

    func testBrokenTemplateGivesReadableError() {
        XCTAssertThrowsError(try ReportRenderer.render(template: "{{#entries}}x", payload: ["from": "2026-11-01", "to": "2026-11-15"])) { error in
            XCTAssertTrue(error.localizedDescription.contains("stängs aldrig"), error.localizedDescription)
        }
    }

    func testReportPeriods() throws {
        let cal = ReportPeriod.swedishCalendar
        let today = try XCTUnwrap(Day.date(from: "2026-11-14"))
        func days(_ p: ReportPeriod) -> [String] {
            guard let r = p.range(today: today, calendar: cal) else { return [] }
            return [Day.string(from: r.from), Day.string(from: r.to)]
        }
        XCTAssertEqual(days(.firstHalf), ["2026-11-01", "2026-11-15"])
        XCTAssertEqual(days(.secondHalfPrevious), ["2026-10-16", "2026-10-31"])
        XCTAssertEqual(days(.thisMonth), ["2026-11-01", "2026-11-30"])
        XCTAssertEqual(days(.lastMonth), ["2026-10-01", "2026-10-31"])
        XCTAssertEqual(days(.thisWeek), ["2026-11-09", "2026-11-15"])
        XCTAssertEqual(days(.lastWeek), ["2026-11-02", "2026-11-08"])
        XCTAssertNil(ReportPeriod.custom.range(today: today, calendar: cal))
    }
}
