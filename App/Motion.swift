import SwiftUI

/// One set of curves for everything that moves, so the app feels like one thing.
enum Motion {
    /// After a swipe between the two screens. A spring, so it can be caught and turned around on the way.
    static let settle = Animation.spring(duration: 0.5, bounce: 0)
    /// Settings and history come up like an iOS sheet: quick off the finger, with a soft landing.
    static let sheetIn = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.5)
    /// They leave the same way, a little faster.
    static let sheetOut = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.4)
    /// Small things: a switch, a value rolling open, a wheel appearing.
    static let quick = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.2)
    /// A button going down under the finger.
    static let press = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.16)
}
