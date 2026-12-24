// SPDX-License-Identifier: GPL-2.0-or-later

import CoreGraphics

public enum PanelLayout {
    // Avoid oscillating at a nearly square window while dragging a corner.
    public static func portrait(_ size: CGSize, enabled: Bool, previous: Bool) -> Bool {
        guard enabled else { return false }
        if size.height > size.width * 1.03 { return true }
        if size.width > size.height * 1.03 { return false }
        return previous
    }

    public static func viewport(_ size: CGSize, portrait: Bool) -> CGSize {
        portrait ? CGSize(width: size.height, height: size.width) : size
    }

    public static func transform(portrait: Bool) -> CGAffineTransform {
        // Clockwise in UIKit. The guest compositor has a fixed 270° mount.
        portrait ? CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 0, ty: 0) : .identity
    }
}
