import SwiftUI

/// Adds a deliberate 10-second pause before opening today's Daily Allowance
/// so impulse taps never burn your allowance accidentally.
struct AllowanceConfirmSheet: View {
    let minutes: Int
    let onConfirm: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var secondsRemaining = 10

    private var formattedDuration: String {
        BrickPersistedState.formatAllowance(minutes: minutes)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Image(systemName: "hourglass")
                    .font(.system(size: 52))
                    .foregroundStyle(.orange)

                Text("Use Today's \(formattedDuration) Allowance?")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)

                Text("You only get this once per day while Bricked. After \(formattedDuration) of active use in your restricted apps, iOS will automatically lock them again.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if secondsRemaining > 0 {
                    Text("Pause and be sure… \(secondsRemaining)s")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(.orange)
                        .padding(.vertical, 8)
                }

                Button {
                    onConfirm()
                    dismiss()
                } label: {
                    Text(secondsRemaining > 0 ? "Wait \(secondsRemaining)s…" : "Start \(formattedDuration) Allowance")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .disabled(secondsRemaining > 0)

                Button("Never Mind — Stay Bricked") {
                    dismiss()
                }
                .font(.subheadline)
            }
            .padding(24)
            .navigationTitle("Daily Allowance")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                while secondsRemaining > 0 {
                    try? await Task.sleep(for: .seconds(1))
                    if Task.isCancelled { break }
                    secondsRemaining -= 1
                }
            }
        }
        .presentationDetents([.medium])
    }
}
