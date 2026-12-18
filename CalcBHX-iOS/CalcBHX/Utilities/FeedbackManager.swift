import AudioToolbox
import UIKit

@MainActor
final class FeedbackManager {
    static let shared = FeedbackManager()

    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let notificationFeedback = UINotificationFeedbackGenerator()

    private init() {
        lightImpact.prepare()
        mediumImpact.prepare()
        notificationFeedback.prepare()
    }

    func tapHaptic(enabled: Bool) {
        guard enabled else { return }
        lightImpact.impactOccurred()
        lightImpact.prepare()
    }

    func clearHaptic(enabled: Bool) {
        guard enabled else { return }
        mediumImpact.impactOccurred()
        mediumImpact.prepare()
    }

    func resetBeepAndHaptic(enabled: Bool) {
        guard enabled else { return }
        mediumImpact.impactOccurred()
        AudioServicesPlaySystemSound(1104) // Crisp Tock
        mediumImpact.prepare()
    }

    func scanSuccess(enabled: Bool) {
        guard enabled else { return }
        notificationFeedback.notificationOccurred(.success)
        AudioServicesPlaySystemSound(1057) // Crisp high-pitched confirmation chime
        notificationFeedback.prepare()
    }

    func copySuccess(enabled: Bool) {
        guard enabled else { return }
        notificationFeedback.notificationOccurred(.success)
        AudioServicesPlaySystemSound(1105)
        notificationFeedback.prepare()
    }
}
