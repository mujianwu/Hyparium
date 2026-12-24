// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI

/// The same three orbits and two glass plates as Hyparium.icon, without the
/// system tile. The host stays visible when the guest is off.
struct StackMark: View {
    var lit: Bool
    var width: CGFloat = 150
    var fault = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Canvas { context, size in
            // Crop the icon's outer padding, keeping the original 1024-unit grid.
            let scale = size.width / 800
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -112, y: -112)
            let dark = scheme == .dark
            let sky = Color(hex: dark ? 0x73E9FF : 0x1DABFF)
            let blue = Color(hex: dark ? 0x458AFF : 0x1555F6)
            let indigo = Color(hex: dark ? 0x7D82FF : 0x3726D6)
            let orbit = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [sky, blue, indigo]),
                startPoint: CGPoint(x: 280, y: 140), endPoint: CGPoint(x: 744, y: 884))
            context.fill(Self.orbits, with: orbit)

            let host = Self.plate(y: 557)
            let guest = Self.plate(y: 467)
            context.fill(host, with: .linearGradient(
                Gradient(colors: [blue, indigo]), startPoint: CGPoint(x: 420, y: 470), endPoint: CGPoint(x: 600, y: 640)))
            context.stroke(host, with: .color(.white.opacity(0.4)), lineWidth: 5)
            let upper: [Color] = fault ? [.orange, .red] : [sky, blue]
            context.drawLayer { layer in
                layer.opacity = lit || fault ? 0.92 : 0.64
                layer.addFilter(.shadow(color: (fault ? Color.red : blue).opacity(0.35), radius: 16, y: 10))
                layer.fill(guest, with: .linearGradient(
                    Gradient(colors: upper), startPoint: CGPoint(x: 424, y: 380), endPoint: CGPoint(x: 600, y: 554)))
                layer.stroke(guest, with: .color(.white.opacity(0.55)), lineWidth: 6)
            }
        }
        .frame(width: width, height: width)
        .accessibilityHidden(true)
    }

    private static let orbits: Path = {
        var path = Path()
        let rings: [(CGFloat, CGFloat, CGFloat)] = [(367, 52, -12), (307, 69, 0), (239, 84, 15)]
        for (radius, side, phase) in rings {
            let square = Path(roundedRect: CGRect(x: -side / 2, y: -side / 2, width: side, height: side),
                              cornerRadius: side * 0.34, style: .continuous)
            for index in 0..<12 {
                let angle = (CGFloat(index * 30) + phase) * .pi / 180
                let transform = CGAffineTransform(translationX: 512, y: 512)
                    .rotated(by: angle).translatedBy(x: radius, y: 0).rotated(by: .pi / 4)
                path.addPath(square, transform: transform)
            }
        }
        return path
    }()

    private static func plate(y: CGFloat) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 478, y: y - 87))
            path.addQuadCurve(to: CGPoint(x: 546, y: y - 87), control: CGPoint(x: 512, y: y - 107))
            path.addLine(to: CGPoint(x: 648, y: y - 27))
            path.addQuadCurve(to: CGPoint(x: 648, y: y + 27), control: CGPoint(x: 692, y: y))
            path.addLine(to: CGPoint(x: 546, y: y + 87))
            path.addQuadCurve(to: CGPoint(x: 478, y: y + 87), control: CGPoint(x: 512, y: y + 107))
            path.addLine(to: CGPoint(x: 376, y: y + 27))
            path.addQuadCurve(to: CGPoint(x: 376, y: y - 27), control: CGPoint(x: 332, y: y))
            path.closeSubpath()
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
