import SwiftUI
import SwiftData

struct GalleryDetailView: View {
    @Bindable var gallery: Gallery
    var viewModel: GalleryViewModel?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    private let photoService = PhotoLibraryService.shared

    @AppStorage("sidebarTintMode") private var sidebarTintMode = "gallery"

    @State private var allIdentifiers: [String] = []
    @State private var hasSynced = false
    @State private var showColorPicker = false
    @State private var showDeleteConfirmation = false
    @State private var previewIdentifier: String?
    @Namespace private var heroNamespace

    private let columns = PhotoThumbnailView.gridColumns

    var body: some View {
        Group {
            if !hasSynced {
                PhotoGridSkeleton().skeleton()
            } else {
                VStack(spacing: 0) {
                    VStack(spacing: 8) {
                        if sidebarTintMode == "accent" {
                            // Accent sidebar mode switches per-gallery colours
                            // off — there's nothing to customise, so the header
                            // collapses to a plain, non-interactive photo count.
                            HStack(spacing: 10) {
                                photoCountLabel
                                Spacer()
                            }
                        } else {
                            colorPickerSection
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(Color(.systemBackground))

                    if allIdentifiers.isEmpty {
                        ContentUnavailableView(
                            "No Photos Yet",
                            systemImage: "photo",
                            description: Text("Swipe photos into this gallery to see them here.")
                        )
                    } else {
                        ScrollView {
                            LazyVGrid(columns: columns, spacing: 1.5) {
                                ForEach(allIdentifiers, id: \.self) { identifier in
                                    PhotoThumbnailView(
                                        assetIdentifier: identifier,
                                        photoService: photoService
                                    )
                                    .matchedTransitionSource(id: identifier, in: heroNamespace)
                                    .onLongPressGesture {
                                        previewIdentifier = identifier
                                    }
                                    .voiceOverButton { previewIdentifier = identifier }
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(gallery.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            #if DEBUG
            // Part S0 spike: share this gallery as an iCloud Shared Album.
            ToolbarItem(placement: .topBarTrailing) {
                if #available(iOS 27, *) {
                    SharedAlbumSpikeMenu(galleryName: gallery.name, identifiers: allIdentifiers)
                }
            }
            #endif
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    showDeleteConfirmation = true
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel("Delete gallery")
                // On the button, not the screen, so the question opens beside it.
                .deleteGalleryConfirmation(
                    name: gallery.name,
                    isPresented: $showDeleteConfirmation,
                    onDeleteWithPhotos: {
                        // Leave only once iOS confirms; after "Don't Allow"
                        // the gallery is untouched, so stay on it.
                        if await viewModel?.deleteGalleryAndPhotos(gallery) == true {
                            dismiss()
                        }
                    },
                    onDeleteKeepPhotos: {
                        viewModel?.deleteGallery(gallery)
                        dismiss()
                    },
                    onUnlink: {
                        viewModel?.unlinkGallery(gallery)
                        dismiss()
                    }
                )
            }
        }
        .fullScreenCover(item: Binding(
            get: { previewIdentifier.map { PhotoPreviewItem(id: $0) } },
            set: { previewIdentifier = $0?.id }
        )) { item in
            PhotoPreviewOverlay(
                identifier: item.id,
                photoService: photoService,
                onDismiss: { previewIdentifier = nil }
            )
            .navigationTransition(.zoom(sourceID: item.id, in: heroNamespace))
        }
        .task {
            await syncAndLoad()
            await hideMissing()
        }
        .task(id: photoService.libraryChangeCount) { await hideMissing() }
    }

    // MARK: - Header

    /// Photo count shown in the gallery header. Shared by both sidebar-tint
    /// modes so the label can't drift between them.
    private var photoCountLabel: some View {
        Text("\(allIdentifiers.count) photos")
            .font(.system(.subheadline, design: .rounded).weight(.medium))
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }

    /// "Per gallery" mode header: a tappable row that discloses the neon swatch
    /// grid + custom ColorPicker for this gallery's colour.
    @ViewBuilder
    private var colorPickerSection: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                showColorPicker.toggle()
            }
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(gallery.color)
                    .frame(width: 18, height: 18)
                    .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 1))

                photoCountLabel

                Spacer()

                Image(systemName: showColorPicker ? "chevron.up" : "paintpalette.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Changes the gallery's color")

        if showColorPicker {
            VStack(spacing: 12) {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible()), count: 9),
                    spacing: 10
                ) {
                    ForEach(Array(Color.neonHexes.enumerated()), id: \.offset) { index, hex in
                        Button {
                            gallery.colorHex = hex
                            modelContext.saveOrLog("the gallery's color")
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showColorPicker = false
                            }
                        } label: {
                            Circle()
                                .fill(Color.adaptiveNeon(hex: hex))
                                .frame(width: 26, height: 26)
                                .overlay {
                                    Circle()
                                        .stroke(.primary, lineWidth: gallery.colorHex == hex ? 2 : 0)
                                        .padding(-3)
                                }
                        }
                        .accessibilityLabel("Color \(index + 1)")
                        .accessibilityAddTraits(gallery.colorHex == hex ? .isSelected : [])
                    }
                }

                ColorPicker(
                    "Custom color",
                    selection: Binding(
                        get: { gallery.color },
                        set: { newColor in
                            gallery.colorHex = newColor.hexString
                            modelContext.saveOrLog("the gallery's color")
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showColorPicker = false
                            }
                        }
                    ),
                    supportsOpacity: false
                )
                .font(.subheadline)
            }
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    // MARK: - Sync

    /// Syncs missing photos from the linked iPhone album into SortedPhoto records,
    /// then builds the full identifier list.
    private func syncAndLoad() async {
        // If gallery is linked to a real album, sync any photos not yet tracked
        if let albumID = gallery.albumIdentifier {
            // Off the main thread: a big album takes a moment to read.
            let service = photoService
            let albumIdentifiers = await Task.detached(priority: .userInitiated) {
                service.fetchAssetIdentifiers(from: .distantPast, excluding: [], inAlbum: albumID)
            }.value
            // The screen was closed or the gallery deleted meanwhile.
            guard !Task.isCancelled, gallery.modelContext != nil else { return }

            let existingIDs = Set(gallery.sortedPhotos.map(\.assetIdentifier))
            let newIDs = albumIdentifiers.filter { !existingIDs.contains($0) }
            if !newIDs.isEmpty {
                gallery.addImported(newIDs, in: modelContext)
                modelContext.saveOrLog("the photos found in the gallery's album")
            }
        }

        // Build the display list from SortedPhoto records. One photo can have
        // two records here (imported with its album, then swiped into the same
        // gallery by hand) — show it once, since the grid needs unique IDs.
        var seen = Set<String>()
        allIdentifiers = gallery.sortedPhotos
            .sorted { $0.sortedAt < $1.sortedAt }
            .map(\.assetIdentifier)
            .filter { seen.insert($0).inserted }

        hasSynced = true
    }

    /// Photos deleted in the Photos app while the gallery is open leave it at once.
    private func hideMissing() async {
        let shown = Set(allIdentifiers)
        let missing = await Task.detached(priority: .userInitiated) {
            PhotoLibraryService.missingIdentifiers(among: shown)
        }.value
        guard !missing.isEmpty else { return }
        allIdentifiers.removeAll { missing.contains($0) }
    }
}

// MARK: - Thumbnail View

/// Square thumbnail that clips to 1:1 with correct hit targets.
struct PhotoThumbnailView: View {
    let assetIdentifier: String
    let photoService: PhotoLibraryService
    let targetSize: CGSize

    @State private var loader: PhotoImageLoader
    @State private var videoDuration: TimeInterval?
    @State private var creationDate: Date?

    /// Standard thumbnail size for a 3-column grid.
    static let gridSize: CGSize = {
        let side = (UIScreen.main.bounds.width / 3) * UIScreen.main.scale
        return CGSize(width: side, height: side)
    }()

    /// Standard 3-column grid layout.
    static let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 1.5), count: 3)

    init(assetIdentifier: String, photoService: PhotoLibraryService, targetSize: CGSize = PhotoThumbnailView.gridSize) {
        self.assetIdentifier = assetIdentifier
        self.photoService = photoService
        self.targetSize = targetSize
        self._loader = State(initialValue: PhotoImageLoader(
            service: photoService,
            assetIdentifier: assetIdentifier,
            targetSize: targetSize,
            showsPreview: true
        ))
    }

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Group {
                    if let image = loader.image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else if loader.loadAttempted && !loader.isLoading {
                        // Load finished but returned nil — asset deleted or unavailable.
                        Rectangle()
                            .fill(Color(.systemGray5))
                            .overlay {
                                Image(systemName: "photo")
                                    .foregroundStyle(.tertiary)
                            }
                    } else {
                        Rectangle()
                            .fill(Color(.systemGray5))
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if let videoDuration {
                    VideoDurationBadge(duration: videoDuration)
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(VoiceOver.describe(date: creationDate, videoDuration: videoDuration))
            .task {
                if let info = photoService.assetInfo(for: assetIdentifier) {
                    creationDate = info.creationDate
                    if info.isVideo { videoDuration = info.duration }
                }
                await loader.load()
            }
    }
}
