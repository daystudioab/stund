import SwiftUI
import WebKit
import StundKit

struct WebViewHost: NSViewRepresentable {
    let webView: WKWebView
    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

struct ReportView: View {
    @EnvironmentObject private var store: Store
    @StateObject private var controller = ReportController()

    @State private var period: ReportPeriod = Calendar.current.component(.day, from: Date()) >= 16 ? .firstHalf : .secondHalfPrevious
    @State private var customFrom = Date()
    @State private var customTo = Date()
    @State private var clientId = ""
    @State private var projectId = ""
    @State private var template = ""
    @State private var templates: [String] = []
    @State private var showAmounts = true
    @State private var title = "Tidsrapport"

    /// Allt som påverkar rapporten. När något ändras ritas förhandsvisningen om.
    private struct Signature: Equatable {
        var request: ReportRequest
        var template: String
    }

    private var range: (from: String, to: String) {
        if let r = period.range(today: Date()) { return (Day.string(from: r.from), Day.string(from: r.to)) }
        let a = Day.string(from: customFrom), b = Day.string(from: customTo)
        return a <= b ? (a, b) : (b, a)
    }

    private var request: ReportRequest {
        let r = range
        return ReportRequest(from: r.from, to: r.to, clientId: clientId.isEmpty ? nil : clientId, projectId: projectId.isEmpty ? nil : projectId,
                             showAmounts: showAmounts, title: title.isEmpty ? "Tidsrapport" : title)
    }

    private var projectChoices: [Project] {
        store.data.projects
            .filter { clientId.isEmpty || $0.clientId == clientId }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var totalSeconds: Int {
        let r = request
        return store.entries(from: r.from, to: r.to, clientId: r.clientId, projectId: r.projectId).reduce(0) { $0 + store.seconds(of: $1) }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 280)
            Divider()
            preview
        }
        .frame(minWidth: 900, minHeight: 600)
        .onAppear {
            showAmounts = store.data.settings.showAmounts
            reloadTemplates()
            refresh()
        }
        .onChange(of: Signature(request: request, template: template)) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Mallen kan ha ändrats i en annan app. Läs om när Stund blir aktiv igen.
            reloadTemplates()
            refresh()
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Section("Period") {
                    Picker("Period", selection: $period) {
                        ForEach(ReportPeriod.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                    if period == .custom {
                        DatePicker("Från", selection: $customFrom, displayedComponents: .date)
                        DatePicker("Till", selection: $customTo, displayedComponents: .date)
                    } else {
                        Text("\(range.from) – \(range.to)").foregroundColor(.secondary).font(.callout)
                    }
                }
                Section("Urval") {
                    Picker("Kund", selection: $clientId) {
                        Text("Alla kunder").tag("")
                        ForEach(store.sortedClients) { Text($0.name).tag($0.id) }
                    }
                    Picker("Projekt", selection: $projectId) {
                        Text("Alla projekt").tag("")
                        ForEach(projectChoices) { Text($0.name).tag($0.id) }
                    }
                }
                Section("Utseende") {
                    Picker("Mall", selection: $template) {
                        ForEach(templates, id: \.self) { Text($0).tag($0) }
                    }
                    TextField("Rubrik", text: $title)
                    Toggle("Visa belopp", isOn: $showAmounts)
                    HStack {
                        Button("Redigera mallen") { NSWorkspace.shared.open(Paths.templateURL(template)) }
                            .disabled(template.isEmpty)
                        Button("Mallmappen") { NSWorkspace.shared.open(Paths.templatesDir) }
                    }
                    Button("Ny mall från den här…", action: duplicateTemplate)
                        .disabled(template.isEmpty)
                }
            }
            .formStyle(.grouped)

            Divider()
            VStack(alignment: .leading, spacing: 10) {
                Text("\(TimeText.clock(totalSeconds)) timmar i urvalet").font(.callout).foregroundColor(.secondary)
                HStack {
                    Button("Skriv ut…") { controller.printReport() }
                    Spacer()
                    Button("Spara som PDF…") { controller.exportPDF(suggestedName: ReportRenderer.fileName(store: store, request: request)) }
                        .keyboardShortcut(.defaultAction)
                }
                .disabled(controller.error != nil)
            }
            .padding(14)
        }
        .onChange(of: clientId) { _ in
            if !projectId.isEmpty, !projectChoices.contains(where: { $0.id == projectId }) { projectId = "" }
        }
        .onChange(of: template) { name in
            if !name.isEmpty { store.updateSettings { $0.template = name } }
        }
        .onChange(of: showAmounts) { value in
            store.updateSettings { $0.showAmounts = value }
        }
    }

    private var preview: some View {
        ZStack {
            Color(nsColor: .underPageBackgroundColor)
            if let error = controller.error {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundColor(.orange)
                    Text("Rapporten kunde inte ritas").font(.headline)
                    Text(error).multilineTextAlignment(.center).foregroundColor(.secondary).textSelection(.enabled)
                }
                .padding(30)
            } else {
                // Papperet: A4-bredd med mallens marginal. Sidbrytningar syns först i PDF:en.
                WebViewHost(webView: controller.webView)
                    .padding(.horizontal, CGFloat(controller.marginMM) * 96 / 25.4)
                    .padding(.vertical, CGFloat(controller.marginMM) * 96 / 25.4)
                    .frame(maxWidth: 794)
                    .background(Color.white)
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 2)
                    .padding(.vertical, 20)
                    .padding(.horizontal, 20)
            }
        }
    }

    private func reloadTemplates() {
        Paths.installDefaultTemplates()
        templates = Paths.templateNames()
        if !templates.contains(template) {
            template = templates.first { $0 == store.data.settings.template } ?? templates.first ?? ""
        }
    }

    private func refresh() {
        guard !template.isEmpty else {
            controller.error = "Det finns inga mallar i mallmappen."
            return
        }
        controller.load(store: store, request: request, templateName: template)
    }

    /// Kopierar den valda mallen till en ny fil som går att formge fritt, och öppnar den.
    private func duplicateTemplate() {
        let fm = FileManager.default
        var name = template + " kopia"
        var n = 2
        while fm.fileExists(atPath: Paths.templateURL(name).path) {
            name = "\(template) kopia \(n)"
            n += 1
        }
        do {
            try fm.copyItem(at: Paths.templateURL(template), to: Paths.templateURL(name))
            reloadTemplates()
            template = name
            NSWorkspace.shared.open(Paths.templateURL(name))
        } catch {
            controller.error = "Kunde inte kopiera mallen: \(error.localizedDescription)"
        }
    }
}
