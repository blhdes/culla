import SwiftUI

/// The home screen's bottom row: the focus timer menu (Cullaing only) and the
/// start button, whose label and icon follow the selected mode.
struct HomeActionButtons: View {
    let selectedMode: CullaMode
    @Binding var focusDuration: TimeInterval?
    let onStart: () -> Void

    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var colorScheme
    @HasPhotoWall private var hasPhotoWall

    var body: some View {
        if #available(iOS 26, *) {
            // Not inside a GlassEffectContainer: there, the start button takes the
            // touches of the timer's menu, which opens over it («2 min» did nothing).
            buttons
                .buttonStyle(.glass)
                .padding(.horizontal)
                .padding(.bottom, 12)
        } else {
            buttons
                .buttonStyle(.borderedProminent)
                .padding(.horizontal)
                .padding(.bottom, 12)
        }
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            if selectedMode == .cullaing {
                timerMenu
                    .modifier(TimerButtonStyle())
            }
            Button {
                onStart()
            } label: {
                HStack(spacing: 8) {
                    if let icon = startIcon {
                        Image(systemName: icon).imageScale(.medium)
                    }
                    Text(startLabel)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity)
                .foregroundStyle(.primary)
            }
            .controlSize(.large)
            .tint(startTint)
            .accessibilityIdentifier("home.start")
            .animation(.easeInOut(duration: 0.2), value: selectedMode)
        }
        .tourTarget(.startButton)
        // Bigger than this, the words of the button don't fit beside the timer.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// On glass with photos behind, no colour can be read: black or white, like
    /// the rest of Home's words. Before iOS 26 the button is solid.
    private var startTint: Color {
        if #available(iOS 26, *), hasPhotoWall { return .ink }
        return accent.forText(in: colorScheme)
    }

    private var startLabel: String {
        switch selectedMode {
        case .cullaing:
            guard let focusDuration else { return String(localized: "Start Cullaing") }
            let minutes = Int(focusDuration) / 60
            return String(localized: "Culla for \(minutes) min")
        case .thisDay:
            return String(localized: "This Day")
        case .duplicates:
            return String(localized: "Sweep")
        }
    }

    private var startIcon: String? {
        switch selectedMode {
        case .cullaing: return nil
        case .thisDay: return "clock.arrow.circlepath"
        case .duplicates: return "doc.on.doc"
        }
    }

    // MARK: - Focus Timer Menu

    private var timerMenu: some View {
        Menu {
            ForEach([2, 5, 10], id: \.self) { minutes in
                Button {
                    focusDuration = TimeInterval(minutes * 60)
                } label: {
                    HStack {
                        Text("\(minutes) min")
                        if focusDuration == TimeInterval(minutes * 60) {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }

            if focusDuration != nil {
                Divider()
                Button("No Timer", role: .destructive) {
                    focusDuration = nil
                }
            }
        } label: {
            Image(systemName: focusDuration != nil ? "timer.circle.fill" : "timer")
                .font(.title2)
                .foregroundStyle(focusDuration != nil ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
        }
        .accessibilityLabel("Timer")
        .accessibilityValue(focusDuration.map { String(localized: "\(Int($0) / 60) min") } ?? String(localized: "No Timer"))
    }
}

/// The timer is the quiet one of the two. Before iOS 26 its icon can't be seen
/// on a solid button.
private struct TimerButtonStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.tint(.primary)
        } else {
            content.buttonStyle(.bordered).tint(.primary)
        }
    }
}
