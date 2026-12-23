import SwiftData
import SwiftUI

struct DeleteFeedbackOverlay: View {
    let sessionCount: Int
    let totalCount: Int

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 36))
                .foregroundStyle(.primary)

            Text("\(sessionCount) photos deleted")
                .font(.title3)
                .fontWeight(.semibold)

            Text("\(totalCount) cleaned up in total")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(32)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
    }
}

/// Modifier that overlays the feedback and clears it again after 2.5 seconds,
/// so call sites only set the value and never run their own timer.
struct DeleteFeedbackModifier: ViewModifier {
    @Binding var feedback: DeleteFeedback?

    func body(content: Content) -> some View {
        content
            .overlay {
                if let feedback {
                    DeleteFeedbackOverlay(
                        sessionCount: feedback.sessionCount,
                        totalCount: feedback.totalCount
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            .animation(.easeInOut(duration: 0.3), value: feedback != nil)
            // Restarts whenever a new message arrives, so a second delete gets
            // its full 2.5 seconds instead of being cut short by the first
            // one's timer.
            .task(id: feedback) {
                guard let count = feedback?.sessionCount else { return }
                VoiceOver.announce(String(localized: "\(count) photos deleted"))
                try? await Task.sleep(for: .seconds(2.5))
                guard !Task.isCancelled else { return }
                feedback = nil
            }
    }
}

struct DeleteFeedback: Equatable {
    let sessionCount: Int
    let totalCount: Int

    /// Adds the photos just deleted to Insights, and says so on screen.
    /// Nil when none were (the user tapped "Don't Allow", for instance).
    init?(recording count: Int, in context: ModelContext) {
        guard count > 0 else { return nil }
        sessionCount = count
        totalCount = DailyStats.recordDeleted(count, in: context)
    }
}

extension View {
    func deleteFeedback(_ feedback: Binding<DeleteFeedback?>) -> some View {
        modifier(DeleteFeedbackModifier(feedback: feedback))
    }
}
