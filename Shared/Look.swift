import SwiftUI

enum Look {
    static func font(_ size: CGFloat, _ weight: Weight = .medium) -> Font {
        .custom(weight.rawValue, fixedSize: size)
    }

    /// Letters set closer together. The last letter keeps its own width:
    /// with the spacing taken off it too, its right edge would be cut.
    static func tight(_ string: String, by amount: CGFloat) -> Text {
        guard string.count > 1 else { return Text(verbatim: string) }
        let start = Text(verbatim: String(string.dropLast())).tracking(amount)
        let end = Text(verbatim: String(string.suffix(1)))
        return Text("\(start)\(end)")
    }

    /// The width of every value in settings: the hours, ml and oz, the names.
    static let valueWidth: CGFloat = 120

    /// The intro's typeface.
    static func serif(_ size: CGFloat) -> Font {
        .custom("InstrumentSerif-Regular", fixedSize: size)
    }

    enum Weight: String {
        case regular = "SchibstedGrotesk-Regular"
        case medium = "SchibstedGrotesk-Medium"
    }
}

/// The rising sun: a clear sky right after a bottle, then a soft sun that comes up from below the screen.
/// It is fully up once the time between bottles has passed, and turns warmer after that.
struct Rise: View, Animatable {
    var minutes: Double
    let theme: Theme
    /// The sun is drawn for a screen 844 points tall and scaled to fit. The widget gives its own scale.
    let scale: Double?

    init(_ theme: Theme, scale: Double? = nil) {
        self.theme = theme
        self.scale = scale
        minutes = theme.minutes
    }

    var animatableData: Double {
        get { minutes }
        set { minutes = newValue }
    }

    var body: some View {
        GeometryReader { space in
            let progress = max(0, minutes) / theme.closeTime
            let up = min(1, progress)
            let over = min(1, max(0, (progress - 1) * 3))
            let sun = 60 + 110 * up + 120 * over
            let haze = sun + 90 + 160 * up
            let sky = sun + 200 + 420 * up
            let fit = scale ?? Double(space.size.height) / 844
            RadialGradient(stops: [
                Gradient.Stop(color: theme.sun.mixed(with: theme.amber, over).color, location: 0),
                Gradient.Stop(color: theme.sun.color, location: CGFloat(sun / sky)),
                Gradient.Stop(color: theme.haze.color, location: CGFloat(haze / sky)),
                Gradient.Stop(color: theme.sky.mixed(with: theme.haze, over).color, location: 1)
            ], center: UnitPoint(x: 0.5, y: CGFloat(1.28 - 0.7 * up)), startRadius: 0, endRadius: CGFloat(sky * fit))
        }
    }
}

/// The background of every screen and of the widget.
struct Backdrop: View {
    let theme: Theme
    var scale: Double? = nil

    var body: some View {
        if theme.isDark {
            Theme.darkScreen.color
        } else if let flat = theme.flat {
            flat.color
        } else {
            Rise(theme, scale: scale)
        }
    }
}

/// The small bottle on the widget button.
struct BottleIcon: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        // Nipple
        path.move(to: CGPoint(x: 14.5, y: 10))
        path.addQuadCurve(to: CGPoint(x: 17, y: 6), control: CGPoint(x: 15, y: 6.5))
        path.addQuadCurve(to: CGPoint(x: 19, y: 2.5), control: CGPoint(x: 17, y: 2.5))
        path.addQuadCurve(to: CGPoint(x: 21, y: 6), control: CGPoint(x: 21, y: 2.5))
        path.addQuadCurve(to: CGPoint(x: 23.5, y: 10), control: CGPoint(x: 23, y: 6.5))
        path.closeSubpath()
        // Collar
        path.addRect(CGRect(x: 12, y: 10, width: 14, height: 4))
        // Body
        path.move(to: CGPoint(x: 12.5, y: 14))
        path.addQuadCurve(to: CGPoint(x: 10.5, y: 19), control: CGPoint(x: 10.5, y: 16))
        path.addLine(to: CGPoint(x: 10.5, y: 32))
        path.addQuadCurve(to: CGPoint(x: 14, y: 35.5), control: CGPoint(x: 10.5, y: 35.5))
        path.addLine(to: CGPoint(x: 24, y: 35.5))
        path.addQuadCurve(to: CGPoint(x: 27.5, y: 32), control: CGPoint(x: 27.5, y: 35.5))
        path.addLine(to: CGPoint(x: 27.5, y: 19))
        path.addQuadCurve(to: CGPoint(x: 25.5, y: 14), control: CGPoint(x: 27.5, y: 16))
        // Milk line
        path.move(to: CGPoint(x: 10.5, y: 24))
        path.addLine(to: CGPoint(x: 27.5, y: 24))

        let scale = min(rect.width, rect.height) / 38
        return path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: scale, y: scale))
    }
}
