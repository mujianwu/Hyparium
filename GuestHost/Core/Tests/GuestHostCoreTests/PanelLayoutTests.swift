// SPDX-License-Identifier: GPL-2.0-or-later

import CoreGraphics
import GuestHostCore
import Testing

struct PanelLayoutTests {
    @Test func onlyMountedPanelsTurnAndNearlySquareWindowsKeepTheirOrientation() {
        let tall = CGSize(width: 600, height: 800)
        let wide = CGSize(width: 800, height: 600)
        #expect(!PanelLayout.portrait(tall, enabled: false, previous: true))
        #expect(PanelLayout.portrait(tall, enabled: true, previous: false))
        #expect(!PanelLayout.portrait(wide, enabled: true, previous: true))
        for previous in [true, false] {
            for height in [98, 100, 102] {
                let size = CGSize(width: 100, height: height)
                #expect(PanelLayout.portrait(size, enabled: true, previous: previous) == previous)
            }
        }
        #expect(PanelLayout.viewport(tall, portrait: true) == wide)
        #expect(PanelLayout.viewport(wide, portrait: false) == wide)
        #expect(PanelLayout.transform(portrait: false).isIdentity)
        let transform = PanelLayout.transform(portrait: true)
        #expect(CGPoint(x: 3, y: 4).applying(transform) == CGPoint(x: -4, y: 3))
        #expect(CGRect(origin: .zero, size: wide).applying(transform).size == tall)
    }
}
