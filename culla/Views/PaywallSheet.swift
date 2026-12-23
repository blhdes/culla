import SwiftUI

/// Holds the paywall's place while it's switched off, so the screens that open
/// it don't change. Nothing opens it today (`isPro` is always true); if
/// something did, it would close itself.
///
/// The real one, with RevenueCat, is kept in `archive/revenuecat`.
struct PaywallSheet: View {
    let onClose: () -> Void
    var dismissible: Bool = true

    var body: some View {
        Color.clear.onAppear(perform: onClose)
    }
}
