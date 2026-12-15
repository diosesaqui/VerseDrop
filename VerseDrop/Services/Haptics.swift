import UIKit

/// Haptic feedback, honouring the Settings toggle (on by default).
@MainActor
enum Haptics {
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: AppKeys.haptics) as? Bool ?? true
    }

    /// A tile lands in a slot or back in the tray.
    static func tileLanded() {
        guard isEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// The verse is solved.
    static func solved() {
        guard isEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// A drop that locked no new tiles.
    static func noProgress() {
        guard isEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
