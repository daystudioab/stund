import AppKit
import Combine
import WebKit
import PDFKit
import UniformTypeIdentifiers
import StundKit

/// Äger webbvyn som visar rapporten och sköter utskrift och PDF.
final class ReportController: NSObject, ObservableObject, WKNavigationDelegate {
    let webView: WKWebView
    @Published var error: String?
    @Published var marginMM: Double = 16

    var onLoaded: (() -> Void)?
    var onPrintFinished: ((Bool) -> Void)?

    private var savingURL: URL?
    private var printingDocument: PDFDocument?
    /// Den färdiga rapporten skrivs hit, bredvid mallarna, så att bilder och typsnitt i mallmappen går att länka.
    private let previewURL = Paths.templatesDir.appendingPathComponent(".stund-rapport.html")

    override init() {
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 794, height: 1123), configuration: WKWebViewConfiguration())
        super.init()
        webView.navigationDelegate = self
    }

    func load(store: Store, request: ReportRequest, templateName: String) {
        do {
            guard let template = try? String(contentsOf: Paths.templateURL(templateName), encoding: .utf8) else {
                throw ReportError.script("Kunde inte läsa mallen \(templateName).html i mallmappen.")
            }
            let html = try ReportRenderer.render(template: template, payload: ReportRenderer.payload(store: store, request: request))
            try FileManager.default.createDirectory(at: Paths.templatesDir, withIntermediateDirectories: true)
            try html.write(to: previewURL, atomically: true, encoding: .utf8)
            marginMM = ReportRenderer.marginMM(inTemplate: template)
            error = nil
            webView.loadFileURL(previewURL, allowingReadAccessTo: Paths.templatesDir)
        } catch let problem {
            error = problem.localizedDescription
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        onLoaded?()
    }

    // MARK: Utskrift och PDF

    func exportPDF(suggestedName: String) {
        guard let window = webView.window else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = suggestedName
        panel.canCreateDirectories = true
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            // Låt spara-panelen stängas innan utskriften startar.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self?.runPrint(saveTo: url) }
        }
    }

    func printReport() {
        runPrint(saveTo: nil)
    }

    /// WebKit räknar en CSS-pixel som en hel punkt vid utskrift, så allt blir en tredjedel för stort.
    /// Därför ritas rapporten först på ett större ark och skalas sedan ner till A4.
    /// Då blir 1 pt i mallen 1 pt på papperet, och sidbrytningarna hamnar rätt.
    private static let printScale: CGFloat = 0.75
    private static let a4 = CGSize(width: 595.28, height: 841.89)

    private var rawURL: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("stund-rapport-\(ProcessInfo.processInfo.processIdentifier).pdf")
    }

    private var printURL: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("stund-utskrift-\(ProcessInfo.processInfo.processIdentifier).pdf")
    }

    /// Gör rapporten till en A4-PDF med mallens marginal. Med `saveTo` sparas den dit, annars öppnas utskriftsdialogen.
    func runPrint(saveTo url: URL?) {
        guard let window = webView.window else {
            onPrintFinished?(false)
            return
        }
        let scale = ReportController.printScale
        let info = NSPrintInfo()
        let margin = CGFloat(marginMM) * 72 / 25.4 / scale
        info.paperSize = NSSize(width: ReportController.a4.width / scale, height: ReportController.a4.height / scale)
        info.orientation = .portrait
        info.topMargin = margin
        info.bottomMargin = margin
        info.leftMargin = margin
        info.rightMargin = margin
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        try? FileManager.default.removeItem(at: rawURL)
        info.jobDisposition = .save
        info.dictionary().setObject(rawURL, forKey: NSPrintInfo.AttributeKey.jobSavingURL.rawValue as NSString)
        savingURL = url

        let operation = webView.printOperation(with: info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        operation.view?.frame = NSRect(x: 0, y: 0, width: info.paperSize.width, height: info.paperSize.height)
        operation.runModal(for: window, delegate: self, didRun: #selector(printDidRun(_:success:contextInfo:)), contextInfo: nil)
    }

    @objc private func printDidRun(_ operation: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?) {
        let target = savingURL
        savingURL = nil
        let scaled = success && ReportController.scalePDF(from: rawURL, to: target ?? printURL, size: ReportController.a4)
        try? FileManager.default.removeItem(at: rawURL)
        guard scaled else {
            error = "Det gick inte att skapa PDF:en."
            onPrintFinished?(false)
            return
        }
        if let target {
            if onPrintFinished == nil { NSWorkspace.shared.activateFileViewerSelecting([target]) }
            onPrintFinished?(true)
        } else {
            // Vänta tills den första utskriften är helt avslutad innan dialogen visas.
            DispatchQueue.main.async { [weak self] in self?.showPrintDialog() }
        }
    }

    private func showPrintDialog() {
        guard let window = webView.window, let document = PDFDocument(url: printURL) else { return }
        let info = NSPrintInfo()
        info.paperSize = NSSize(width: ReportController.a4.width, height: ReportController.a4.height)
        info.topMargin = 0
        info.bottomMargin = 0
        info.leftMargin = 0
        info.rightMargin = 0
        guard let operation = document.printOperation(for: info, scalingMode: .pageScaleNone, autoRotate: false) else { return }
        printingDocument = document
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }

    /// Ritar om varje sida i en PDF i en ny sidstorlek. Texten förblir text.
    static func scalePDF(from source: URL, to target: URL, size: CGSize) -> Bool {
        guard let document = CGPDFDocument(source as CFURL), document.numberOfPages > 0 else { return false }
        var box = CGRect(origin: .zero, size: size)
        guard let context = CGContext(target as CFURL, mediaBox: &box, nil) else { return false }
        for number in 1...document.numberOfPages {
            guard let page = document.page(at: number) else { continue }
            let original = page.getBoxRect(.mediaBox)
            guard original.width > 0, original.height > 0 else { continue }
            context.beginPDFPage(nil)
            context.scaleBy(x: size.width / original.width, y: size.height / original.height)
            context.translateBy(x: -original.minX, y: -original.minY)
            context.drawPDFPage(page)
            context.endPDFPage()
        }
        context.closePDF()
        return true
    }
}
