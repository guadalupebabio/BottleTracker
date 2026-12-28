import SwiftUI

/// The colors for day and night.
///
/// By day a sun rises behind the bottle screen, and the second screen is one flat pink.
/// At night both stay almost black, and the letters and the button carry the color.
struct Theme {
    let isDark: Bool
    /// The second screen's one color. nil on the bottle screen.
    let flat: RGB?
    /// Text
    private(set) var ink: Color
    let onButton: Color
    let pill: Color
    let line: Color
    // The rising color, from just logged to past the time between bottles.
    let sky, haze, sun, amber: RGB
    /// The color is full after this many minutes.
    let closeTime: Double
    /// Minutes since the bottle that is shown.
    private(set) var minutes = 0.0

    static let darkScreen = RGB(10, 12, 16)

    static let pink = RGB(247, 186, 201)
    static let nightPink = RGB(246, 150, 176)

    static func current(at date: Date, minutes: Double, settings: Preferences, second: Bool = false) -> Theme {
        let theme = settings.isNight(at: date) ? night(settings.closeTime, second) : day(settings.closeTime, second)
        return theme.showing(minutes)
    }

    private static func day(_ closeTime: Double, _ second: Bool) -> Theme {
        let ink = RGB(20, 38, 58).color
        return Theme(isDark: false, flat: second ? pink : nil, ink: ink, onButton: .white, pill: .white.opacity(0.45), line: ink.opacity(0.16),
                     sky: RGB(185, 214, 246), haze: RGB(250, 229, 203), sun: RGB(255, 210, 94), amber: RGB(255, 179, 71),
                     closeTime: closeTime)
    }

    private static func night(_ closeTime: Double, _ second: Bool) -> Theme {
        Theme(isDark: true, flat: second ? nightPink : nil, ink: (second ? nightPink : RGB(127, 163, 203)).color, onButton: darkScreen.color,
              pill: .white.opacity(0.08), line: .white.opacity(0.1),
              sky: RGB(127, 163, 203), haze: RGB(205, 176, 138), sun: RGB(219, 164, 54), amber: RGB(224, 122, 44),
              closeTime: closeTime)
    }

    /// The same theme for another moment. At night the bottle screen's text takes the color of that moment.
    /// The second screen never changes color.
    func showing(_ minutes: Double) -> Theme {
        var theme = self
        theme.minutes = minutes
        if isDark, flat == nil {
            let progress = max(0, minutes) / closeTime
            let color: RGB
            if progress < 0.5 {
                color = sky.mixed(with: haze, progress * 2)
            } else if progress < 1 {
                color = haze.mixed(with: sun, progress * 2 - 1)
            } else {
                color = sun.mixed(with: amber, (progress - 1) * 3)
            }
            theme.ink = color.color
        }
        return theme
    }
}

struct RGB {
    let red, green, blue: Double

    init(_ red: Double, _ green: Double, _ blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    var color: Color { Color(red: red / 255, green: green / 255, blue: blue / 255) }

    func mixed(with other: RGB, _ amount: Double) -> RGB {
        let k = min(1, max(0, amount))
        return RGB(red + (other.red - red) * k, green + (other.green - green) * k, blue + (other.blue - blue) * k)
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme.current(at: .now, minutes: 0, settings: Preferences())
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}
