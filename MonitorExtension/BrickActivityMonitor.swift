import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings

/// Runs silently in the background (managed by iOS itself, even if NFCBrick is closed).
/// The moment your Daily Allowance usage limit runs out—or the day ends—this snaps
/// the Screen Time shields right back onto your distracting apps.
final class BrickActivityMonitor: DeviceActivityMonitor {
    override func eventDidReachThreshold(
        _ event: DeviceActivityEvent.Name,
        activity: DeviceActivityName
    ) {
        super.eventDidReachThreshold(event, activity: activity)

        guard event == .allowanceLimitReached else { return }
        relockIfStillBricked()
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)

        guard activity == .dailyAllowance else { return }
        relockIfStillBricked()
    }

    private func relockIfStillBricked() {
        var state = BrickPersistence.loadState()
        guard state.isLocked else { return }

        let selection = BrickPersistence.loadSelection()
        ShieldController.applyFullLock(selection: selection)

        state.allowancePassActive = false
        state.allowancePassStartedAt = nil
        state.allowanceExhaustedToday = true
        BrickPersistence.saveState(state)
    }
}
