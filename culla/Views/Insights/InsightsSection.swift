import SwiftUI

/// A block of Insights: its name, one line that says what there is, and the
/// drawing. The line changes to whatever is under the finger.
struct InsightsSection<Content: View>: View {
    let title: LocalizedStringKey
    let summary: String
    /// What's under the finger.
    let picked: String?
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(.headline, design: .rounded))
                    .accessibilityAddTraits(.isHeader)
                Text(picked ?? summary)
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(picked == nil ? .secondary : .primary)
                    .monospacedDigit()
                    // Always one line, or the page would jump under the finger.
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                    .minimumScaleFactor(0.75)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A number with its name below.
struct InsightsFigure: View {
    let value: String
    let name: String
    /// For the robot of «Culla pruebas».
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.system(.title2, design: .rounded).weight(.semibold))
                .monospacedDigit()
            Text(name)
                .font(.system(.footnote, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}
