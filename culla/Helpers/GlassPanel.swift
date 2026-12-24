import SwiftUI

/// Generic glass-card primitive used across the redesigned "loud" screens
/// (Galleries, Insights, the gallery sheets). Provides a consistent container
/// vocabulary: rounded glass surface + small icon + uppercase title header +
/// caller-provided content.
///
/// Sibling helpers in this file: `SettingsToggleRow` for labelled toggles and
/// `ChipPicker` for short option rows (theme, accent mode, background
/// mode). They live here so the visual family stays in one file.

// MARK: - GlassPanel

struct GlassPanel<Trailing: View, Content: View>: View {
    let icon: String
    let title: LocalizedStringKey
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .tracking(0.6)
                Spacer(minLength: 4)
                trailing()
            }
            content()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(.white.opacity(0.06), lineWidth: 1)
        )
    }
}

extension GlassPanel where Trailing == EmptyView {
    init(
        icon: String,
        title: LocalizedStringKey,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.icon = icon
        self.title = title
        self.trailing = { EmptyView() }
        self.content = content
    }
}

// MARK: - SettingsToggleRow

struct SettingsToggleRow: View {
    let title: LocalizedStringKey
    @Binding var isOn: Bool

    @Environment(\.appAccent) private var appAccent

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title)
                .font(.system(.body, design: .rounded))
                .foregroundStyle(.primary)
        }
        .tint(appAccent)
    }
}

// MARK: - ChipPicker

/// A row of options inside a panel — our own `.pickerStyle(.segmented)`.
/// Each option is `(id, label, optional icon)`; the selected chip is black on
/// light and white on dark, like the shortcuts on Home.
///
/// Used in Settings for Theme (System/Light/Dark), Accent mode (Random/Custom),
/// and Dynamic background (Off/Gallery/Favourites).
struct ChipPicker: View {
    struct Option: Identifiable {
        let id: String
        let label: LocalizedStringKey
        var icon: String? = nil
    }

    @Binding var selection: String
    let options: [Option]

    /// Convenience for the three-way theme selector.
    static func theme(selection: Binding<String>) -> ChipPicker {
        ChipPicker(selection: selection, options: [
            Option(id: "system", label: "System", icon: "circle.lefthalf.filled"),
            Option(id: "light",  label: "Light",  icon: "sun.max.fill"),
            Option(id: "dark",   label: "Dark",   icon: "moon.fill")
        ])
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // With the largest text, side by side their words would break letter by letter.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            ForEach(options) { option in
                chip(option)
            }
        }
    }

    @ViewBuilder
    private func chip(_ option: Option) -> some View {
        let isSelected = selection == option.id
        Button {
            withAnimation(.snappy(duration: 0.22)) {
                selection = option.id
            }
        } label: {
            HStack(spacing: 6) {
                if let icon = option.icon {
                    Image(systemName: icon)
                        .font(.caption.weight(.bold))
                        .symbolEffect(.bounce, value: isSelected)
                }
                Text(option.label)
                    .font(.system(.footnote, design: .rounded).weight(.semibold))
            }
            .foregroundStyle(isSelected ? Color(.systemBackground) : Color.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .contentShape(Capsule())
            // The panel is glass already: the other options are only their words.
            .background(isSelected ? Color.ink : .clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.38, dampingFraction: 0.8), value: isSelected)
    }
}

#Preview("Panels") {
    ScrollView {
        VStack(spacing: 18) {
            GlassPanel(icon: "paintbrush.fill", title: "Appearance") {
                ChipPicker.theme(selection: .constant("dark"))
            }
            GlassPanel(icon: "slider.horizontal.3", title: "Interface") {
                SettingsToggleRow(title: "Haptics", isOn: .constant(true))
                SettingsToggleRow(title: "Show status bar", isOn: .constant(false))
            }
        }
        .padding(20)
    }
    .background(Color(.systemBackground))
    .environment(\.appAccent, .purple)
}
