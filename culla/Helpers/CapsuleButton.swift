import SwiftUI

/// The one big button of a card or a sheet: black on light, white on dark.
/// Red when it deletes.
///
/// Flat on purpose. The accent colour is only for the one or two things that
/// matter most on each screen (chosen in the workshop, 2026-12-24: `cta: .ink`,
/// `destructive: .solid`).
struct CapsuleButton: View {
    let title: LocalizedStringKey
    var icon: String? = nil
    /// Only for a button that deletes.
    var tint: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .bold))
                }
                Text(title)
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 12)
            .foregroundStyle(tint == nil ? Color(.systemBackground) : .white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(tint ?? .ink, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// The same black or white capsule, as small as its words, for the main button
/// of a banner or an empty screen. `.controlSize` sets how much air it has.
///
/// Not `.borderedProminent` tinted with `.primary`: on dark, that writes white
/// on white.
struct InkButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .foregroundStyle(Color(.systemBackground))
            .padding(.horizontal, isSmall ? 12 : 20)
            .padding(.vertical, isSmall ? 7 : controlSize == .large ? 14 : 10)
            .background(Color.ink, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.35)
    }

    private var isSmall: Bool { controlSize == .small || controlSize == .mini }
}

extension ButtonStyle where Self == InkButtonStyle {
    static var ink: InkButtonStyle { InkButtonStyle() }
}

#Preview {
    VStack(spacing: 24) {
        CapsuleButton(title: "Start Cullaing", icon: "play.fill") {}
        CapsuleButton(title: "Delete 12", icon: "trash", tint: .red) {}
        Button("Keep Going") {}.buttonStyle(.ink)
        Button("Select More") {}.buttonStyle(.ink).controlSize(.small)
    }
    .padding(24)
}
