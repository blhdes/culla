import SwiftUI

/// Whether Home has the person's photos behind it (Settings → background).
@propertyWrapper
struct HasPhotoWall: DynamicProperty {
    @AppStorage("dynamicBackgroundMode") private var mode = "off"
    @Environment(SubscriptionManager.self) private var subscriptions

    var wrappedValue: Bool { subscriptions.isPro && mode != "off" }
}

extension View {
    /// The small texts of Home: grey, and nearly black (or white) over photos,
    /// where grey can't be read.
    func quietText() -> some View { modifier(QuietText()) }
}

private struct QuietText: ViewModifier {
    @HasPhotoWall private var hasPhotoWall

    func body(content: Content) -> some View {
        content.foregroundStyle(hasPhotoWall ? AnyShapeStyle(Color.ink.opacity(0.88)) : AnyShapeStyle(.secondary))
    }
}
