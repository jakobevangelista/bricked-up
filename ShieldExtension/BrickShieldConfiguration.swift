import ManagedSettings
import ManagedSettingsUI
import UIKit

/// Customizes the full-screen iOS shield shown whenever you try to open a Bricked app.
/// Notice we intentionally omit a secondary button—only a clean "Close" button appears!
final class BrickShieldConfiguration: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        makeShield(targetName: application.localizedDisplayName)
    }

    override func configuration(
        shielding application: Application,
        in category: ActivityCategory
    ) -> ShieldConfiguration {
        makeShield(targetName: application.localizedDisplayName)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        makeShield(targetName: webDomain.domain)
    }

    override func configuration(
        shielding webDomain: WebDomain,
        in category: ActivityCategory
    ) -> ShieldConfiguration {
        makeShield(targetName: webDomain.domain)
    }

    private func makeShield(targetName: String?) -> ShieldConfiguration {
        let state = BrickPersistence.loadState()

        let titleText: String
        if let name = targetName, !name.isEmpty {
            titleText = "\(name) is Bricked Up"
        } else {
            titleText = "Bricked Up"
        }

        let subtitleText: String
        if state.allowanceExhaustedToday {
            subtitleText = "Your daily allowance is finished. Go tap your physical NFC tag to unlock."
        } else {
            subtitleText = "Go tap your physical NFC tag to unlock this app."
        }

        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: UIColor.black.withAlphaComponent(0.75),
            icon: UIImage(systemName: "lock.shield.fill"),
            title: ShieldConfiguration.Label(text: titleText, color: .white),
            subtitle: ShieldConfiguration.Label(text: subtitleText, color: .lightGray),
            primaryButtonLabel: ShieldConfiguration.Label(text: "Close", color: .black),
            primaryButtonBackgroundColor: .white,
            secondaryButtonLabel: nil
        )
    }
}
