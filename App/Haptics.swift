import CoreHaptics
import UIKit

/// The feel of logging: light ticks that slow down like a dial, then one firm tap.
@MainActor
final class Haptics {
    static let rewindTime: TimeInterval = 1.1
    private static let ticks = 11

    private var engine: CHHapticEngine?

    init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        engine = try? CHHapticEngine()
        engine?.isAutoShutdownEnabled = true
    }

    func tap() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func rewind() {
        guard let engine else { return }
        var events = (1...Self.ticks).map { tick -> CHHapticEvent in
            // The same slowing curve as the number on screen.
            let progress = 1 - pow(1 - Double(tick) / Double(Self.ticks + 1), 1.0 / 3.0)
            return event(at: progress * Self.rewindTime, intensity: 0.4, sharpness: 0.7)
        }
        events.append(event(at: Self.rewindTime, intensity: 1, sharpness: 0.4))
        do {
            try engine.start()
            let player = try engine.makePlayer(with: CHHapticPattern(events: events, parameters: []))
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            tap()
        }
    }

    private func event(at time: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
        ], relativeTime: time)
    }
}
