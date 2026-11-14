import SwiftUI
import AppKit
import CoreText
import StundKit

/// Utseendet från dashboarden DAY: vita kort på ljusgrå botten, mörka primärknappar, blå accent.
enum Theme {
    static let fg = Color(hex: 0x1A1C26)
    static let fg2 = Color(hex: 0x3F4452)
    static let muted = Color(hex: 0x6B7080)
    static let faint = Color(hex: 0x6F7484)
    static let line = Color(hex: 0xE9EAEF)
    static let lineStrong = Color(hex: 0xD6D8E0)
    static let soft = Color(hex: 0xF3F4F7)
    static let ink = Color(hex: 0x171A26)
    static let blue = Color(hex: 0x4F5ED8)
    static let blueSoft = Color(hex: 0xE9ECFC)
    static let greenInk = Color(hex: 0x067647)
    static let greenSoft = Color(hex: 0xECFDF3)
    static let redInk = Color(hex: 0xB42318)
    static let formBackground = Color(hex: 0xFBFBFD)

    enum Weight: String {
        case regular = "Regular", medium = "Medium", semibold = "SemiBold", bold = "Bold"
    }

    /// Sora – all vanlig text.
    static func ui(_ size: CGFloat, _ weight: Weight = .regular) -> Font {
        .custom("Sora-\(weight.rawValue)", fixedSize: size)
    }

    /// Space Grotesk – tider och summor.
    static func sum(_ size: CGFloat, _ weight: Weight = .semibold) -> Font {
        let name = weight == .regular ? "Medium" : weight.rawValue
        return Font.custom("SpaceGrotesk-\(name)", fixedSize: size).monospacedDigit()
    }

    /// Geist Mono – små versala etiketter.
    static func mono(_ size: CGFloat, _ weight: Weight = .medium) -> Font {
        let name = weight == .bold ? "SemiBold" : weight.rawValue
        return .custom("GeistMono-\(name)", fixedSize: size)
    }

    /// Gör appens egna typsnitt tillgängliga. Saknas filerna används systemets typsnitt.
    static func registerFonts() {
        let folder = Paths.bundled("Fonts")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension.lowercased() == "ttf" {
            CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
}

/// Vitt kort med tunn kant och mjuk skugga.
struct CardBackground: ViewModifier {
    var radius: CGFloat = 16
    var border: Color = Theme.line

    func body(content: Content) -> some View {
        content
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(border, lineWidth: 1))
            .shadow(color: Theme.ink.opacity(0.07), radius: 10, x: 0, y: 6)
    }
}

extension View {
    func card(radius: CGFloat = 16, border: Color = Theme.line) -> some View {
        modifier(CardBackground(radius: radius, border: border))
    }
}

/// Mörk primärknapp.
struct PrimaryButtonStyle: ButtonStyle {
    var radius: CGFloat = 10
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(13, .semibold))
            .foregroundColor(.white)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.ink))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .contentShape(Rectangle())
    }
}

/// Vit knapp med kant.
struct OutlineButtonStyle: ButtonStyle {
    var radius: CGFloat = 10
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(13, .semibold))
            .foregroundColor(Theme.fg2)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(configuration.isPressed ? Theme.soft : Color.white))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Theme.lineStrong, lineWidth: 1))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Rectangle())
    }
}

/// Knapp utan ram, för ikoner och textlänkar.
struct GhostButtonStyle: ButtonStyle {
    var color: Color = Theme.muted

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(color)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(configuration.isPressed ? Theme.soft : Color.clear))
            .contentShape(Rectangle())
    }
}

/// Inmatningsfält på ljusgrå botten.
struct SoftField: ViewModifier {
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(Theme.ui(13))
            .foregroundColor(Theme.fg)
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.soft))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.lineStrong, lineWidth: 1))
    }
}

/// Liten versal etikett.
struct MonoLabel: View {
    let text: String
    var color: Color = Theme.faint

    var body: some View {
        Text(text.uppercased())
            .font(Theme.mono(10.5))
            .tracking(1.2)
            .foregroundColor(color)
    }
}

/// Statusmärke med punkt.
struct Pill: View {
    let text: String
    var ink: Color = Theme.greenInk
    var background: Color = Theme.greenSoft

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(ink).frame(width: 6, height: 6)
            Text(text).font(Theme.ui(11, .medium)).foregroundColor(ink)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .background(Capsule().fill(background))
    }
}
