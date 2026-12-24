import SwiftUI
import SwiftData
import Photos

enum CullaMode: String, CaseIterable {
    case cullaing
    case thisDay
    case duplicates
}

/// Home. Its middle changes with the mode: where to start in Cullaing, today's
/// date in This Day, and the entry to the sweep in Duplicates.
struct DatePickerView: View {
    @Binding var selectedDate: Date?
    @Binding var selectedAlbum: PhoneAlbum?
    @Binding var sortMode: SortMode
    @Binding var focusDuration: TimeInterval?
    @Binding var isOnThisDay: Bool
    @Binding var showGalleries: Bool
    @Binding var showDuplicateSweep: Bool
    @Binding var isReady: Bool
    @Binding var selectedMode: CullaMode

    @Environment(\.appAccent) private var accent
    @Environment(SubscriptionManager.self) private var subscriptions
    @Environment(\.modelContext) private var modelContext

    @State private var showPaywall = false

    @AppStorage("showCullaEyes") private var showCullaEyes = false
    @AppStorage("includeVideos") private var includeVideos = true
    @AppStorage(OnboardingKey.walkthroughComplete) private var hasCompletedWalkthrough = false

    private let photoService = PhotoLibraryService.shared
    @State private var earliestDate: Date?
    @State private var latestDate: Date?
    @State private var albums: [PhoneAlbum] = []
    @State private var unsortedCount: Int = 0
    @State private var favoritesCount: Int = 0
    @State private var showAlbumPicker = false
    @State private var showFullCalendar = false
    @State private var showDismissedPhotos = false
    @State private var showSettings = false
    /// The running calendar warm-up, so a newer one can replace it.
    @State private var warmUpTask: Task<Void, Never>?

    /// True while a sheet covers the home screen. The moving background then
    /// stops drawing frames nobody can see, which saves battery. (The photo
    /// grid opens from inside the calendar sheet, so the calendar covers it.)
    private var isCoveredBySheet: Bool {
        showSettings || showFullCalendar || showAlbumPicker
            || showDismissedPhotos || showPaywall || showGalleries
    }
    @State private var permissionDenied = false
    @State private var noPhotosAvailable = false
    @State private var limitedBannerDismissed = false
    @State private var start = HomeStartPoint()
    /// The day the calendar opens on. Only a tap there makes it the start.
    @State private var calendarDate = Date.now

    @Query(filter: #Predicate<SortedPhoto> { !$0.isImported }) private var sortedPhotos: [SortedPhoto]
    @Query private var dismissedPhotos: [DismissedPhoto]
    /// 8 pt at the normal text size, bigger for people who enlarge the text.
    @ScaledMetric(relativeTo: .caption2) private var trashBadgeSize: CGFloat = 8

    var body: some View {
        VStack(spacing: 28) {
            if earliestDate != nil, latestDate != nil {
                // MARK: - CULLA EYES HIDDEN — restore in vNext
                // if showCullaEyes {
                //     CullaEyes()
                //         .tint(accent)
                //         .padding(.top, 8)
                // }

                Spacer()

                ZStack {
                    startPoint
                        .opacity(selectedMode == .cullaing ? 1 : 0)
                        .allowsHitTesting(selectedMode == .cullaing)

                    thisDayHeader
                        .opacity(selectedMode == .thisDay ? 1 : 0)
                        .allowsHitTesting(false)

                    HomeDuplicateEntryButton(
                        onStart: { startAction() },
                        onLocked: { showPaywall = true }
                    )
                    .opacity(selectedMode == .duplicates ? 1 : 0)
                    .allowsHitTesting(selectedMode == .duplicates)
                }
                .animation(.easeInOut(duration: 0.25), value: selectedMode)

                Spacer()

                // Album + sort mode + start button — anchored just above the bottom toolbar
                VStack(spacing: 12) {
                    if selectedMode == .cullaing {
                        HomeAlbumFilterButton(
                            selectedAlbum: selectedAlbum,
                            onTap: { showAlbumPicker = true },
                            onClear: {
                                selectedAlbum = nil
                                sortMode = .copy
                            }
                        )
                    }

                    if selectedMode == .thisDay {
                        Text("Photos already sorted into galleries also appear here.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                            .transition(.opacity)
                    }

                    if selectedMode == .cullaing && selectedAlbum.map({ !PhoneAlbum.isVirtual($0.collectionIdentifier) }) == true {
                        sortModePicker
                            .transition(.scale(scale: 0.85, anchor: .top).combined(with: .opacity))
                    }

                    if selectedMode != .duplicates {
                        HomeActionButtons(
                            selectedMode: selectedMode,
                            focusDuration: $focusDuration,
                            onStart: { startAction() }
                        )
                    }
                }

            } else if permissionDenied {
                Spacer()
                HomePhotoAccessMessage(
                    title: "Photo access required",
                    message: "Culla needs access to your photo library to organize your photos."
                )
                Spacer()
            } else if noPhotosAvailable {
                Spacer()
                HomePhotoAccessMessage(
                    title: "No photos selected",
                    message: "You've given Culla limited access but haven't selected any photos. Open Settings to choose which photos to share."
                )
                Spacer()
            } else {
                Spacer()
                ProgressView("Loading your library...")
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            PhotoCarouselBackground(
                albumIdentifier: selectedAlbum?.collectionIdentifier,
                isPaused: isCoveredBySheet,
                isSharpened: selectedMode == .duplicates
            )
            .accessibilityHidden(true)
        }
        .animation(.easeInOut(duration: 0.25), value: selectedMode)
        .animation(.easeIn(duration: 0.2), value: earliestDate != nil)
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: selectedAlbum?.collectionIdentifier)
        .safeAreaInset(edge: .top) {
            if photoService.authorizationStatus == .limited && !limitedBannerDismissed {
                HomeLimitedAccessBanner(
                    onSelectionChanged: { await loadLibrary() },
                    onDismiss: { limitedBannerDismissed = true }
                )
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: limitedBannerDismissed)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gear")
                }
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("home.settings")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showGalleries = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "rectangle.stack")
                        Text("Galleries")
                    }
                }
                .tourTarget(.galleriesButton)
            }
            if #available(iOS 26, *) {
                // The picker brings its own glass: the bar's would be a second
                // balloon around it.
                ToolbarItem(placement: .bottomBar) { modePicker }
                    .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .bottomBar) { modePicker }
            }
            if !dismissedPhotos.isEmpty {
                ToolbarItem(placement: .bottomBar) {
                    Spacer()
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        showDismissedPhotos = true
                    } label: {
                        Image(systemName: "trash")
                            .overlay(alignment: .topTrailing) {
                                Text("\(dismissedPhotos.count)")
                                    .font(.system(size: min(max(trashBadgeSize, 8), 13), weight: .bold))
                                    .foregroundStyle(Color(.systemBackground))
                                    .padding(3)
                                    .background(Color.ink, in: Circle())
                                    .offset(x: 6, y: -6)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismissed Photos")
                    .accessibilityValue("\(dismissedPhotos.count) photos")
                    .accessibilityIdentifier("home.trash")
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showFullCalendar) {
            HomeCalendarSheet(
                selectedDate: Binding {
                    calendarDate
                } set: { date in
                    calendarDate = date
                    start.pick(.day(date))
                },
                earliest: earliestDate,
                latest: latestDate,
                albumIdentifier: selectedAlbum?.collectionIdentifier,
                onPhotoPicked: { photoDate in
                    start.pick(.photo(photoDate))
                    showFullCalendar = false
                },
                onDone: { showFullCalendar = false }
            )
            .tint(accent)
        }
        .sheet(isPresented: $showAlbumPicker) {
            NavigationStack {
                AlbumPickerView(albums: albums, unsortedCount: unsortedCount, favoritesCount: favoritesCount) { album in
                    selectedAlbum = album
                }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel") { showAlbumPicker = false }
                    }
                }
            }
        }
        .sheet(isPresented: $showDismissedPhotos) {
            NavigationStack {
                DismissedPhotosView()
            }
        }
        .sheet(isPresented: $showPaywall) {
            PaywallSheet(onClose: { showPaywall = false })
        }
        .task {
            let status = await photoService.requestAuthorization()
            guard status == .authorized || status == .limited else {
                permissionDenied = true
                isReady = true
                return
            }
            await loadLibrary()
        }
        .onAppear {
            ReviewManager.shared.checkAndRequestReview(sortedCount: sortedPhotos.count)
        }
        .task(id: countKey) { await countWhatIsLeft() }
        .onChange(of: selectedAlbum?.collectionIdentifier, initial: true) { _, album in
            // Home is a new view after each session, with the album still picked.
            if start.album != album { start.startOver(inAlbum: album) }
        }
        .onChange(of: includeVideos) {
            Task { await loadLibrary() }
        }
        .onChange(of: hasCompletedWalkthrough) { _, done in
            if done { scheduleCalendarWarmUp() }
        }
    }

    private var modePicker: some View {
        Picker("Mode", selection: $selectedMode) {
            Text("Cullaing").tag(CullaMode.cullaing)
            Text("This Day").tag(CullaMode.thisDay)
            Text("Duplicates").tag(CullaMode.duplicates)
        }
        .pickerStyle(.segmented)
    }

    // MARK: - Actions

    private func startAction() {
        // The clutter deck is Pro. Its row in the album list already asks;
        // this catches a subscription that ended after it was picked.
        if selectedMode == .cullaing, selectedAlbum?.isClutter == true, !subscriptions.isPro {
            showPaywall = true
            return
        }
        Haptics.startCullaing()
        switch selectedMode {
        case .cullaing:
            StartPointMemory.nextSession(keepsPlace: start.keepsPlace)
            selectedDate = start.startDate
        case .thisDay:
            isOnThisDay = true
            selectedDate = .now
        case .duplicates:
            showDuplicateSweep = true
        }
    }

    // MARK: - Start Point

    private var startPoint: some View {
        HomeStartPointView(start: start) {
            calendarDate = min(max(start.startDate, earliestDate ?? .distantPast), latestDate ?? .distantFuture)
            showFullCalendar = true
        }
        .tourTarget(.startPoint)
    }

    /// When any of this changes, what's left has to be counted again.
    private struct CountKey: Equatable {
        let isLoaded: Bool
        let album: String?
        let includesVideos: Bool
        let libraryChanges: Int
        let sorted: Int
        let dismissed: Int
    }

    private var countKey: CountKey {
        CountKey(
            isLoaded: earliestDate != nil,
            album: selectedAlbum?.collectionIdentifier,
            includesVideos: includeVideos,
            libraryChanges: photoService.libraryChangeCount,
            sorted: sortedPhotos.count,
            dismissed: dismissedPhotos.count
        )
    }

    private func countWhatIsLeft() async {
        guard earliestDate != nil else { return }
        let album = selectedAlbum?.collectionIdentifier
        if start.album != album { start.startOver(inAlbum: album) }
        if start.timeline != nil {
            // Changes arrive in bursts: the next one cancels this wait.
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
        }
        await start.count(with: modelContext.container, photoService: photoService)
    }

    // MARK: - Sort Mode Picker

    private var sortModePicker: some View {
        VStack(spacing: 6) {
            Picker("Sort mode", selection: $sortMode) {
                Text("Keep in album").tag(SortMode.copy)
                Text("Move out").tag(SortMode.move)
            }
            .pickerStyle(.segmented)

            Text(sortMode == .copy
                 ? "Sorted photos stay in the source album too."
                 : "Sorted photos are removed from the source album.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
    }

    // MARK: - This Day Header

    /// This Day always looks at today's date in past years, so it shows that
    /// date where Cullaing shows where to start.
    private var thisDayHeader: some View {
        VStack(spacing: 8) {
            Text(Date.now, format: .dateTime.day().month(.wide))
                .font(.system(size: 44, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
            Text("Photos from this day in past years")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal)
    }

    // MARK: - Library Loading

    /// Fetches date range, albums, and counts. Resets empty/error states
    /// so the view reflects the current authorized photo set.
    /// The home screen shows as soon as the date range is known. Albums and
    /// counts only feed the album picker, so they load afterwards.
    @MainActor
    private func loadLibrary() async {
        let service = photoService
        // PhotoKit can be slow the first time it is asked. Keep it off the main thread.
        let range = await Task.detached(priority: .userInitiated) {
            service.photoDateRange()
        }.value

        guard let range else {
            earliestDate = nil
            latestDate = nil
            noPhotosAvailable = true
            isReady = true
            return
        }

        noPhotosAvailable = false
        earliestDate = range.earliest
        latestDate = range.latest
        isReady = true

        // Albums and counts only feed the album picker. Load them once the screen is up.
        let excludedIDs = Set(sortedPhotos.map(\.assetIdentifier))
        let extras = await Task.detached(priority: .utility) {
            (albums: service.fetchAlbums(),
             unsorted: service.unsortedPhotoCount(excluding: excludedIDs),
             favorites: service.favoritesPhotoCount())
        }.value
        albums = extras.albums
        unsortedCount = extras.unsorted
        favoritesCount = extras.favorites

        scheduleCalendarWarmUp()
    }

    /// Fills the calendar thumbnail cache in the background. It waits a moment so the
    /// home screen can settle, and it never runs while the first-launch tour is showing:
    /// on a fresh install it has thousands of thumbnails to make, which made the tour stutter.
    private func scheduleCalendarWarmUp() {
        guard hasCompletedWalkthrough, let earliest = earliestDate, let latest = latestDate else { return }
        warmUpTask?.cancel()
        let service = photoService
        warmUpTask = Task.detached(priority: .background) {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await service.warmCalendarCache(from: earliest, to: latest)
        }
    }
}
