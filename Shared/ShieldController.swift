import FamilyControls
import Foundation
import ManagedSettings

/// Talks directly to Apple's Screen Time enforcement engine (`ManagedSettingsStore`).
/// Both the main app and the background `NFCBrickMonitor` extension call this helper.
enum ShieldController {
    private static var store: ManagedSettingsStore {
        ManagedSettingsStore(named: .brick)
    }

    /// Locks all chosen distracting apps, categories, and websites at the iOS level.
    /// Also blocks deleting apps and blocks changing the system clock while locked.
    static func applyFullLock(selection: FamilyActivitySelection) {
        let managed = store

        // 1. Shield the specific distracting apps you picked (Phone, Messages, etc. stay untouched).
        managed.shield.applications = selection.applicationTokens.isEmpty
            ? nil
            : selection.applicationTokens

        // 2. Shield any entire categories you picked (e.g. "Social").
        managed.shield.applicationCategories = selection.categoryTokens.isEmpty
            ? nil
            : .specific(selection.categoryTokens)

        // 3. Shield any distracting websites you picked (e.g. instagram.com in Safari).
        managed.shield.webDomains = selection.webDomainTokens.isEmpty
            ? nil
            : selection.webDomainTokens
        managed.shield.webDomainCategories = selection.categoryTokens.isEmpty
            ? nil
            : .specific(selection.categoryTokens)

        // 4. Anti-tamper rules while Bricked:
        //    - Stop deleting NFCBrick (or any app) to dodge the block.
        //    - Stop rolling the iPhone clock forward to cheat the daily allowance reset.
        managed.application.denyAppRemoval = true
        managed.dateAndTime.requireAutomaticDateAndTime = true
    }

    /// Temporarily pauses app shields during your short Daily Allowance window,
    /// while KEEPING anti-delete and automatic-clock locks active!
    static func suspendShieldsForDailyAllowance() {
        let managed = store
        managed.shield.applications = nil
        managed.shield.applicationCategories = nil
        managed.shield.webDomains = nil
        managed.shield.webDomainCategories = nil

        // Keep anti-tamper flags turned ON even during the daily allowance.
        managed.application.denyAppRemoval = true
        managed.dateAndTime.requireAutomaticDateAndTime = true
    }

    /// Completely clears every Screen Time restriction NFCBrick applied.
    /// Always called when unlocking with your NFC tag (or emergency unlock).
    static func clearAllLocks() {
        store.clearAllSettings()
    }
}
