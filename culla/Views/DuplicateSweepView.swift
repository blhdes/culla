import SwiftUI
import SwiftData
import PhotosUI

struct DuplicateSweepView: View {
    var timeWindow: TimeInterval = 3600
    var onClose: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.appAccent) private var accent
    @State private var viewModel: DuplicateSweepViewModel?
    @State private var showPicker = true
    @State private var deleteMessage: DeleteFeedback?
    @State private var hasUndeletablePhotos = false
    @State private var keptID: String?
    /// "Delete N" is waiting for iOS, so a second tap must not ask again.
    @State private var isDeleting = false
    @State private var previewIdentifier: String?
    @Namespace private var heroNamespace

    private let photoService = PhotoLibraryService.shared

    var body: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea()

            if let viewModel {
                switch viewModel.phase {
                case .idle:
                    // Picker is presented as a sheet
                    Color.clear
                case .scanning, .comparing:
                    // One view for both, so the photo you picked doesn't load twice.
                    comparingView(viewModel: viewModel)
                case .done:
                    doneView(viewModel: viewModel)
                }
            } else {
                Color.clear
            }
        }
        .overlay(alignment: .topLeading) {
            Button {
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.body)
                    .padding(10)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Close")
            .padding(.leading, 16)
            .padding(.top, 8)
        }
        .deleteFeedback($deleteMessage)
        .undeletablePhotosAlert(isPresented: $hasUndeletablePhotos)
        .onAppear {
            if viewModel == nil {
                viewModel = DuplicateSweepViewModel(modelContext: modelContext)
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
        .sheet(isPresented: $showPicker, onDismiss: {
            // If user cancelled the picker without selecting, go back
            if viewModel?.phase == .idle {
                onClose()
            }
        }) {
            PhotoPickerView { identifier in
                showPicker = false
                guard let viewModel else { return }
                Task {
                    await viewModel.startSearch(for: identifier, timeWindow: timeWindow)
                }
            }
        }
    }

    // MARK: - Comparing

    /// While it's still looking, your photo waits beside the empty place of the other one.
    private func comparingView(viewModel: DuplicateSweepViewModel) -> some View {
        let isScanning = viewModel.phase == .scanning

        return VStack(spacing: 0) {
            // Counter
            if isScanning || viewModel.totalDuplicatesFound > 0 {
                counter(viewModel: viewModel, isScanning: isScanning)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.top, 48)
            }

            Spacer()

            // Side by side: HStack for portrait, VStack for landscape
            let layout = viewModel.isLandscape
                ? AnyLayout(VStackLayout(spacing: 2))
                : AnyLayout(HStackLayout(spacing: 2))

            layout {
                // Reference (left / top)
                if let refID = viewModel.referenceIdentifier {
                    comparisonCard(
                        identifier: refID,
                        label: "Original",
                        isKept: keptID == refID,
                        action: {
                            guard keptID == nil, !isScanning else { return }
                            keptID = refID
                            Haptics.keepPhoto()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                                viewModel.keepReference()
                                keptID = nil
                            }
                        },
                        onPreview: { previewIdentifier = refID }
                    )
                    .id(refID)
                }

                // Duplicate (right / bottom)
                if isScanning {
                    duplicateSkeleton(aspectRatio: viewModel.referenceAspectRatio)
                } else if let dupID = viewModel.currentDuplicateIdentifier {
                    comparisonCard(
                        identifier: dupID,
                        label: "Duplicate",
                        isKept: keptID == dupID,
                        action: {
                            guard keptID == nil else { return }
                            keptID = dupID
                            Haptics.keepPhoto()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                                viewModel.keepDuplicate()
                                keptID = nil
                            }
                        },
                        onPreview: { previewIdentifier = dupID }
                    )
                    .id(dupID)
                }
            }
            .animation(.easeInOut(duration: 0.35), value: viewModel.isLandscape)

            Spacer()

            // Bottom controls
            VStack(spacing: 12) {
                Button {
                    // A kept photo is still animating: its choice would land on the next pair.
                    guard keptID == nil else { return }
                    viewModel.skip()
                } label: {
                    Text("Skip")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Button {
                    guard keptID == nil else { return }
                    withAnimation(.easeInOut(duration: 0.3)) {
                        viewModel.undo()
                    }
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                .opacity(viewModel.lastAction != nil ? 1 : 0)
                .disabled(viewModel.lastAction == nil)
            }
            .padding(.bottom, 32)
            .opacity(isScanning ? 0 : 1)
            .disabled(isScanning)
            .accessibilityHidden(isScanning)
        }
        .animation(.easeOut(duration: 0.3), value: isScanning)
        // The photos change by themselves, so say where we are.
        .onChange(of: viewModel.currentIndex) { _, index in
            guard viewModel.phase == .comparing else { return }
            VoiceOver.announce(String(localized: "\(index) of \(viewModel.totalDuplicatesFound) duplicates"))
        }
    }

    private func counter(viewModel: DuplicateSweepViewModel, isScanning: Bool) -> Text {
        isScanning
            ? Text("Finding duplicates...")
            : Text("\(viewModel.currentIndex) of \(viewModel.totalDuplicatesFound) duplicates")
    }

    /// The place of the photo it's looking for, as big as `comparisonCard`.
    private func duplicateSkeleton(aspectRatio: CGFloat) -> some View {
        VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 12)
                .fill(Skeleton.fill)
                .aspectRatio(aspectRatio, contentMode: .fit)
            VStack(spacing: 2) {
                SkeletonLine(width: 50, font: .caption2)
                SkeletonLine(width: 40, font: .caption2)
            }
        }
        .padding(.horizontal, 4)
        .skeleton()
        // The line above already says it's looking.
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func comparisonCard(
        identifier: String,
        label: LocalizedStringKey,
        isKept: Bool,
        action: @escaping () -> Void,
        onPreview: @escaping () -> Void
    ) -> some View {
        let isDismissed = keptID != nil && !isKept

        VStack(spacing: 6) {
            DuplicatePhotoView(
                assetIdentifier: identifier,
                photoService: photoService
            )
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                if isKept {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(.white, accent)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                } else if isDismissed {
                    // The other one steps back.
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.background.opacity(0.6))
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: isKept)
            .animation(.easeInOut(duration: 0.2), value: isDismissed)
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .matchedTransitionSource(id: identifier, in: heroNamespace)
            .onTapGesture { action() }
            .onLongPressGesture(minimumDuration: 0.4) { onPreview() }

            VStack(spacing: 2) {
                Text(label)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if let date = photoService.fetchCreationDate(for: identifier) {
                    Text(date, format: .dateTime.hour().minute().second())
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.horizontal, 4)
        // Reads "Original, 18:04:12".
        .voiceOverButton(isSelected: isKept, action: action)
        .accessibilityHint("Keeps this photo and marks the other one for deletion")
        .accessibilityAction(named: "View full screen", onPreview)
    }

    // MARK: - Done

    @ViewBuilder
    private func doneView(viewModel: DuplicateSweepViewModel) -> some View {
        VStack(spacing: 20) {
            Spacer()

            if viewModel.totalDuplicatesFound == 0 {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 48))
                    .foregroundStyle(.secondary)
                Text("No duplicates found")
                    .font(.title3)
                    .fontWeight(.semibold)
                Text("Try picking a different photo.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Image(systemName: "square.on.square")
                    .font(.system(size: 48))
                    .foregroundStyle(.secondary)
                Text("Sweep complete")
                    .font(.title3)
                    .fontWeight(.semibold)
                Text("\(viewModel.totalDuplicatesFound) duplicates found — \(viewModel.markedForDeletion) marked for deletion")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()

            VStack(spacing: 12) {
                if viewModel.markedForDeletion > 0 {
                    Button {
                        guard !isDeleting else { return }
                        isDeleting = true
                        Task {
                            defer { isDeleting = false }
                            let result = await viewModel.batchDelete()
                            hasUndeletablePhotos = !result.refused.isEmpty
                            // The .deleteFeedback modifier hides this again by itself.
                            deleteMessage = DeleteFeedback(recording: result.deletedCount, in: modelContext)
                        }
                    } label: {
                        Text("Delete \(viewModel.markedForDeletion)")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .controlSize(.large)
                    .disabled(isDeleting)
                    .padding(.horizontal, 40)
                }

                Button {
                    viewModel.phase = .idle
                    showPicker = true
                } label: {
                    Text("Pick Another Photo")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .padding(.horizontal, 40)

                Button("Done") {
                    onClose()
                }
                .font(.subheadline)
            }
            .padding(.bottom, 40)
        }
    }
}

// MARK: - Photo Picker (PHPicker wrapper)

private struct PhotoPickerView: UIViewControllerRepresentable {
    let onSelect: (String) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.selectionLimit = 1
        config.filter = .images
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelect: onSelect)
    }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onSelect: (String) -> Void

        init(onSelect: @escaping (String) -> Void) {
            self.onSelect = onSelect
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let result = results.first,
                  let identifier = result.assetIdentifier else { return }
            onSelect(identifier)
        }
    }
}

// MARK: - Duplicate Photo View (simple image loader)

private struct DuplicatePhotoView: View {
    let assetIdentifier: String
    let photoService: PhotoLibraryService

    @State private var loader: PhotoImageLoader

    init(assetIdentifier: String, photoService: PhotoLibraryService) {
        self.assetIdentifier = assetIdentifier
        self.photoService = photoService
        let screenSize = UIScreen.main.bounds.size
        self._loader = State(initialValue: PhotoImageLoader(
            service: photoService,
            assetIdentifier: assetIdentifier,
            targetSize: CGSize(width: screenSize.width, height: screenSize.height)
        ))
    }

    var body: some View {
        Group {
            if let image = loader.image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .transition(.opacity)
            } else {
                Color.clear
            }
        }
        // The card around it has the label.
        .accessibilityHidden(true)
        .animation(.easeOut(duration: 0.35), value: loader.image != nil)
        .task { await loader.load() }
    }
}
