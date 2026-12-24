import SwiftUI
import SwiftData
import Photos

@main
struct CullaApp: App {
    /// Fresh random neon picked once per cold launch — stable for the full session.
    private static let sessionRandomHex: String = Color.neonHexes.randomElement()!

    /// Single container created once at launch — shared by every view, including sheets.
    /// Nil when the data can't be opened: the app then explains it instead of closing.
    @State private var container: ModelContainer?

    @AppStorage("accentColorMode") private var accentMode = "random"
    @AppStorage("customAccentHex") private var customAccentHex = ""
    @AppStorage("appColorScheme") private var colorSchemeString = "system"
    @AppStorage("statusBarVisible") private var statusBarVisible = false

    init() {
        #if DEBUG || CULLA_SANDBOX
        // Copies every print to a file on the phone for the device test
        // script (scripts/device-test). Never in the App Store build.
        DeviceTestLog.start()
        #endif
        #if CULLA_SANDBOX
        // The test app «Culla pruebas»: a pretend photo library (culla/Sandbox).
        SandboxStart.run()
        #endif
        _container = State(initialValue: CullaStore.open())
        // MARK: - FREEMIUM HIDDEN — restore in vNext
        // RevenueCat isn't in the app while freemium is disabled, so that the privacy
        // policy's "no third-party SDKs" is true. The paywall and everything needed to
        // bring it back are in `archive/revenuecat`. Restore this line with them.
        // SubscriptionManager.shared.configure()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let container {
                    SplashGate()
                        .modelContainer(container)
                } else {
                    StoreErrorView { container = CullaStore.open() }
                }
            }
            .tint(.primary)
            .environment(\.appAccent, currentAccent)
            .environment(SubscriptionManager.shared)
            .preferredColorScheme(preferredScheme)
            .statusBarHidden(!statusBarVisible)
        }
    }

    private var currentAccent: Color {
        if accentMode == "custom" && !customAccentHex.isEmpty {
            return Color.adaptiveNeon(hex: customAccentHex)
        }
        return Color.adaptiveNeon(hex: Self.sessionRandomHex)
    }

    private var preferredScheme: ColorScheme? {
        switch colorSchemeString {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }
}

/// Shows the app icon until the content is ready, then gates paywall and walkthrough.
private struct SplashGate: View {
    @State private var isReady = false
    @AppStorage("hasSeenPaywall") private var hasSeenPaywall = false
    @AppStorage(OnboardingKey.walkthroughComplete) private var hasCompletedWalkthrough = false
    @State private var showPaywall = false
    @State private var showWalkthrough = false
    @State private var currentTourStep: TourStep = TourStep.flow[0]
    /// The pending tour start. Several events can ask for the tour at once,
    /// so a new request replaces the old one and the tour only starts once.
    @State private var tourStartTask: Task<Void, Never>?
    @State private var paywallDismissible = true
    @State private var sidebarGalleryIDs: Set<UUID> = {
        guard let data = UserDefaults.standard.data(forKey: "sidebarGalleryIDs") else { return [] }
        do {
            return try JSONDecoder().decode(Set<UUID>.self, from: data)
        } catch {
            print("culla: Couldn't read which galleries are on for swiping: \(error)")
            return []
        }
    }()

    @Environment(SubscriptionManager.self) private var subscriptions

    private var maxSidebarGalleries: Int {
        subscriptions.isPro ? 10 : SubscriptionManager.freeGalleryLimit
    }

    var body: some View {
        ZStack {
            ContentView(isReady: $isReady, sidebarGalleryIDs: $sidebarGalleryIDs, maxSidebarGalleries: maxSidebarGalleries)
                .opacity(isReady ? 1 : 0)

            if !isReady {
                splashView
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.4), value: isReady)
        .background { MissingPhotoCleanup() }
        .sheet(isPresented: $showPaywall) {
            PaywallSheet(
                onClose: { showPaywall = false },
                dismissible: paywallDismissible
            )
            .interactiveDismissDisabled(!paywallDismissible)
        }
        .onChange(of: showPaywall) { _, isShowing in
            guard !isShowing else { return }
            // Fires for every dismiss path: X button, swipe, purchase, restore
            hasSeenPaywall = true
            scheduleWalkthroughIfNeeded()
        }
        .overlayPreferenceValue(TourAnchorsKey.self) { anchors in
            // ignoresSafeArea is critical: the GeometryReader's origin must sit at
            // screen-(0,0) so that `proxy[anchor]` returns rects in the same
            // full-screen coordinate space the TourContainer renders into.
            // Otherwise spotlights drift up by safeTop and down by safeBottom.
            GeometryReader { proxy in
                if showWalkthrough {
                    TourContainer(
                        currentStep: $currentTourStep,
                        targetFrame: { target in
                            anchors[target].map { proxy[$0] }
                        },
                        onComplete: { finishTour() }
                    )
                    .transition(.opacity)
                }
            }
            .ignoresSafeArea()
        }
        .environment(\.activeTourStep, showWalkthrough ? currentTourStep : nil)
        .environment(\.tourAdvance, showWalkthrough ? { advanceTour() } : nil)
        .onChange(of: isReady) { _, ready in
            guard ready else { return }
            if subscriptions.subscriptionExpired {
                paywallDismissible = true
                showPaywall = true
            } else {
                scheduleWalkthroughIfNeeded()
            }
        }
        .onChange(of: subscriptions.subscriptionExpired) { _, expired in
            if expired && !showPaywall {
                paywallDismissible = true
                showPaywall = true
            }
        }
        .onChange(of: PhotoLibraryService.shared.authorizationStatus) { _, newStatus in
            if newStatus == .authorized || newStatus == .limited {
                scheduleWalkthroughIfNeeded()
            }
        }
        .onChange(of: hasCompletedWalkthrough) { _, completed in
            if !completed && isReady {
                scheduleWalkthroughIfNeeded()
            }
        }
        .onChange(of: sidebarGalleryIDs) { _, newValue in
            do {
                UserDefaults.standard.set(try JSONEncoder().encode(newValue), forKey: "sidebarGalleryIDs")
            } catch {
                print("culla: Couldn't save which galleries are on for swiping: \(error)")
            }
        }
    }

    /// Moves the tour on from outside the card (the banner in the Galleries sheet).
    /// The tour animates the change with its own spring.
    private func advanceTour() {
        guard let next = currentTourStep.next else { finishTour(); return }
        currentTourStep = next
    }

    private func scheduleWalkthroughIfNeeded() {
        let photoStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard isReady, !showWalkthrough, !hasCompletedWalkthrough,
              !subscriptions.subscriptionExpired,
              photoStatus == .authorized || photoStatus == .limited else { return }
        // Several events can ask for the tour at once. Only the last request counts.
        tourStartTask?.cancel()
        tourStartTask = Task {
            // Let the splash fade out (0.4 s) and the date wheel finish drawing.
            try? await Task.sleep(for: .seconds(0.9))
            guard !Task.isCancelled, !showWalkthrough else { return }
            currentTourStep = TourStep.flow[0]
            withAnimation(.easeOut(duration: 0.35)) { showWalkthrough = true }
        }
    }

    /// Ends the tour for good and fades it out.
    private func finishTour() {
        hasCompletedWalkthrough = true
        withAnimation(.easeOut(duration: 0.25)) { showWalkthrough = false }
    }

    private var splashView: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Image("LaunchIcon")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 80, height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: 18))

                Text("culla")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(.primary)
            }
        }
    }
}
