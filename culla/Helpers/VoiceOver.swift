import SwiftUI

/// What VoiceOver says where the screen only shows a picture.
enum VoiceOver {

    /// "Photo, 23 December 2026 at 18:04", or "Video, 12 seconds, …".
    static func describe(date: Date?, videoDuration: TimeInterval? = nil) -> String {
        var parts: [String] = []
        if let videoDuration {
            parts.append(String(localized: "Video"))
            parts.append(Duration.seconds(videoDuration.rounded()).formatted(
                .units(allowed: [.hours, .minutes, .seconds], width: .wide)
            ))
        } else {
            parts.append(String(localized: "Photo"))
        }
        if let date {
            parts.append(date.formatted(date: .long, time: .shortened))
        }
        return parts.joined(separator: ", ")
    }

    /// «Favourite» for a photo with a heart, nothing for the rest.
    static func favorite(_ isFavorite: Bool) -> String {
        guard isFavorite else { return "" }
        // Own key: the "Favourite" of the swipe hint is a verb in some languages.
        return String(localized: "voiceover.favourite", defaultValue: "Favourite")
    }

    /// Reads a short message out, for something the screen shows only for a moment.
    static func announce(_ message: String) {
        var text = AttributedString(message)
        // Otherwise the next photo's name cuts it off.
        text.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(text).post()
    }
}

extension View {
    /// Turns a picture that reacts to taps into one VoiceOver button. The
    /// picture keeps its own label, and double-tapping runs `action`.
    func voiceOverButton(isSelected: Bool = false, action: @escaping () -> Void) -> some View {
        accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, action)
    }
}
