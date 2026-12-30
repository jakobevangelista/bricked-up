import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings

// MARK: - Shared Constants
// These identifiers are shared between the main app and its two iOS extensions
// (the background usage monitor and the custom block screen).

enum BrickConstants {
    /// App Group ID lets the main app and extensions read/write the same saved data.
    static let appGroupID = "group.com.plusev.nfcbrick"

    /// Default number of lifetime emergency unlocks allowed while locked.
    static let defaultEmergencyUnlocks = 3

    /// Keys used inside shared UserDefaults storage.
    static let stateStorageKey = "nfcbrick.state.v1"
    static let selectionStorageKey = "nfcbrick.selection.v1"
}

extension ManagedSettingsStore.Name {
    /// A dedicated Screen Time store so NFCBrick never interferes with other settings.
    static let brick = Self("com.plusev.nfcbrick.lockStore")
}

extension DeviceActivityName {
    /// Name of the background monitor that watches your Daily Allowance timer.
    static let dailyAllowance = Self("com.plusev.nfcbrick.dailyAllowance")
}

extension DeviceActivityEvent.Name {
    /// Event that fires the instant your Daily Allowance minutes are used up.
    static let allowanceLimitReached = Self("com.plusev.nfcbrick.allowanceLimitReached")
}

// MARK: - Saved App State

/// Everything NFCBrick needs to remember across app launches and extensions.
struct BrickPersistedState: Codable, Equatable {
    /// True while your distracting apps are locked by your NFC tag.
    var isLocked: Bool = false

    /// When the current locked session began.
    var lockedAt: Date? = nil

    /// Factory serial number (UID) of your paired physical NFC tag.
    var pairedTagUID: String? = nil

    /// Optional Daily Allowance while locked (0 = Off / Strictest, or any custom 1...240 min).
    /// Cannot be edited once locked!
    var dailyAllowanceMinutes: Int = 5

    /// Human-friendly duration label like "1 min", "25 min", or "1h 30m".
    static func formatAllowance(minutes: Int) -> String {
        if minutes <= 0 { return "Off" }
        let hours = minutes / 60
        let mins = minutes % 60
        if hours > 0 && mins > 0 {
            return "\(hours)h \(mins)m"
        } else if hours > 0 {
            return hours == 1 ? "1 hr" : "\(hours) hrs"
        } else {
            return "\(mins) min"
        }
    }

    /// Calendar day string ("yyyy-MM-dd") when you last used your Daily Allowance.
    /// Guarantees you can only activate the allowance once per day.
    var lastAllowanceUsedDay: String? = nil

    /// True while your temporary Daily Allowance window is currently open.
    var allowancePassActive: Bool = false

    /// When the current Daily Allowance window was activated.
    var allowancePassStartedAt: Date? = nil

    /// True if the background monitor already re-locked your apps after today's allowance ended.
    var allowanceExhaustedToday: Bool = false

    /// Strict quota of emergency unlocks if you are stranded without your NFC tag.
    var emergencyUnlocksRemaining: Int = BrickConstants.defaultEmergencyUnlocks

    /// Timestamps of past emergency unlocks (for your own accountability).
    var emergencyUnlockHistory: [Date] = []

    /// Today's local calendar day string, e.g. "2026-12-30".
    static func dayKey(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    var hasUsedAllowanceToday: Bool {
        lastAllowanceUsedDay == Self.dayKey()
    }

    /// Masked short display of the NFC tag UID so you can see it is paired.
    var shortTagDisplay: String? {
        guard let uid = pairedTagUID else { return nil }
        let parts = uid.split(separator: ":")
        if parts.count >= 4 {
            return "\(parts.prefix(2).joined(separator: ":")) ••• \(parts.suffix(2).joined(separator: ":"))"
        }
        return uid
    }
}

// MARK: - Shared Storage Helper

/// Reads and writes state + chosen apps to the shared App Group container.
enum BrickPersistence {
    private static var defaults: UserDefaults {
        UserDefaults(suiteName: BrickConstants.appGroupID) ?? .standard
    }

    static func loadState() -> BrickPersistedState {
        guard let data = defaults.data(forKey: BrickConstants.stateStorageKey),
              let state = try? JSONDecoder().decode(BrickPersistedState.self, from: data) else {
            return BrickPersistedState()
        }
        return state
    }

    static func saveState(_ state: BrickPersistedState) {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: BrickConstants.stateStorageKey)
        }
    }

    static func loadSelection() -> FamilyActivitySelection {
        guard let data = defaults.data(forKey: BrickConstants.selectionStorageKey),
              let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) else {
            return FamilyActivitySelection()
        }
        return selection
    }

    static func saveSelection(_ selection: FamilyActivitySelection) {
        if let data = try? JSONEncoder().encode(selection) {
            defaults.set(data, forKey: BrickConstants.selectionStorageKey)
        }
    }
}
