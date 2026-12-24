import Foundation
import Observation

/// Who is Pro, and the free plan's limits.
///
/// The full version, with RevenueCat, purchases and the free Pro for people who
/// bought the first paid builds, is kept in `archive/revenuecat`.
@Observable
final class SubscriptionManager {
    static let shared = SubscriptionManager()

    static let dailySwipeLimit = 20
    static let freeGalleryLimit = 3

    private static let swipeCountKey  = "dailySwipeCount"
    private static let swipeDateKey   = "dailySwipeDate"

    private(set) var todaySwipeCount: Int = 0

    // MARK: - FREEMIUM HIDDEN — restore in vNext
    //
    // The freemium model is temporarily disabled: everyone is treated as Pro,
    // no paywalls are gated, no daily swipe limit applies. Each property below
    // is hard-coded to the "unlocked" branch so every `if !isPro` / `if hasReachedDailyLimit`
    // / `if subscriptionExpired` check across the codebase resolves to the unlocked path
    // without having to touch every call site. The original logic is in
    // `archive/revenuecat/SubscriptionManager.swift`.

    var isPro: Bool {
        #if DEBUG || CULLA_SANDBOX
        // The device test's free-user check (Q5) launches with
        // `-DeviceTestFreeUser YES`. It only looks at the Pro badge: there's
        // no paywall to open while it's switched off.
        if UserDefaults.standard.bool(forKey: "DeviceTestFreeUser") { return false }
        #endif
        return true
    }

    /// True if the user has ever activated Culla Pro (trial or paid) but it is now inactive.
    var subscriptionExpired: Bool { false }

    /// True when a free user has used all 20 swipes for today.
    var hasReachedDailyLimit: Bool { false }

    private init() {}

    /// Syncs `todaySwipeCount` with UserDefaults, resetting it if the calendar day has rolled over.
    func refreshDailyCount() {
        todaySwipeCount = liveSwipeCount()
    }

    /// Increments the daily swipe counter. No-op for Pro users.
    func recordSwipe() {
        guard !isPro else { return }
        let today = Self.todayString()
        let stored = UserDefaults.standard.string(forKey: Self.swipeDateKey) ?? ""
        if stored != today {
            UserDefaults.standard.set(today, forKey: Self.swipeDateKey)
            UserDefaults.standard.set(1, forKey: Self.swipeCountKey)
            todaySwipeCount = 1
        } else {
            let newCount = UserDefaults.standard.integer(forKey: Self.swipeCountKey) + 1
            UserDefaults.standard.set(newCount, forKey: Self.swipeCountKey)
            todaySwipeCount = newCount
        }
    }

    private func liveSwipeCount() -> Int {
        let today = Self.todayString()
        let stored = UserDefaults.standard.string(forKey: Self.swipeDateKey) ?? ""
        guard stored == today else { return 0 }
        return UserDefaults.standard.integer(forKey: Self.swipeCountKey)
    }

    private static func todayString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    /// Nothing to restore while the paywall is switched off.
    func restorePurchases() async throws {}
}
