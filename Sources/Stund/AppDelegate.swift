import AppKit
import SwiftUI
import Combine
import StundKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = Store()
    private let windows = WindowManager()
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private var ticker: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var exportController: ReportController?
    private var exportWindow: NSWindow?

    /// Bredden på play/paus-ytan längst till vänster i menyradsknappen.
    private let quickZoneWidth: CGFloat = 26

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        Paths.installDefaultTemplates()
        if args.contains("--seed-demo") { DemoData.seed(store) }
        buildMainMenu()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.target = self
            button.action = #selector(statusClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeading
            button.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        }
        statusItem = item

        let actions = PanelActions(
            openTimes: { [weak self] in self?.openTimes() },
            openReport: { [weak self] in self?.openReport() },
            openProjects: { [weak self] in self?.openProjects() },
            openSettings: { [weak self] in self?.openSettings() },
            quit: { NSApp.terminate(nil) }
        )
        popover.behavior = .transient
        popover.animates = false
        popover.contentSize = NSSize(width: PanelView.size.width, height: PanelView.size.height)
        popover.contentViewController = NSHostingController(rootView: PanelView(actions: actions).environmentObject(store))

        store.$data
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshStatus() }
            .store(in: &cancellables)
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.refreshStatus() }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
        refreshStatus()

        if let i = args.firstIndex(of: "--export-pdf"), i + 1 < args.count {
            exportPDFAndQuit(to: args[i + 1])
        } else if args.contains("--show-panel") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.togglePopover() }
        } else if args.contains("--show-times") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.openTimes() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.save()
    }

    // MARK: Menyraden

    private func refreshStatus() {
        guard let button = statusItem?.button else { return }
        let running = store.running
        let symbol = running != nil ? "pause.fill" : "play.fill"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: running != nil ? "Stoppa klockan" : "Starta klockan")
        image?.isTemplate = true
        button.image = image
        let seconds = running.map { store.seconds(of: $0) } ?? store.totalSeconds(on: store.today)
        button.title = " " + TimeText.clock(seconds)
        if let running {
            let project = store.project(running.projectId)?.name ?? ""
            button.toolTip = running.comment.isEmpty ? project : "\(project) – \(running.comment)"
        } else {
            button.toolTip = "Stund – klicka på play för att fortsätta, på tiden för att öppna"
        }
    }

    @objc private func statusClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let secondary = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        var onQuickZone = false
        if let event {
            onQuickZone = sender.convert(event.locationInWindow, from: nil).x <= quickZoneWidth
        }
        if (secondary || onQuickZone) && !popover.isShown && store.toggle() {
            refreshStatus()
            return
        }
        togglePopover()
    }

    private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem?.button else { return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    // MARK: Fönster

    private func openTimes() {
        popover.performClose(nil)
        windows.show("times", title: "Tider", size: NSSize(width: 720, height: 560)) {
            TimesView().environmentObject(store)
        }
    }

    private func openReport() {
        popover.performClose(nil)
        windows.show("report", title: "Tidsrapport", size: NSSize(width: 1080, height: 760)) {
            ReportView().environmentObject(store)
        }
    }

    private func openProjects() {
        popover.performClose(nil)
        windows.show("projects", title: "Kunder och projekt", size: NSSize(width: 620, height: 520)) {
            ProjectsView().environmentObject(store)
        }
    }

    private func openSettings() {
        popover.performClose(nil)
        windows.show("settings", title: "Inställningar", size: NSSize(width: 520, height: 420)) {
            SettingsView().environmentObject(store)
        }
    }

    /// En app utan Dock-ikon behöver ändå en huvudmeny för att ⌘C, ⌘V, ⌘A och ⌘Q ska fungera i textfält.
    private func buildMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Avsluta Stund", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Redigera")
        edit.addItem(withTitle: "Ångra", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Gör om", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Klipp ut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Kopiera", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Klistra in", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Markera allt", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let window = NSMenu(title: "Fönster")
        window.addItem(withTitle: "Stäng", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = window
        main.addItem(windowItem)

        NSApp.mainMenu = main
    }

    // MARK: Utan gränssnitt (används i CI för att prova PDF-exporten)

    private func exportPDFAndQuit(to path: String) {
        let controller = ReportController()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 1000), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = controller.webView
        window.orderFrontRegardless()
        exportController = controller
        exportWindow = window

        let today = Date()
        let range = ReportPeriod.thisMonth.range(today: today) ?? (from: today, to: today)
        let request = ReportRequest(from: Day.string(from: range.from), to: Day.string(from: range.to))
        let template = Paths.templateNames().first { $0 == store.data.settings.template } ?? Paths.templateNames().first ?? "Standard"
        var started = false
        controller.onLoaded = { [weak controller] in
            guard !started else { return }
            started = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                controller?.runPrint(saveTo: URL(fileURLWithPath: path))
            }
        }
        controller.onPrintFinished = { ok in exit(ok ? 0 : 1) }
        controller.load(store: store, request: request, templateName: template)
        if controller.error != nil {
            FileHandle.standardError.write(Data("Stund: \(controller.error ?? "")\n".utf8))
            exit(2)
        }
    }
}

/// Håller reda på appens vanliga fönster, ett per sort.
final class WindowManager {
    private var windows: [String: NSWindow] = [:]

    func show<Content: View>(_ key: String, title: String, size: NSSize, @ViewBuilder content: () -> Content) {
        if let existing = windows[key] {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = title
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: content())
        window.setContentSize(size)
        window.center()
        windows[key] = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

/// Exempeldata för skärmdumpar och röktest. Rör aldrig en datafil som redan har innehåll.
enum DemoData {
    static func seed(_ store: Store) {
        guard store.data.projects.isEmpty else { return }
        store.updateSettings {
            $0.senderName = "DAY Studio AB"
            $0.senderDetails = "Exempelgatan 1, 541 00 Skövde\nOrg.nr 000000-0000"
        }
        guard let design = store.addProject(clientName: "Exempelkund AB", name: "Grafiskt arbete"),
              let web = store.addProject(clientName: "Exempelkund AB", name: "Webb"),
              let other = store.addProject(clientName: "Andra kunden", name: "Design") else { return }
        let comments = ["Broschyr PDF", "Annons, korrektur", "Bildspel till mässan", "Rollup och skyltar", "Möte om höstkampanjen samt genomgång av nya mallar", "Retusch produktbilder"]
        let today = store.today
        for back in 1...12 {
            let day = Day.offset(today, by: -back)
            guard day.prefix(7) == today.prefix(7) else { continue }
            for n in 0..<(back % 3 + 1) {
                let project = n == 2 ? web : design
                store.addEntry(projectId: project.id, date: day, seconds: 900 * (1 + (back * 7 + n * 3) % 9), comment: comments[(back + n) % comments.count])
            }
        }
        store.addEntry(projectId: other.id, date: today, seconds: 2700, comment: "Skisser logotyp")
        store.addEntry(projectId: web.id, date: today, seconds: 4500, comment: "Startsida, mobilvy")
        store.start(projectId: design.id, comment: "Broschyr PDF")
    }
}
