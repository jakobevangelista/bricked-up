import SwiftUI

/// High-friction escape hatch for genuine emergencies (like losing your NFC tag while traveling).
/// Requires BOTH waiting 30 seconds AND typing a confirmation phrase.
struct EmergencyUnlockSheet: View {
    let remainingCount: Int
    let onUnlock: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var secondsRemaining = 30
    @State private var typedPhrase = ""

    private let requiredPhrase = "EMERGENCY UNLOCK"

    private var phraseMatches: Bool {
        typedPhrase.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == requiredPhrase
    }

    private var canConfirm: Bool {
        secondsRemaining == 0 && phraseMatches && remainingCount > 0
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(.red)

                Text("Real Emergency Unlock")
                    .font(.title2.bold())

                Text("Phone, Messages, and your essential apps are already unblocked. Only use this if you truly cannot reach your NFC tag—you have **\(remainingCount)** emergency \(remainingCount == 1 ? "unlock" : "unlocks") left.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Type \"\(requiredPhrase)\" to confirm:")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    TextField(requiredPhrase, text: $typedPhrase)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                }

                if secondsRemaining > 0 {
                    Text("Mandatory cooldown: \(secondsRemaining)s remaining")
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.red)
                }

                Button(role: .destructive) {
                    onUnlock()
                    dismiss()
                } label: {
                    Text(secondsRemaining > 0 ? "Wait \(secondsRemaining)s…" : "Confirm Emergency Unlock")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canConfirm)

                Button("Cancel — Stay Bricked") {
                    dismiss()
                }
                .font(.subheadline)
            }
            .padding(24)
            .navigationTitle("Emergency Unlock")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                while secondsRemaining > 0 {
                    try? await Task.sleep(for: .seconds(1))
                    if Task.isCancelled { break }
                    secondsRemaining -= 1
                }
            }
        }
    }
}
