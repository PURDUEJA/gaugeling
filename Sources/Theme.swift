import SwiftUI

enum Decor { case koi, star }

enum ThemeName: String, CaseIterable {
    case midnight = "Midnight", softLight = "Soft Light", forest = "Forest", koi = "Koi Pond", star = "Starlight"

    var decor: Decor? { self == .koi ? .koi : self == .star ? .star : nil }
}

struct Theme {
    var isLight = false
    var background, card, text, secondary, track, load, cool, warm, hot: Color
    // Extras, only ever set for the koi and star themes.
    var dialRider: Decor?, barRider: Decor?, scenery: Decor?

    func temperature(_ celsius: Double) -> Color {
        celsius >= 95 ? hot : celsius >= 80 ? warm : cool
    }

    private static func dark(_ background: UInt32, _ card: UInt32, load: UInt32, cool: UInt32, warm: UInt32, hot: UInt32) -> Theme {
        Theme(background: Color(hex: background), card: Color(hex: card), text: .white, secondary: .white.opacity(0.66),
              track: .white.opacity(0.09), load: Color(hex: load), cool: Color(hex: cool), warm: Color(hex: warm), hot: Color(hex: hot))
    }

    static func named(_ name: ThemeName) -> Theme {
        switch name {
        case .midnight: dark(0x131318, 0x1E1E26, load: 0x8C5CFF, cool: 0x33C7D1, warm: 0xFFB340, hot: 0xFF5C61)
        case .forest: dark(0x101A14, 0x1A2920, load: 0x7CC67F, cool: 0x74C9DA, warm: 0xF2B84B, hot: 0xFF6B5E)
        case .koi: dark(0x08272F, 0x0F3640, load: 0xFF8350, cool: 0x7EDCCB, warm: 0xFFD166, hot: 0xFF4866)
        case .star: dark(0x0A0B1F, 0x171938, load: 0xFFD36E, cool: 0x93B9FF, warm: 0xFFA25C, hot: 0xFF5C7C)
        case .softLight:
            Theme(isLight: true, background: Color(hex: 0xF1EDE7), card: Color(hex: 0xFFFDFA), text: Color(hex: 0x2C2A35),
                  secondary: Color(hex: 0x68646F), track: Color(hex: 0x2C2A35).opacity(0.09),
                  load: Color(hex: 0x8374DB), cool: Color(hex: 0x1C7C80), warm: Color(hex: 0xA86200), hot: Color(hex: 0xC4343C))
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

private struct ThemeKey: EnvironmentKey { static let defaultValue = Theme.named(.midnight) }

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

struct ThemeSettings: DynamicProperty {
    @AppStorage("theme") var name = ThemeName.midnight
    @AppStorage("dialRiders") var dialRiders = true
    @AppStorage("barRiders") var barRiders = true
    @AppStorage("scenery") var scenery = true
    @AppStorage("themedIcon") var themedIcon = true

    var menuBarIcon: String {
        switch themedIcon ? name.decor : nil {
        case .koi: "fish.fill"
        case .star: "star.fill"
        case nil: "gauge.with.dots.needle.50percent"
        }
    }
}

private struct Themed: ViewModifier {
    let allowsScenery: Bool
    private let settings = ThemeSettings()

    init(allowsScenery: Bool) { self.allowsScenery = allowsScenery }

    func body(content: Content) -> some View {
        let theme = resolved
        content
            .foregroundStyle(theme.text)
            .environment(\.theme, theme)
            .environment(\.colorScheme, theme.isLight ? .light : .dark)
            .preferredColorScheme(theme.isLight ? .light : .dark)
    }

    private var resolved: Theme {
        var theme = Theme.named(settings.name)
        let decor = settings.name.decor
        if settings.dialRiders { theme.dialRider = decor }
        if settings.barRiders { theme.barRider = decor }
        if settings.scenery && allowsScenery, decor != nil {
            theme.scenery = decor
            theme.card = theme.card.opacity(0.8)   // lets the scenery show through a little
        }
        return theme
    }
}

extension View {
    /// Applies the chosen theme to everything inside.
    func themed(scenery: Bool = false) -> some View { modifier(Themed(allowsScenery: scenery)) }
}

/// The choices in the dashboard's Theme button and in the menu bar.
struct ThemeMenuItems: View {
    private let settings = ThemeSettings()

    var body: some View {
        Picker("Theme", selection: settings.$name) {
            ForEach(ThemeName.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.inline).labelsHidden()
        if let decor = settings.name.decor {
            Divider()
            Toggle(decor == .koi ? "Koi on the Dials" : "Stars on the Dials", isOn: settings.$dialRiders)
            Toggle(decor == .koi ? "Koi on the Bars" : "Stars on the Bars", isOn: settings.$barRiders)
            Toggle(decor == .koi ? "Koi Pond Background" : "Night Sky Background", isOn: settings.$scenery)
            Toggle(decor == .koi ? "Fish Menu Bar Icon" : "Star Menu Bar Icon", isOn: settings.$themedIcon)
        }
    }
}
