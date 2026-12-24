import SwiftUI

/// The home "filter by album" row. Tapping it opens the album picker; the
/// clear button inside it goes back to all photos.
struct HomeAlbumFilterButton: View {
    let selectedAlbum: PhoneAlbum?
    let onTap: () -> Void
    let onClear: () -> Void

    var body: some View {
        Button {
            onTap()
        } label: {
            HStack {
                if selectedAlbum?.isClutter == true {
                    Image(systemName: "sparkles")
                } else {
                    Image(systemName: "rectangle.stack")
                }
                if let selectedAlbum {
                    Text(selectedAlbum.name)
                    Spacer()
                    Button {
                        onClear()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("All Photos")
                    .accessibilityIdentifier("home.albumClear")
                } else {
                    // With large text there may only be room for the first one.
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text("All Photos")
                            Spacer()
                            Text("Filter by album")
                                .foregroundStyle(.secondary)
                        }
                        Text("All Photos")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .modifier(GlassOrQuaternaryRounded())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.albumFilter")
        // VoiceOver reads the row as one button and can't reach the ✕ inside it.
        .accessibilityActions {
            if selectedAlbum != nil {
                Button("All Photos", action: onClear)
            }
        }
        .padding(.horizontal)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

private struct GlassOrQuaternaryRounded: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.glassEffect(in: RoundedRectangle(cornerRadius: 10))
        } else {
            content.background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
        }
    }
}
