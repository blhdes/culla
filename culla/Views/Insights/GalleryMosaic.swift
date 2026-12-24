import SwiftUI

/// The galleries with their covers: the more photos, the bigger.
struct GalleryMosaic: View {
    struct Tile: Identifiable {
        let id: UUID
        let name: String
        let count: Int
        let cover: InsightsSnapshot.GalleryShare
    }

    let tiles: [Tile]
    @Binding var picked: Int?

    /// Past five, the last tile holds all the others.
    static func tiles(for galleries: [InsightsSnapshot.GalleryShare]) -> [Tile] {
        let isLong = galleries.count > 5
        var tiles = galleries.prefix(isLong ? 4 : 5).map { Tile(id: $0.id, name: $0.name, count: $0.count, cover: $0) }
        if isLong {
            let others = galleries.dropFirst(4)
            tiles.append(Tile(
                id: others[4].id,
                name: String(localized: "insights.more", defaultValue: "\(others.count) more"),
                count: others.reduce(0) { $0 + $1.count },
                cover: others[4]
            ))
        }
        return tiles
    }

    private let spacing: CGFloat = 4

    var body: some View {
        VStack(spacing: spacing) {
            ForEach(rows, id: \.lowerBound) { row in
                GeometryReader { geo in
                    HStack(spacing: spacing) {
                        ForEach(row, id: \.self) { index in
                            tile(index, width: width(of: index, in: row, of: geo.size.width), height: geo.size.height)
                        }
                    }
                }
                .frame(height: row.lowerBound == 0 ? 176 : 104)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .animation(.snappy(duration: 0.2), value: picked)
    }

    private var rows: [Range<Int>] {
        switch tiles.count {
        case 0: return []
        case 1, 2: return [0..<tiles.count]
        case 3: return [0..<1, 1..<3]
        default: return [0..<2, 2..<tiles.count]
        }
    }

    private func width(of index: Int, in row: Range<Int>, of width: CGFloat) -> CGFloat {
        let most = Double(row.map { tiles[$0].count }.max() ?? 1)
        // A tiny gallery still needs room for its name.
        let weight = { (index: Int) in max(Double(tiles[index].count), most * 0.7) }
        let whole = row.reduce(0) { $0 + weight($1) }
        return max(0, (width - spacing * CGFloat(row.count - 1)) * weight(index) / whole)
    }

    private func tile(_ index: Int, width: CGFloat, height: CGFloat) -> some View {
        let tile = tiles[index]
        return Button {
            Haptics.monthTick()
            picked = picked == index ? nil : index
        } label: {
            Color.clear
                .overlay {
                    GalleryCoverView(
                        albumIdentifier: tile.cover.albumIdentifier,
                        iconName: tile.cover.iconName,
                        tint: Color.adaptiveNeon(hex: tile.cover.colorHex),
                        size: max(width, height),
                        cornerRadius: 0
                    )
                }
                .overlay {
                    LinearGradient(
                        stops: [.init(color: .clear, location: 0.35), .init(color: .black.opacity(0.66), location: 1)],
                        startPoint: .top, endPoint: .bottom
                    )
                }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: tile.name)
                            .fontWeight(.semibold)
                        Text(tile.count, format: .number)
                            .foregroundStyle(.white.opacity(0.86))
                            .monospacedDigit()
                    }
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 9)
                    // The covers don't grow, so neither can what's written on them.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                // As one picture: the cover has its folder icon behind the photo.
                .compositingGroup()
                .opacity(picked == nil || picked == index ? 1 : 0.4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: tile.name))
        .accessibilityValue(Text("\(tile.count) photos"))
        .accessibilityAddTraits(.isButton)
    }
}
