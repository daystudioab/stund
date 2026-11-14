import AppKit
import Combine
import WebKit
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
            var html = try ReportRenderer.render(template: template, payload: ReportRenderer.payload(store: store, request: request))
            html = ReportController.withPrintScale(html)
            try FileManager.default.createDirectory(at: Paths.templatesDir, withIntermediateDirectories: true)
            try html.write(to: previewURL, atomically: true, encoding: .utf8)
            marginMM = ReportRenderer.marginMM(inTemplate: template)
            error = nil
            webView.loadFileURL(previewURL, allowingReadAccessTo: Paths.templatesDir)
        } catch let problem {
            error = problem.localizedDescription
        }
    }

    /// WebKit räknar en CSS-pixel som en hel punkt vid utskrift, vilket gör allt en tredjedel för stort.
    /// Zoomen gör att 1 pt i mallen blir 1 pt på papperet. Den gäller bara utskrift och PDF.
    static func withPrintScale(_ html: String) -> String {
        let style = "<style>@media print { html { zoom: 0.75; } }</style>"
        if let range = html.range(of: "</head>", options: .caseInsensitive) {
            return html.replacingCharacters(in: range, with: style + "</head>")
        }
        return style + html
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

    /// Skriver ut på A4 med mallens marginal. Med `saveTo` sparas resultatet direkt som PDF, sida för sida.
    func runPrint(saveTo url: URL?) {
        guard let window = webView.window else {
            onPrintFinished?(false)
            return
        }
        let info = NSPrintInfo()
        let margin = CGFloat(marginMM) * 72 / 25.4
        info.paperSize = NSSize(width: 595.28, height: 841.89)
        info.orientation = .portrait
        info.topMargin = margin
        info.bottomMargin = margin
        info.leftMargin = margin
        info.rightMargin = margin
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        if let url {
            info.jobDisposition = .save
            info.dictionary().setObject(url, forKey: NSPrintInfo.AttributeKey.jobSavingURL.rawValue as NSString)
        }
        savingURL = url

        let operation = webView.printOperation(with: info)
        operation.showsPrintPanel = url == nil
        operation.showsProgressPanel = url == nil
        operation.view?.frame = NSRect(x: 0, y: 0, width: info.paperSize.width, height: info.paperSize.height)
        operation.runModal(for: window, delegate: self, didRun: #selector(printDidRun(_:success:contextInfo:)), contextInfo: nil)
    }

    @objc private func printDidRun(_ operation: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?) {
        if success, let url = savingURL, onPrintFinished == nil {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
        savingURL = nil
        onPrintFinished?(success)
    }
}
