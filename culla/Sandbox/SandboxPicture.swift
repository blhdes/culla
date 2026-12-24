#if CULLA_SANDBOX
import UIKit

/// Draws the pretend photos. The same photo always comes out the same, so
/// Apple's real analysis (duplicates, clutter) works on them as on a real one.
nonisolated enum SandboxPicture {

    /// What the photo shows. The last four are clutter, checked on the Mac with
    /// Apple's own analysis: a receipt (`document`), a lens with a fingerprint
    /// (`smudged`) and the floor, taken by accident (`accident`, low quality).
    enum Look: String { case scenery, plate, screenshot, document, smudged, accident }

    /// Landscapes with a pale sky that Vision takes for a dirty lens.
    private static let hazy: Set<Int> = [
        10, 15, 22, 25, 30, 39, 40, 45, 49, 52, 54, 55, 67, 70, 72, 75, 76, 82, 84, 85, 97, 100, 105, 112, 115,
        120, 121, 127, 130, 132, 135, 136, 142, 144, 145,
    ]
    /// The landscapes that get no clutter chip, in a fixed order.
    static let clearScenes = (0..<150).filter { !hazy.contains($0) }

    /// `scene` picks the landscape. Photos with the same scene and another
    /// `shot` are the same place, taken a moment later.
    static func image(look: Look, scene: Int, shot: Int, size full: CGSize, fitting target: CGSize) -> UIImage {
        let scale = target.width <= 0 ? 0.25 : min(1, max(target.width / full.width, target.height / full.height))
        let size = CGSize(width: max(1, (full.width * scale).rounded()), height: max(1, (full.height * scale).rounded()))

        if look == .smudged {
            // A tiny, dark version blown up: no detail left.
            let small = draw(CGSize(width: 9, height: 9 * size.height / size.width)) { landscape(scene, shot, in: $0, on: $1) }
            return draw(size) { size, context in
                context.interpolationQuality = .high
                small.draw(in: CGRect(origin: .zero, size: size))
                UIColor.black.withAlphaComponent(0.62).setFill()
                context.fill(CGRect(origin: .zero, size: size))
            }
        }
        return draw(size) { size, context in
            switch look {
            case .scenery, .smudged: landscape(scene, shot, in: size, on: context)
            case .plate: plate(scene, in: size, on: context)
            case .screenshot: screenshot(scene, in: size, on: context)
            case .document: receipt(scene, in: size, on: context)
            case .accident: floor(scene, in: size, on: context)
            }
        }
    }

    private static func draw(_ size: CGSize, _ body: (CGSize, CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { body(size, $0.cgContext) }
    }

    // MARK: - Landscapes

    /// Numbers that look random but are always the same for one scene.
    private struct Dice {
        var state: UInt64
        init(_ seed: Int) { state = UInt64(truncatingIfNeeded: seed &* 2_654_435_761 &+ 97) }
        mutating func roll(_ range: ClosedRange<CGFloat>) -> CGFloat {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return range.lowerBound + CGFloat((state >> 33) % 10_000) / 9_999 * (range.upperBound - range.lowerBound)
        }
    }

    private static func color(_ hue: CGFloat, _ saturation: CGFloat, _ brightness: CGFloat, _ alpha: CGFloat = 1) -> UIColor {
        UIColor(hue: hue.truncatingRemainder(dividingBy: 1), saturation: saturation, brightness: brightness, alpha: alpha)
    }

    private static func gradient(_ colors: [UIColor], in rect: CGRect, on context: CGContext) {
        guard let gradient = CGGradient(colorsSpace: nil, colors: colors.map(\.cgColor) as CFArray, locations: nil) else { return }
        context.saveGState()
        context.clip(to: rect)
        context.drawLinearGradient(gradient, start: rect.origin, end: CGPoint(x: rect.minX, y: rect.maxY), options: [])
        context.restoreGState()
    }

    /// Sky, sun, clouds, three rows of hills and, in front, trees, houses or the sea.
    private static func landscape(_ scene: Int, _ shot: Int, in size: CGSize, on context: CGContext) {
        var dice = Dice(scene)
        let width = size.width, height = size.height
        // A later shot of the same place: the camera moved a little.
        context.saveGState()
        context.translateBy(x: CGFloat(shot) * width * 0.012, y: -CGFloat(shot) * height * 0.006)
        let frame = CGRect(x: -width * 0.1, y: -height * 0.1, width: width * 1.2, height: height * 1.2)

        let moods: [(sky: [UIColor], hills: CGFloat, light: CGFloat)] = [
            ([color(0.58, 0.75, 0.75), color(0.55, 0.35, 0.95), color(0.12, 0.15, 1)], 0.33, 0.62),   // a clear day
            ([color(0.72, 0.55, 0.45), color(0.95, 0.55, 0.85), color(0.09, 0.65, 1)], 0.78, 0.38),   // sunset
            ([color(0.62, 0.35, 0.85), color(0.6, 0.12, 0.97), color(0.58, 0.05, 1)], 0.56, 0.72),    // snow
            ([color(0.62, 0.8, 0.28), color(0.66, 0.6, 0.45), color(0.8, 0.35, 0.65)], 0.65, 0.24),   // dusk
            ([color(0.5, 0.45, 0.85), color(0.47, 0.25, 0.95), color(0.14, 0.3, 1)], 0.08, 0.6),      // desert
        ]
        let mood = moods[abs(scene) % moods.count]
        gradient(mood.sky, in: frame, on: context)

        let horizon = height * dice.roll(0.42...0.6)
        let sun = CGPoint(x: width * dice.roll(0.15...0.85), y: horizon * dice.roll(0.25...0.8))
        let radius = min(width, height) * dice.roll(0.04...0.09)
        // No glow around it: Vision takes that for a smudge on the lens.
        color(0.13, 0.25, 1).setFill()
        context.fillEllipse(in: CGRect(x: sun.x - radius, y: sun.y - radius, width: radius * 2, height: radius * 2))
        for _ in 0..<Int(dice.roll(2...6)) {
            let center = CGPoint(x: width * dice.roll(0...1), y: horizon * dice.roll(0.1...0.7))
            for _ in 0..<7 {
                let puff = width * dice.roll(0.04...0.11)
                UIColor.white.withAlphaComponent(dice.roll(0.1...0.3)).setFill()
                context.fillEllipse(in: CGRect(x: center.x + width * dice.roll(-0.14...0.14), y: center.y + puff * dice.roll(-0.3...0.3), width: puff * 2, height: puff * 0.9))
            }
        }

        // Hills, from far (pale) to near (dark), each with its own shape and grain.
        for row in 0..<3 {
            let depth = CGFloat(row) / 2
            let base = horizon + height * (0.02 + 0.13 * depth)
            let swell = height * dice.roll(0.03...0.12) * (1.2 - depth * 0.5)
            let waves = (dice.roll(1.2...2.6), dice.roll(3...6), dice.roll(9...17), dice.roll(0...6))
            let path = CGMutablePath()
            path.move(to: CGPoint(x: frame.minX, y: frame.maxY))
            for step in 0...120 {
                let x = CGFloat(step) / 120
                let shape = sin(x * waves.0 * .pi + waves.3) + 0.45 * sin(x * waves.1 * .pi + waves.3 * 2) + 0.12 * sin(x * waves.2 * .pi)
                path.addLine(to: CGPoint(x: frame.minX + x * frame.width, y: base - swell * shape))
            }
            path.addLine(to: CGPoint(x: frame.maxX, y: frame.maxY))
            path.closeSubpath()
            context.saveGState()
            context.addPath(path)
            context.clip()
            let hue = mood.hills + dice.roll(-0.04...0.04)
            gradient([color(hue, 0.25 + 0.3 * depth, mood.light * (1.15 - 0.35 * depth)),
                      color(hue + 0.02, 0.4 + 0.3 * depth, mood.light * (0.6 - 0.2 * depth))],
                     in: CGRect(x: frame.minX, y: base - swell * 1.6, width: frame.width, height: frame.maxY - base + swell * 1.6), on: context)
            for _ in 0..<260 {
                let speck = width * dice.roll(0.002...0.012)
                color(hue, 0.4, dice.roll(0...1), 0.10).setFill()
                context.fillEllipse(in: CGRect(x: frame.minX + frame.width * dice.roll(0...1), y: base + (frame.maxY - base) * dice.roll(-0.2...1), width: speck * 2.4, height: speck))
            }
            context.restoreGState()
        }
        foreground(abs(scene) % 3, mood.hills, mood.light, &dice, size, on: context)
        context.restoreGState()
    }

    private static func foreground(_ kind: Int, _ hue: CGFloat, _ light: CGFloat, _ dice: inout Dice, _ size: CGSize, on context: CGContext) {
        let width = size.width, height = size.height
        switch kind {
        case 0:   // Pines
            for _ in 0..<Int(dice.roll(7...16)) {
                let tall = height * dice.roll(0.1...0.28), foot = CGPoint(x: width * dice.roll(-0.05...1.05), y: height * dice.roll(0.78...1.02))
                for layer in 0..<4 {
                    let wide = tall * (0.34 - 0.06 * CGFloat(layer)), top = foot.y - tall * (0.35 + 0.2 * CGFloat(layer))
                    color(0.38, 0.55, light * dice.roll(0.3...0.55)).setFill()
                    context.move(to: CGPoint(x: foot.x - wide / 2, y: top + tall * 0.32))
                    context.addLine(to: CGPoint(x: foot.x + wide / 2, y: top + tall * 0.32))
                    context.addLine(to: CGPoint(x: foot.x, y: top))
                    context.fillPath()
                }
            }
        case 1:   // The sea, with its glints
            let shore = height * dice.roll(0.7...0.8)
            gradient([color(0.54, 0.5, light + 0.2), color(0.6, 0.75, light * 0.55)],
                     in: CGRect(x: -width * 0.1, y: shore, width: width * 1.2, height: height * 0.45), on: context)
            for _ in 0..<170 {
                let y = shore + (height * 1.05 - shore) * dice.roll(0...1)
                UIColor.white.withAlphaComponent(dice.roll(0.05...0.4)).setFill()
                context.fill(CGRect(x: width * dice.roll(-0.05...1), y: y, width: width * dice.roll(0.01...0.08), height: max(1, height * 0.0016)))
            }
        default:  // A village
            for _ in 0..<Int(dice.roll(5...11)) {
                let wide = width * dice.roll(0.08...0.17), tall = wide * dice.roll(0.7...1.5)
                let box = CGRect(x: width * dice.roll(-0.02...0.95), y: height * dice.roll(0.74...0.94) - tall, width: wide, height: tall)
                color(0.09, dice.roll(0.08...0.35), min(1, light + dice.roll(0.15...0.4))).setFill()
                context.fill(box)
                color(0.03, 0.6, light * 0.9).setFill()
                context.move(to: CGPoint(x: box.minX - wide * 0.08, y: box.minY))
                context.addLine(to: CGPoint(x: box.maxX + wide * 0.08, y: box.minY))
                context.addLine(to: CGPoint(x: box.midX, y: box.minY - tall * 0.4))
                context.fillPath()
                for window in 0..<4 {
                    color(0.14, 0.5, dice.roll(0.3...1)).setFill()
                    context.fill(CGRect(x: box.minX + wide * (window % 2 == 0 ? 0.18 : 0.58), y: box.minY + tall * (window < 2 ? 0.2 : 0.58), width: wide * 0.22, height: tall * 0.18))
                }
            }
        }
    }

    /// Fruit on a plate, from above.
    private static func plate(_ scene: Int, in size: CGSize, on context: CGContext) {
        var dice = Dice(scene)
        let cloth = dice.roll(0...1), stripe = size.width / 14
        color(cloth, 0.12, 0.95).setFill()
        context.fill(CGRect(origin: .zero, size: size))
        for column in stride(from: 0, to: 14, by: 2) {
            color(cloth, 0.55, 0.8).setFill()
            context.fill(CGRect(x: CGFloat(column) * stripe, y: 0, width: stripe, height: size.height))
        }
        let radius = min(size.width, size.height) * 0.42, center = CGPoint(x: size.width / 2, y: size.height / 2)
        for (share, white) in [(1.0, 0.85), (0.96, 1.0), (0.72, 0.93)] as [(CGFloat, CGFloat)] {
            UIColor(white: white, alpha: 1).setFill()
            context.fillEllipse(in: CGRect(x: center.x - radius * share, y: center.y - radius * share, width: radius * share * 2, height: radius * share * 2))
        }
        for piece in 0..<9 {
            let angle = CGFloat(piece) * 0.7, away = radius * dice.roll(0.1...0.45), side = radius * dice.roll(0.2...0.32)
            let spot = CGRect(x: center.x + cos(angle) * away - side / 2, y: center.y + sin(angle) * away - side / 2, width: side, height: side)
            let hue = [0.0, 0.09, 0.27, 0.15][piece % 4]
            color(hue, 0.85, 0.65).setFill()
            context.fillEllipse(in: spot)
            color(hue, 0.7, 0.95).setFill()
            context.fillEllipse(in: spot.insetBy(dx: side * 0.12, dy: side * 0.12))
            UIColor.white.withAlphaComponent(0.7).setFill()
            context.fillEllipse(in: CGRect(x: spot.minX + side * 0.28, y: spot.minY + side * 0.22, width: side * 0.16, height: side * 0.12))
        }
    }

    // MARK: - Clutter

    /// A carpet: nothing to see.
    private static func floor(_ scene: Int, in size: CGSize, on context: CGContext) {
        var dice = Dice(scene)
        color(0.48, 0.25, 0.55).setFill()
        context.fill(CGRect(origin: .zero, size: size))
        let grain = size.width / 96
        for _ in 0..<11_000 {
            UIColor(white: dice.roll(0...1), alpha: 0.5).setFill()
            context.fillEllipse(in: CGRect(x: size.width * dice.roll(0...1), y: size.height * dice.roll(0...1),
                                           width: grain * dice.roll(0.6...1.8), height: grain * dice.roll(0.6...1.4)))
        }
    }

    /// A till receipt on a table.
    private static func receipt(_ scene: Int, in size: CGSize, on context: CGContext) {
        var dice = Dice(scene)
        gradient([color(0.08, 0.5, 0.45), color(0.07, 0.6, 0.3)], in: CGRect(origin: .zero, size: size), on: context)
        let paper = CGRect(origin: .zero, size: size).insetBy(dx: size.width * 0.14, dy: size.height * 0.08)
        UIColor(white: 0.97, alpha: 1).setFill()
        context.fill(paper)
        let line = paper.height / 26
        func write(_ text: String, _ row: Int, right: Bool = false, bold: Bool = false) {
            let font = bold ? UIFont.monospacedSystemFont(ofSize: line * 0.72, weight: .bold) : UIFont.monospacedSystemFont(ofSize: line * 0.6, weight: .regular)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor(white: 0.12, alpha: 1)]
            let wide = (text as NSString).size(withAttributes: attributes).width
            let x = right ? paper.maxX - wide - line : paper.minX + line
            (text as NSString).draw(at: CGPoint(x: x, y: paper.minY + line * CGFloat(row)), withAttributes: attributes)
        }
        write("FERRETERÍA DE PRUEBA", 1, bold: true)
        write("Ticket \(1_000 + scene)", 3)
        let goods = ["Tornillos", "Cinta", "Pintura", "Bombilla", "Cable", "Llave", "Pilas", "Enchufe", "Brocha", "Clavos", "Cola", "Lija"]
        for (row, item) in goods.enumerated() {
            write(item, 5 + row)
            write(String(format: "%.2f", dice.roll(1...40)), 5 + row, right: true)
        }
        write("TOTAL", 19, bold: true)
        write(String(format: "%.2f", dice.roll(60...200)), 19, right: true, bold: true)
        write("Gracias por su visita", 22)
    }

    /// A chat on a phone.
    private static func screenshot(_ scene: Int, in size: CGSize, on context: CGContext) {
        var dice = Dice(scene)
        UIColor.white.setFill()
        context.fill(CGRect(origin: .zero, size: size))
        let line = size.height / 30
        ("Captura \(scene)" as NSString).draw(at: CGPoint(x: line, y: line * 1.5), withAttributes: [.font: UIFont.boldSystemFont(ofSize: line), .foregroundColor: UIColor.black])
        for row in 0..<8 {
            let mine = row % 2 == 1, wide = size.width * dice.roll(0.4...0.7)
            let bubble = CGRect(x: mine ? size.width - wide - line : line, y: line * (4 + CGFloat(row) * 3), width: wide, height: line * 2.2)
            (mine ? UIColor.systemBlue : UIColor(white: 0.9, alpha: 1)).setFill()
            context.addPath(UIBezierPath(roundedRect: bubble, cornerRadius: line * 0.8).cgPath)
            context.fillPath()
            (["Hola", "¿Quedamos?", "Vale, a las ocho", "Perfecto"][row % 4] as NSString)
                .draw(at: CGPoint(x: bubble.minX + line * 0.7, y: bubble.minY + line * 0.6),
                      withAttributes: [.font: UIFont.systemFont(ofSize: line * 0.8), .foregroundColor: mine ? UIColor.white : UIColor.black])
        }
    }
}
#endif
