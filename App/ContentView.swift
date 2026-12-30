import FamilyControls
import SwiftUI

struct ContentView: View {
    @Bindable var store: BrickStore

    @State private var showingAppPicker = false
    @State private var showingAllowanceSheet = false
    @State private var showingEmergencySheet = false
    @State private var customMinutesInput = ""
    @State private var lastNonZeroAllowance = 10
    @FocusState private var isCustomMinutesFocused: Bool

    private let allowancePresets = [1, 5, 10, 15, 30, 60]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    statusHeroCard
                    messageBanners
                    primaryNFCButton

                    if store.state.isLocked {
                        lockedControlsSection
                    } else {
                        setupControlsSection
                    }

                    strictnessFootnote
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Bricked Up")
            .onAppear {
                if store.state.dailyAllowanceMinutes > 0 {
                    lastNonZeroAllowance = store.state.dailyAllowanceMinutes
                    customMinutesInput = "\(store.state.dailyAllowanceMinutes)"
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        commitCustomMinutes()
                        isCustomMinutesFocused = false
                    }
                }
            }
            .familyActivityPicker(
                isPresented: $showingAppPicker,
                selection: Binding(
                    get: { store.selection },
                    set: { store.saveSelection($0) }
                )
            )
            .sheet(isPresented: $showingAllowanceSheet) {
                AllowanceConfirmSheet(minutes: store.state.dailyAllowanceMinutes) {
                    store.activateDailyAllowancePass()
                }
            }
            .sheet(isPresented: $showingEmergencySheet) {
                EmergencyUnlockSheet(remainingCount: store.state.emergencyUnlocksRemaining) {
                    store.performEmergencyUnlock()
                }
            }
        }
    }

    // MARK: - Top Status Card

    private var statusHeroCard: some View {
        VStack(spacing: 12) {
            Image(systemName: heroIconName)
                .font(.system(size: 46, weight: .semibold))
                .foregroundStyle(heroAccentColor)

            Text(heroTitle)
                .font(.title.bold())

            Text(heroSubtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if store.state.isLocked, let lockedAt = store.state.lockedAt {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text("Locked for \(formattedDuration(from: lockedAt, to: context.date))")
                        .font(.footnote.monospacedDigit().weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(heroAccentColor.opacity(0.15), in: Capsule())
                        .foregroundStyle(heroAccentColor)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 18)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    private var heroIconName: String {
        if store.state.isLocked && store.state.allowancePassActive {
            return "hourglass.circle.fill"
        }
        return store.state.isLocked ? "lock.shield.fill" : "lock.open.fill"
    }

    private var heroAccentColor: Color {
        if store.state.isLocked && store.state.allowancePassActive {
            return .orange
        }
        return store.state.isLocked ? .red : .green
    }

    private var heroTitle: String {
        if store.state.isLocked && store.state.allowancePassActive {
            return "Daily Allowance Active"
        }
        return store.state.isLocked ? "Bricked Up" : "Unlocked"
    }

    private var heroSubtitle: String {
        if store.state.isLocked && store.state.allowancePassActive {
            let formatted = BrickPersistedState.formatAllowance(minutes: store.state.dailyAllowanceMinutes)
            return "You have \(formatted) of usage in your restricted apps. iOS will auto-relock them when your time runs out."
        }
        if store.state.isLocked {
            return "Distracting apps are blocked (\(store.selectedSummaryText)). Phone, Messages, and your other essential apps remain available."
        }
        return "Choose your distracting apps, pair an NFC tag, and tap to lock them down."
    }

    // MARK: - Feedback Banners

    @ViewBuilder
    private var messageBanners: some View {
        if let error = store.errorMessage {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(Color.red.gradient, in: RoundedRectangle(cornerRadius: 14))
        }

        if let banner = store.bannerMessage {
            Label(banner, systemImage: "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(Color.blue.gradient, in: RoundedRectangle(cornerRadius: 14))
        }
    }

    // MARK: - Giant Tap-to-Brick / Unbrick Button

    private var primaryNFCButton: some View {
        Button {
            Task { await store.tapTagToToggleLock() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: store.state.isLocked ? "lock.open.fill" : "wave.3.right.circle.fill")
                    .font(.title2)
                Text(store.state.isLocked ? "Tap NFC Tag to Unbrick" : "Tap NFC Tag to Brick Up")
                    .font(.headline)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        }
        .buttonStyle(.borderedProminent)
        .tint(store.state.isLocked ? .blue : .red)
        .disabled(store.isScanning || (!store.state.isLocked && !store.isReadyToLock))
    }

    // MARK: - Setup Section (Unlocked Only)

    private var setupControlsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Setup")
                .font(.headline)
                .padding(.horizontal, 4)

            // 1. Screen Time Authorization
            setupCard {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("1. Screen Time Access")
                            .font(.subheadline.weight(.semibold))
                        Text(store.isAuthorized ? "Approved" : "Required so iOS can block apps")
                            .font(.caption)
                            .foregroundStyle(store.isAuthorized ? .green : .secondary)
                    }
                    Spacer()
                    if store.isAuthorized {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Enable") {
                            Task { await store.requestScreenTimePermission() }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            }

            // 2. Choose Distracting Apps
            setupCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("2. Distracting Apps to Block")
                                .font(.subheadline.weight(.semibold))
                            Text(store.selectedSummaryText)
                                .font(.caption)
                                .foregroundStyle(store.hasSelectedApps ? .primary : .secondary)
                        }
                        Spacer()
                        Button(store.hasSelectedApps ? "Edit" : "Choose") {
                            showingAppPicker = true
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(!store.isAuthorized)
                    }

                    Text("Only select distracting apps (like Instagram or Snapchat). Leave Phone, Messages, and essentials unchecked so they always work.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            // 3. Pair Physical NFC Tag
            setupCard {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("3. Physical NFC Tag Key")
                            .font(.subheadline.weight(.semibold))
                        if let shortTag = store.state.shortTagDisplay {
                            Text("Paired: \(shortTag)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.green)
                        } else {
                            Text("Not paired yet")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button(store.state.pairedTagUID == nil ? "Pair Tag" : "Re-Pair") {
                        Task { await store.pairNFCTag() }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(store.isScanning)
                }
            }

            // 4. Daily Allowance Configuration (Custom Configurable)
            setupCard {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle(
                        isOn: Binding(
                            get: { store.state.dailyAllowanceMinutes > 0 },
                            set: { enabled in
                                if enabled {
                                    let restored = max(1, lastNonZeroAllowance)
                                    store.updateDailyAllowance(minutes: restored)
                                    customMinutesInput = "\(restored)"
                                } else {
                                    if store.state.dailyAllowanceMinutes > 0 {
                                        lastNonZeroAllowance = store.state.dailyAllowanceMinutes
                                    }
                                    store.updateDailyAllowance(minutes: 0)
                                    isCustomMinutesFocused = false
                                }
                            }
                        )
                    ) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("4. Daily Allowance While Bricked")
                                .font(.subheadline.weight(.semibold))
                            Text(
                                store.state.dailyAllowanceMinutes == 0
                                    ? "Off (Strictest)"
                                    : BrickPersistedState.formatAllowance(minutes: store.state.dailyAllowanceMinutes) + " / day"
                            )
                            .font(.caption)
                            .foregroundStyle(store.state.dailyAllowanceMinutes == 0 ? Color.secondary : Color.orange)
                        }
                    }

                    if store.state.dailyAllowanceMinutes > 0 {
                        // Quick preset buttons
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(allowancePresets, id: \.self) { preset in
                                    let isSelected = store.state.dailyAllowanceMinutes == preset
                                    Button {
                                        setCustomAllowance(preset)
                                        isCustomMinutesFocused = false
                                    } label: {
                                        Text(BrickPersistedState.formatAllowance(minutes: preset))
                                            .font(.caption.weight(.semibold))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(
                                                isSelected ? Color.orange : Color(.tertiarySystemFill),
                                                in: Capsule()
                                            )
                                            .foregroundStyle(isSelected ? .white : .primary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // Custom minutes input + stepper (1 to 240 minutes)
                        HStack(spacing: 12) {
                            Text("Custom minutes:")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)

                            TextField("Min", text: $customMinutesInput)
                                .keyboardType(.numberPad)
                                .focused($isCustomMinutesFocused)
                                .multilineTextAlignment(.center)
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .frame(width: 64)
                                .padding(.vertical, 6)
                                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
                                .onChange(of: customMinutesInput) { _, newValue in
                                    let digitsOnly = newValue.filter(\.isNumber)
                                    if digitsOnly != newValue {
                                        customMinutesInput = digitsOnly
                                    }
                                    if let parsed = Int(digitsOnly), parsed >= 1 {
                                        let clamped = min(parsed, 240)
                                        lastNonZeroAllowance = clamped
                                        store.updateDailyAllowance(minutes: clamped)
                                    }
                                }

                            Spacer()

                            Stepper(
                                "",
                                value: Binding(
                                    get: { store.state.dailyAllowanceMinutes },
                                    set: { setCustomAllowance($0) }
                                ),
                                in: 1...240
                            )
                            .labelsHidden()
                        }
                    }

                    Text(dailyAllowanceDescription)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func setCustomAllowance(_ minutes: Int) {
        let clamped = min(max(minutes, 1), 240)
        lastNonZeroAllowance = clamped
        customMinutesInput = "\(clamped)"
        store.updateDailyAllowance(minutes: clamped)
    }

    private func commitCustomMinutes() {
        if let parsed = Int(customMinutesInput), parsed >= 1 {
            setCustomAllowance(parsed)
        } else {
            customMinutesInput = "\(store.state.dailyAllowanceMinutes)"
        }
    }

    private var dailyAllowanceDescription: String {
        if store.state.dailyAllowanceMinutes == 0 {
            return "Strictest mode: zero daily allowance. Blocked apps stay locked until you tap your NFC tag."
        }
        let formatted = BrickPersistedState.formatAllowance(minutes: store.state.dailyAllowanceMinutes)
        return "Once per day while Bricked, you can claim \(formatted) of active use in your restricted apps (1–240 min). iOS auto-relocks them when time runs out."
    }

    // MARK: - Locked Controls Section

    private var lockedControlsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            setupCard {
                HStack(spacing: 12) {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(.red)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Settings Locked")
                            .font(.subheadline.weight(.semibold))
                        Text("Blocked apps, your NFC key, app deletion, and clock settings are locked until you tap your NFC tag.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            // Daily Allowance Controls
            if store.state.dailyAllowanceMinutes > 0 {
                let formattedAllowance = BrickPersistedState.formatAllowance(minutes: store.state.dailyAllowanceMinutes)
                setupCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Daily Allowance (\(formattedAllowance)/day)", systemImage: "timer")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                        }

                        if store.state.allowancePassActive {
                            Text("Your \(formattedAllowance) usage pass is active. Done early?")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Button {
                                store.relockEarlyFromDailyAllowance()
                            } label: {
                                Text("Re-lock Apps Now")
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.orange)
                        } else if store.state.hasUsedAllowanceToday {
                            Text("Today's allowance has already been used. It resets tomorrow—or tap your NFC tag to unbrick.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Need to check a blocked app briefly while away from your tag? You get one \(formattedAllowance) pass today.")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Button("Use Today's \(formattedAllowance) Allowance") {
                                showingAllowanceSheet = true
                            }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }

            // Strict Emergency Unlock
            VStack(spacing: 6) {
                Button(role: .destructive) {
                    showingEmergencySheet = true
                } label: {
                    Text("Real Emergency Unlock (\(store.state.emergencyUnlocksRemaining) left)")
                        .font(.footnote.weight(.medium))
                }
                .disabled(store.state.emergencyUnlocksRemaining == 0)

                if store.state.emergencyUnlocksRemaining == 0 {
                    Text("All emergency unlocks have been used. Tap your paired NFC tag to unlock.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
        }
    }

    // MARK: - Strictness Tip

    private var strictnessFootnote: some View {
        Text("Extra strictness tip: set an iOS Screen Time Passcode in Settings → Screen Time (kept by a friend or written on paper tucked away) so you can't revoke Screen Time permission in Settings.")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8)
            .padding(.top, 4)
    }

    // MARK: - Small UI Helpers

    private func setupCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func formattedDuration(from start: Date, to end: Date) -> String {
        let totalSeconds = max(0, Int(end.timeIntervalSince(start)))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%dh %02dm %02ds", hours, minutes, seconds)
        }
        return String(format: "%dm %02ds", minutes, seconds)
    }
}
