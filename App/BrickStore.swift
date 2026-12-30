import DeviceActivity
import FamilyControls
import Foundation
import Observation

/// The central "brain" of NFCBrick.
/// Keeps track of whether your phone is locked, talks to NFCManager + ShieldController,
/// and enforces strict rules (no changing blocked apps or settings while locked!).
@MainActor
@Observable
final class BrickStore {
    var state: BrickPersistedState
    var selection: FamilyActivitySelection
    var authorizationStatus: AuthorizationStatus = AuthorizationCenter.shared.authorizationStatus

    var isScanning: Bool = false
    var bannerMessage: String? = nil
    var errorMessage: String? = nil

    private let nfcManager = NFCManager()
    private let activityCenter = DeviceActivityCenter()

    init() {
        self.state = BrickPersistence.loadState()
        self.selection = BrickPersistence.loadSelection()
        syncAuthorizationState()
    }

    // MARK: - Computed Helpers

    var isAuthorized: Bool {
        authorizationStatus == .approved
    }

    var hasSelectedApps: Bool {
        !selection.applicationTokens.isEmpty
            || !selection.categoryTokens.isEmpty
            || !selection.webDomainTokens.isEmpty
    }

    var selectedSummaryText: String {
        let apps = selection.applicationTokens.count
        let categories = selection.categoryTokens.count
        let websites = selection.webDomainTokens.count
        var parts: [String] = []
        if apps > 0 { parts.append("\(apps) \(apps == 1 ? "app" : "apps")") }
        if categories > 0 { parts.append("\(categories) \(categories == 1 ? "category" : "categories")") }
        if websites > 0 { parts.append("\(websites) \(websites == 1 ? "website" : "websites")") }
        return parts.isEmpty ? "None chosen yet" : parts.joined(separator: ", ")
    }

    var canUseDailyAllowanceNow: Bool {
        state.isLocked
            && state.dailyAllowanceMinutes > 0
            && !state.allowancePassActive
            && !state.hasUsedAllowanceToday
    }

    var isReadyToLock: Bool {
        isAuthorized && state.pairedTagUID != nil && hasSelectedApps
    }

    // MARK: - Lifecycle Sync

    /// Called whenever NFCBrick comes back to the foreground.
    /// Syncs state in case the background monitor extension just re-locked your apps!
    func refreshFromDisk() {
        state = BrickPersistence.loadState()
        selection = BrickPersistence.loadSelection()
        syncAuthorizationState()

        // If we are locked and a Daily Allowance pass is NOT active, make sure shields are applied.
        if state.isLocked && !state.allowancePassActive && isAuthorized {
            ShieldController.applyFullLock(selection: selection)
        }
    }

    private func syncAuthorizationState() {
        authorizationStatus = AuthorizationCenter.shared.authorizationStatus

        // Safety: if Screen Time authorization was revoked in iOS Settings, reset local lock state
        // cleanly so the UI always reflects reality.
        if authorizationStatus != .approved && state.isLocked {
            ShieldController.clearAllLocks()
            activityCenter.stopMonitoring([.dailyAllowance])
            state.isLocked = false
            state.lockedAt = nil
            state.allowancePassActive = false
            state.allowancePassStartedAt = nil
            BrickPersistence.saveState(state)
        }
    }

    // MARK: - Setup Actions (Blocked while Locked!)

    func requestScreenTimePermission() async {
        clearMessages()
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            authorizationStatus = AuthorizationCenter.shared.authorizationStatus
            if isAuthorized {
                bannerMessage = "Screen Time access approved!"
            }
        } catch {
            errorMessage = "Screen Time permission failed: \(error.localizedDescription)"
        }
    }

    func saveSelection(_ newSelection: FamilyActivitySelection) {
        guard !state.isLocked else {
            errorMessage = "Cannot edit blocked apps while Bricked. Tap your NFC tag to unlock first."
            return
        }
        selection = newSelection
        BrickPersistence.saveSelection(newSelection)
    }

    func updateDailyAllowance(minutes: Int) {
        guard !state.isLocked else {
            errorMessage = "Cannot change Daily Allowance while Bricked."
            return
        }
        state.dailyAllowanceMinutes = min(max(minutes, 0), 240)
        BrickPersistence.saveState(state)
    }

    func pairNFCTag() async {
        guard !state.isLocked else {
            errorMessage = "Cannot change your paired NFC tag while Bricked."
            return
        }
        clearMessages()
        isScanning = true
        defer { isScanning = false }

        do {
            let uid = try await nfcManager.scanTag(
                prompt: "Hold your NFC tag near the top of your iPhone to pair it as your key."
            )
            state.pairedTagUID = uid
            BrickPersistence.saveState(state)
            bannerMessage = "NFC tag paired! Only this physical tag can unlock your phone."
        } catch let scanError as NFCScanError {
            if let message = scanError.errorDescription {
                errorMessage = message
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Core Lock / Unlock with Physical NFC Tag

    func tapTagToToggleLock() async {
        clearMessages()

        guard isAuthorized else {
            errorMessage = "Approve Screen Time permission first."
            return
        }
        guard let expectedUID = state.pairedTagUID else {
            errorMessage = "Pair your NFC tag first."
            return
        }
        guard hasSelectedApps else {
            errorMessage = "Choose at least one distracting app to block first."
            return
        }

        isScanning = true
        defer { isScanning = false }

        let prompt = state.isLocked
            ? "Hold your paired NFC tag near the top of your iPhone to UNBRICK."
            : "Hold your paired NFC tag near the top of your iPhone to BRICK UP your distracting apps."

        do {
            let scannedUID = try await nfcManager.scanTag(prompt: prompt)

            guard scannedUID == expectedUID else {
                errorMessage = "Wrong NFC tag! Scanned \(scannedUID) (expected \(expectedUID))."
                return
            }

            if state.isLocked {
                unlockNow(reasonBanner: "Unbricked! Your apps are unlocked.")
            } else {
                lockNow()
            }
        } catch let scanError as NFCScanError {
            if let message = scanError.errorDescription {
                errorMessage = message
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func lockNow() {
        ShieldController.applyFullLock(selection: selection)

        state.isLocked = true
        state.lockedAt = Date()
        state.allowancePassActive = false
        state.allowancePassStartedAt = nil
        state.allowanceExhaustedToday = false
        BrickPersistence.saveState(state)

        bannerMessage = "Bricked Up! Distracting apps are locked until you tap your NFC tag."
    }

    private func unlockNow(reasonBanner: String) {
        activityCenter.stopMonitoring([.dailyAllowance])
        ShieldController.clearAllLocks()

        state.isLocked = false
        state.lockedAt = nil
        state.allowancePassActive = false
        state.allowancePassStartedAt = nil
        state.allowanceExhaustedToday = false
        BrickPersistence.saveState(state)

        bannerMessage = reasonBanner
    }

    // MARK: - Daily Allowance Pass (Background Auto-Relock!)

    /// Temporarily unblocks your restricted apps for your configured Daily Allowance
    /// (e.g. 5 or 10 minutes of actual usage), then iOS automatically re-locks them
    /// in the background via `NFCBrickMonitor` the instant your time is up!
    func activateDailyAllowancePass() {
        clearMessages()

        guard canUseDailyAllowanceNow else {
            errorMessage = "Your Daily Allowance isn't available right now."
            return
        }

        // 1. Define a full-day monitoring window and a usage threshold equal to your allowance.
        //    `includesPastActivity: false` means the timer starts fresh right now.
        let schedule = DeviceActivitySchedule(
            intervalStart: DateComponents(hour: 0, minute: 0),
            intervalEnd: DateComponents(hour: 23, minute: 59),
            repeats: false
        )

        let threshold = DateComponents(
            hour: state.dailyAllowanceMinutes / 60,
            minute: state.dailyAllowanceMinutes % 60
        )

        let usageEvent = DeviceActivityEvent(
            applications: selection.applicationTokens,
            categories: selection.categoryTokens,
            webDomains: selection.webDomainTokens,
            threshold: threshold,
            includesPastActivity: false
        )

        do {
            activityCenter.stopMonitoring([.dailyAllowance])
            try activityCenter.startMonitoring(
                .dailyAllowance,
                during: schedule,
                events: [.allowanceLimitReached: usageEvent]
            )

            // 2. Only lift shields AFTER iOS confirms the background watchdog is armed!
            ShieldController.suspendShieldsForDailyAllowance()

            state.lastAllowanceUsedDay = BrickPersistedState.dayKey()
            state.allowancePassActive = true
            state.allowancePassStartedAt = Date()
            state.allowanceExhaustedToday = false
            BrickPersistence.saveState(state)

            let formatted = BrickPersistedState.formatAllowance(minutes: state.dailyAllowanceMinutes)
            bannerMessage = "Daily Allowance active (\(formatted) of usage). Apps will auto-relock when time is up."
        } catch {
            // Fail closed: keep shields applied if monitoring could not start.
            ShieldController.applyFullLock(selection: selection)
            errorMessage = "Could not start Daily Allowance timer: \(error.localizedDescription)"
        }
    }

    /// Lets you voluntarily snap the lock back on early without needing the NFC tag.
    func relockEarlyFromDailyAllowance() {
        clearMessages()
        guard state.isLocked, state.allowancePassActive else { return }

        activityCenter.stopMonitoring([.dailyAllowance])
        ShieldController.applyFullLock(selection: selection)

        state.allowancePassActive = false
        state.allowancePassStartedAt = nil
        state.allowanceExhaustedToday = true
        BrickPersistence.saveState(state)

        bannerMessage = "Re-locked! Distracting apps are blocked again."
    }

    // MARK: - Strict Emergency Unlock

    /// Permanently consumes 1 of your limited emergency unlocks.
    /// Only reachable after completing the high-friction EmergencyUnlockSheet.
    func performEmergencyUnlock() {
        clearMessages()
        guard state.isLocked else { return }
        guard state.emergencyUnlocksRemaining > 0 else {
            errorMessage = "No emergency unlocks remaining. You must tap your paired NFC tag."
            return
        }

        state.emergencyUnlocksRemaining -= 1
        state.emergencyUnlockHistory.append(Date())
        unlockNow(
            reasonBanner: "Emergency unlock used. \(state.emergencyUnlocksRemaining) remaining."
        )
    }

    private func clearMessages() {
        bannerMessage = nil
        errorMessage = nil
    }
}
