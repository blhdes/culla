import SwiftUI
import SwiftData

struct GalleriesView: View {
    @Binding var sidebarGalleryIDs: Set<UUID>
    let maxSidebarGalleries: Int

    @Environment(\.modelContext) private var modelContext
    @Environment(\.appAccent) private var accent
    @Environment(SubscriptionManager.self) private var subscriptions
    @Environment(\.activeTourStep) private var tourStep
    @Environment(\.dismiss) private var dismiss
    @AppStorage("sidebarTintMode") private var sidebarTintMode = "gallery"
    // Shared with GallerySelectionSheet via the same keys, so the sort choice is
    // consistent across both gallery sheets and survives relaunch.
    @AppStorage("gallerySortField") private var sortFieldRaw = GallerySortField.custom.rawValue
    @AppStorage("gallerySortDescending") private var sortDescending = false
    /// Only photos the user actually sorted — excludes imports. Filtered by the
    /// database itself, so imported albums' photos are never loaded just to be
    /// thrown away on every redraw.
    @Query(filter: #Predicate<SortedPhoto> { !$0.isImported }) private var sortedPhotos: [SortedPhoto]
    @Query(sort: \Gallery.displayOrder) private var galleries: [Gallery]

    /// Bridges the persisted raw string to the typed field the `SortChip` binds.
    private var sortField: Binding<GallerySortField> {
        Binding(
            get: { GallerySortField(rawValue: sortFieldRaw) ?? .custom },
            set: { sortFieldRaw = $0.rawValue }
        )
    }

    /// The galleries in the order the chosen sort dictates. `custom` falls
    /// straight through to the `displayOrder` query, which is what lets the
    /// Edit-mode drag reorder keep working.
    private var sortedGalleries: [Gallery] {
        galleries.sortedBy(field: sortField.wrappedValue, descending: sortDescending)
    }
    @State private var viewModel: GalleryViewModel?
    @State private var insightsViewModel = InsightsViewModel()

    @State private var navPath: [Gallery] = []
    @State private var editMode: EditMode = .inactive

    @State private var newGalleryName = ""
    @State private var showCreateAlert = false
    @State private var showAlbumImport = false
    @State private var showInsights = false
    @State private var showPaywall = false
    /// The gallery whose row is asking "Delete …?". An id, not the model:
    /// the gallery is deleted while its row is still on its way out.
    @State private var deletingID: UUID?
    @State private var namesBeforeEdit: [UUID: String] = [:]
    /// Where the list starts on the screen, for the header that stays pinned there.
    @State private var listTop: CGFloat = 0

    var body: some View {
        NavigationStack(path: $navPath) {
        List {
            if let step = tourStep, step == .galleries {
                TourSheetBanner(
                    step: step,
                    galleriesCount: galleries.count
                )
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 4, trailing: 0))
            }

            GalleriesStatsHeader(
                sortedCount: sortedPhotos.count,
                currentStreak: insightsViewModel.currentStreak,
                isPro: subscriptions.isPro,
                onTap: {
                    if subscriptions.isPro {
                        showInsights = true
                    } else {
                        showPaywall = true
                    }
                }
            )
            .accessibilityIdentifier("galleries.stats")
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 6, trailing: 16))

            if galleries.isEmpty {
                ContentUnavailableView(
                    "No Galleries",
                    systemImage: "rectangle.stack",
                    description: Text("Galleries you create will appear here.")
                )
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(sortedGalleries) { gallery in
                        NavigationLink(value: gallery) {
                            GalleriesRow(
                                gallery: gallery,
                                isActive: sidebarGalleryIDs.contains(gallery.id),
                                color: tint(gallery),
                                isEditing: editMode == .active,
                                onToggleSelection: { toggleSelection(gallery) },
                                onSubmitName: { saveEditedNames() }
                            )
                        }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                        // A plain role, not .destructive: that role slides the
                        // row away before the answer. No full swipe, so a long
                        // swipe can't skip the question.
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                deletingID = gallery.id
                            } label: {
                                Image(systemName: "trash")
                            }
                            .accessibilityLabel("Delete gallery")
                            .tint(.red)
                        }
                        // On the row, not the list, so the question opens beside it.
                        .deleteGalleryConfirmation(
                            name: gallery.name,
                            isPresented: isDeleting(gallery),
                            onDeleteWithPhotos: { await viewModel?.deleteGalleryAndPhotos(gallery) },
                            onDeleteKeepPhotos: { viewModel?.deleteGallery(gallery) },
                            onUnlink: { viewModel?.unlinkGallery(gallery) }
                        )
                    }
                    .onMove { source, destination in
                        // Manual reorder only makes sense in the natural order —
                        // a derived sort owns the order otherwise.
                        guard sortField.wrappedValue == .custom else { return }
                        var reordered = galleries
                        reordered.move(fromOffsets: source, toOffset: destination)
                        for (index, gallery) in reordered.enumerated() {
                            gallery.displayOrder = index
                        }
                        modelContext.saveOrLog("the galleries' order")
                    }
                } header: {
                    HStack {
                        PinnedHeaderText(
                            text: selectionStatusText,
                            color: activeGalleryCount == 0 ? .orange : .secondary,
                            listTop: listTop
                        )
                        .textCase(nil)
                        Spacer()
                        SortChip(field: sortField, descending: $sortDescending)
                    }
                }
            }
        }
        .listStyle(.plain)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { listTop = $0 }
        .scrollContentBackground(.hidden)
        .background(Color(.systemBackground).ignoresSafeArea())
        .environment(\.editMode, $editMode)
        .navigationTitle("Galleries")
        .navigationDestination(for: Gallery.self) { gallery in
            GalleryDetailView(gallery: gallery, viewModel: viewModel)
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if !galleries.isEmpty {
                    Button(editMode == .active ? "Done" : "Edit") {
                        withAnimation {
                            editMode = editMode == .active ? .inactive : .active
                        }
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showCreateAlert = true
                    } label: {
                        Label("Create New", systemImage: "plus")
                    }

                    Button {
                        showAlbumImport = true
                    } label: {
                        Label("Import from Phone", systemImage: "square.and.arrow.down")
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New Gallery")
            }
        }
        .sheet(isPresented: $showAlbumImport) {
            AlbumImportSheet { newIDs in
                for id in newIDs where sidebarGalleryIDs.count < maxSidebarGalleries {
                    sidebarGalleryIDs.insert(id)
                }
            }
            .tint(accent)
        }
        .alert("New Gallery", isPresented: $showCreateAlert) {
            TextField("Name", text: $newGalleryName)
            Button("Create") {
                let name = newGalleryName.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty {
                    viewModel?.createGallery(name: name)
                }
                newGalleryName = ""
            }
            Button("Cancel", role: .cancel) {
                newGalleryName = ""
            }
        }
        // Full-screen rather than a sheet — Insights reads as a focused
        // destination, with no receded parent card peeking behind it.
        .fullScreenCover(isPresented: $showInsights) {
            InsightsView()
        }
        .sheet(isPresented: $showPaywall) {
            PaywallSheet(onClose: { showPaywall = false })
        }
        .task {
            if viewModel == nil {
                viewModel = GalleryViewModel(modelContext: modelContext)
            }
            insightsViewModel.calculateStreaks(from: sortedPhotos.map(\.sortedAt))
        }
        .onChange(of: sortedPhotos.count) {
            insightsViewModel.calculateStreaks(from: sortedPhotos.map(\.sortedAt))
        }
        // Forget deleted galleries (on open, and whenever one is removed) so
        // they stop counting toward the swipe-sidebar limit.
        .onChange(of: galleries.map(\.id), initial: true) {
            $sidebarGalleryIDs.pruneDeletedGalleries(keeping: galleries)
        }
        .onChange(of: editMode) { _, newMode in
            if newMode == .active {
                namesBeforeEdit = viewModel?.currentNames() ?? [:]
            } else if newMode == .inactive {
                saveEditedNames()
            }
        }
        } // NavigationStack
        // On the stack, so it also shows after deleting from the gallery's own screen.
        .undeletablePhotosAlert(isPresented: Binding(
            get: { viewModel?.hasUndeletablePhotos ?? false },
            set: { viewModel?.hasUndeletablePhotos = $0 }
        ))
        // Closed while still editing, without tapping Done.
        .onDisappear {
            if editMode == .active { saveEditedNames() }
        }
        .onChange(of: galleries.map(\.id)) { oldIDs, newIDs in
            // During the tour a new gallery is switched on for swiping right away,
            // so the first session has somewhere to put photos.
            guard tourStep == .galleries else { return }
            for id in newIDs where !oldIDs.contains(id) && sidebarGalleryIDs.count < maxSidebarGalleries {
                sidebarGalleryIDs.insert(id)
            }
        }
        .onChange(of: tourStep) { oldStep, newStep in
            // "Continue" on the banner moved the tour on. Close the sheet so the Start button shows.
            if oldStep == .galleries, newStep == .start { dismiss() }
        }
    }

    // MARK: - Rename

    private func saveEditedNames() {
        guard let viewModel else { return }
        viewModel.saveNames(editedFrom: namesBeforeEdit)
        namesBeforeEdit = viewModel.currentNames()
    }

    // MARK: - Selection

    /// The colour a gallery presents in this sheet. In "accent" sidebar mode
    /// per-gallery colours are switched off — every gallery uses the single
    /// app accent, so selection reads as one cohesive hue.
    private func tint(_ gallery: Gallery) -> Color {
        sidebarTintMode == "accent" ? accent : gallery.color
    }

    /// True only for the swiped row, so only its question is up.
    private func isDeleting(_ gallery: Gallery) -> Binding<Bool> {
        let id = gallery.id
        return Binding(
            get: { deletingID == id },
            set: { if !$0 { deletingID = nil } }
        )
    }

    private func toggleSelection(_ gallery: Gallery) {
        if sidebarGalleryIDs.contains(gallery.id) {
            sidebarGalleryIDs.remove(gallery.id)
        } else if sidebarGalleryIDs.count >= maxSidebarGalleries {
            if !subscriptions.isPro { showPaywall = true }
        } else {
            sidebarGalleryIDs.insert(gallery.id)
        }
    }

    private var activeGalleryCount: Int {
        sidebarGalleryIDs.filter { id in galleries.contains { $0.id == id } }.count
    }

    private var selectionStatusText: String {
        let active = activeGalleryCount
        if active == 0 {
            return String(localized: "Tap a circle to activate galleries for swiping")
        }
        if !subscriptions.isPro && active >= maxSidebarGalleries {
            return String(localized: "\(active) active · Upgrade to select more")
        }
        return String(localized: "\(active) of \(galleries.count) active for swiping")
    }
}
