import SwiftUI

/// The middle of Home in Cullaing: where the session starts and how many
/// photos are left from there, the shortcuts, and the timeline.
///
/// Chosen in the workshop on 2026-12-24 («Híbrido»). Its values are in the
/// vault: Projects/Culla/Culla.md.
struct HomeStartPointView: View {
    let start: HomeStartPoint
    let onPickDay: () -> Void

    @Environment(\.appAccent) private var accent
    @HasPhotoWall private var hasPhotoWall
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 34

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            hero
                .padding(.horizontal, 4)
            StartPresetChips(start: start)
            VStack(spacing: 6) {
                tape
                legend
                    .padding(.horizontal, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        // Bigger than this it would push the start button off the screen.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: 8) {
            // With large text they don't fit side by side: only the button stays.
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("Start from")
                        .font(.footnote.weight(.semibold))
                        .textCase(.uppercase)
                        .kerning(0.8)
                        .quietText()
                    Spacer(minLength: 12)
                    pickDayButton
                }
                pickDayButton
            }
            .lineLimit(1)

            Button(action: onPickDay) {
                Text(title)
                    .font(.system(size: min(titleSize, 44), weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Pick a day"))
            .accessibilityIdentifier("home.startTitle")

            HStack(spacing: 10) {
                StartThumbnails(identifiers: start.firstPhotos)
                Text(details)
                    .font(.subheadline)
                    .quietText()
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .accessibilityIdentifier("home.startDetails")
            }
            .frame(minHeight: 28)
        }
    }

    private var pickDayButton: some View {
        Button(action: onPickDay) {
            Label("Pick a day", systemImage: "calendar")
                .font(.subheadline.weight(.medium))
                .labelStyle(.titleAndIcon)
                .foregroundStyle(hasPhotoWall ? .ink : accent.forText(in: colorScheme))
                // A finger needs more room than the words take.
                .padding(.vertical, 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -12)
        .accessibilityIdentifier("home.pickDay")
    }

    private var title: String {
        switch start.choice {
        case .preset(.resume): return String(localized: "Where you left off")
        case .preset(.newPhotos): return String(localized: "New since last time")
        case .preset(.oldest): return String(localized: "From the first photo")
        case .month(let month):
            let name = month.formatted(.dateTime.month(.wide).year())
            return String(localized: "start.fromMonth", defaultValue: "From \(name)")
        case .day(let date), .photo(let date):
            return String(localized: "start.fromDay", defaultValue: "From \(shortDay(date))")
        }
    }

    /// «14 Mar 2024 · 5,214 to go».
    private var details: String {
        let day: String?
        switch start.choice {
        case .preset(.resume): day = start.resumeDate.map(shortDay)
        case .preset(.newPhotos):
            day = start.newSince.map { String(localized: "start.since", defaultValue: "Since \(shortDay($0))") }
        case .preset(.oldest): day = start.timeline?.firstDate.map(shortDay)
        case .month, .day, .photo: day = nil
        }
        return [day, left(isAlone: day == nil)].compactMap(\.self).joined(separator: " · ")
    }

    private func left(isAlone: Bool) -> String? {
        guard let count = start.remaining else { return nil }
        if count == 0 {
            let nothing = String(localized: "start.nothingLeft", defaultValue: "nothing left")
            return isAlone ? nothing.prefix(1).localizedUppercase + nothing.dropFirst() : nothing
        }
        return isAlone ? String(localized: "\(count) photos from here") : String(localized: "\(count) to go")
    }

    private func shortDay(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year())
    }

    // MARK: - Timeline

    @ViewBuilder
    private var tape: some View {
        if let timeline = start.timeline, !timeline.months.isEmpty {
            MonthTimeline(
                timeline: timeline,
                selected: timeline.monthIndex(of: start.startDate),
                marked: start.resumeDate.map(timeline.monthIndex(of:))
            ) { month in
                start.pick(.month(month.start))
            }
            .transition(.opacity)
        } else {
            // Its place is kept, so nothing jumps when the count is ready.
            Color.clear.frame(height: 62)
        }
    }

    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                placeLegend
                Spacer(minLength: 0)
                Text("Drag to choose")
            }
            placeLegend
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.footnote)
        .quietText()
        .lineLimit(1)
        .opacity(start.timeline?.months.isEmpty == false ? 1 : 0)
        .accessibilityHidden(true)
    }

    /// What the dot under the timeline means.
    @ViewBuilder
    private var placeLegend: some View {
        if start.resumeDate != nil {
            HStack(spacing: 6) {
                Circle()
                    .fill(Color.ink)
                    .frame(width: 7, height: 7)
                Text("Where you left off")
            }
        }
    }
}

/// The first photos of the session, one over the other.
private struct StartThumbnails: View {
    let identifiers: [String]

    var body: some View {
        if !identifiers.isEmpty {
            HStack(spacing: -9) {
                ForEach(Array(identifiers.enumerated()), id: \.offset) { _, identifier in
                    StartThumbnail(identifier: identifier)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

private struct StartThumbnail: View {
    let identifier: String
    @State private var image: UIImage?

    private let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)

    var body: some View {
        shape
            .fill(.quaternary)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .frame(width: 28, height: 28)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color(.systemBackground).opacity(0.9), lineWidth: 1.5))
            .task(id: identifier) {
                do {
                    // Not one for each month that goes by under the finger.
                    try await Task.sleep(for: .milliseconds(120))
                } catch {
                    return // Another photo already: that one loads its own.
                }
                let loaded = await CalendarThumbnailCache.shared.image(for: identifier)
                if !Task.isCancelled { image = loaded }
            }
    }
}
