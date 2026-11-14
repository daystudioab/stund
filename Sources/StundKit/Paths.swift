import Foundation

public enum Paths {
    /// ~/Library/Application Support/Stund (eller STUND_HOME, som används i tester och CI).
    public static var appSupport: URL {
        if let custom = ProcessInfo.processInfo.environment["STUND_HOME"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Stund", isDirectory: true)
    }

    public static var dataFile: URL { appSupport.appendingPathComponent("stund.json") }
    public static var templatesDir: URL { appSupport.appendingPathComponent("Mallar", isDirectory: true) }

    /// Filer som följer med appen. I den byggda appen ligger de i Contents/Resources,
    /// under utveckling (`swift run`, `swift test`) i repots Resources-mapp.
    public static func bundled(_ relativePath: String) -> URL {
        if let res = Bundle.main.resourceURL {
            let url = res.appendingPathComponent(relativePath)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources").appendingPathComponent(relativePath)
    }

    public static var reportEngine: URL { bundled("report/render.js") }

    /// Lägger appens startmallar i mallmappen. Befintliga filer rörs aldrig.
    public static func installDefaultTemplates() {
        let fm = FileManager.default
        try? fm.createDirectory(at: templatesDir, withIntermediateDirectories: true)
        let source = bundled("Mallar")
        guard let files = try? fm.contentsOfDirectory(at: source, includingPropertiesForKeys: nil) else { return }
        for file in files where file.pathExtension.lowercased() == "html" {
            let target = templatesDir.appendingPathComponent(file.lastPathComponent)
            if !fm.fileExists(atPath: target.path) { try? fm.copyItem(at: file, to: target) }
        }
    }

    /// Mallarnas namn (filnamn utan .html), sorterade.
    public static func templateNames() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: templatesDir, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension.lowercased() == "html" && !$0.lastPathComponent.hasPrefix(".") }
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    public static func templateURL(_ name: String) -> URL { templatesDir.appendingPathComponent(name + ".html") }
}
