<p align="center">
  <img src="App/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="Bricked Up App Icon" width="140" />
</p>

<h1 align="center">Bricked Up</h1>

<p align="center">
  <strong>Note: This is my sister's app — built together and hosted here on my GitHub.</strong>
</p>

---

A DIY, open-source, physical NFC tag app blocker for iPhone (inspired by [Brick](https://getbrick.app)) built natively with SwiftUI, `CoreNFC`, `FamilyControls`, `ManagedSettings`, and `DeviceActivity`.

Tap a physical NFC sticker/tag to lock down distracting apps (like Instagram, Snapchat, or TikTok) while keeping essential apps (Phone, Messages, Maps, etc.) untouched. Once locked, you can't edit the block list, swap tags, delete the app, or cheat the clock—you have to physically tap your paired NFC tag to unlock.

## Features

- **Hardware-UID NFC Locking (`CoreNFC`):** Pairs directly to your NFC tag's factory serial number (supports NTAG213/215/216, MIFARE, ISO 15693). No tag pre-formatting needed, and random tags can't unlock your phone.
- **OS-Level Screen Time Shields (`FamilyControls` + `ManagedSettings`):** Truly shields selected distracting apps, categories, and websites while leaving Phone, Messages, and other essentials completely usable.
- **Strict Anti-Tamper Mode:** While locked, editing blocked apps/settings is disabled in-app, app deletion is blocked (`denyAppRemoval`), and automatic time is enforced (`requireAutomaticDateAndTime`). Pair with an iOS Screen Time Passcode for maximum strictness.
- **Custom Configurable Daily Allowance (`DeviceActivityMonitor`):** Optionally allow a custom daily usage pass (Off, or 1–240 minutes/day) with a 10-second deliberate pause before activation. iOS monitors usage in the background and automatically snaps shields right back on when time runs out—even if the app is closed.
- **High-Friction Real Emergency Unlock:** Strict limited quota (3 emergency unlocks) gated behind a 30-second cooldown and typed confirmation phrase in case you're stranded without your physical tag.
- **Custom Lock Screen (`ShieldConfigurationExtension`):** Shows a clean *"Bricked Up — Go tap your physical NFC tag to unlock"* screen with no "Ignore Limit" button.

## How the Code Is Organized

| Folder / File | What it does |
|---|---|
| `project.yml` | [XcodeGen](https://github.com/yonaskolb/XcodeGen) blueprint defining the app, extensions, signing, and capabilities |
| `App/NFCManager.swift` | Scans physical NFC tags and reads their unique hardware UID |
| `App/BrickStore.swift` | Main app state machine—handles pairing, locking/unlocking, daily allowance, and emergency unlocks |
| `App/ContentView.swift` | Main SwiftUI interface (status hero, setup checklist, custom allowance controls) |
| `App/AllowanceConfirmSheet.swift` | 10-second deliberate pause before activating today's daily allowance |
| `App/EmergencyUnlockSheet.swift` | 30-second cooldown + typed confirmation for real emergencies |
| `Shared/BrickConfig.swift` | Shared data models & App Group persistence used by the app and both extensions |
| `Shared/ShieldController.swift` | Applies and clears Apple `ManagedSettingsStore` shields & anti-tamper flags |
| `MonitorExtension/BrickActivityMonitor.swift` | Background iOS extension that automatically re-locks apps when daily allowance runs out |
| `ShieldExtension/BrickShieldConfiguration.swift` | Customizes the full-screen iOS shield shown over blocked apps |

## Requirements & Building

> **Note:** Apple restricts the `FamilyControls` (Screen Time) entitlement to **paid Apple Developer Program** accounts ($99/year). Free Personal Teams cannot sign Screen Time builds for a physical iPhone.

1. Install [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) on a Mac with Xcode.
2. Update `DEVELOPMENT_TEAM` and `bundleIdPrefix` in `project.yml` (plus the App Group ID in `Config/*.entitlements` and `Shared/BrickConfig.swift`) to match your own Apple Developer team.
3. Enable **Developer Mode** on your iPhone (*Settings → Privacy & Security → Developer Mode*).
4. Generate the Xcode project and run on your connected iPhone:
   ```bash
   xcodegen generate
   open NFCBrick.xcodeproj
   ```
   Select your iPhone in Xcode and press **⌘R**.
