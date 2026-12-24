// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import Testing

@testable import AndariumCore

/// The guest clock excludes pauses and continues across unfinished restarts.
struct SlowStartTests {
    private let t0: TimeInterval = 1_000

    @Test func everyBootOffersStopOnlyAfterTenActiveMinutes() {
        for kind in [BootKind.normal, .firstStart, .upgrade, .recovery, .restart] {
            for pending in [false, true] {
                var start = SlowStart()
                start.begin(at: t0, kind: kind, firstBootPending: pending)
                let plainTitle = kind == .firstStart || kind == .upgrade || (kind == .normal && pending)
                #expect(start.longByNature == plainTitle)
                for second in [180.0, 480, 508, 599.99] {
                    let early = start.update(at: t0 + second)
                    #expect(!early && !start.showing)
                }
                let reached = start.update(at: t0 + 600)
                #expect(reached && start.showing && !start.stopping)
                let repeated = start.update(at: t0 + 601)
                #expect(!repeated)
            }
        }
    }

    @Test func theKindOfTheStartSurvivesRestartsOfItButNotANewBoot() {
        var start = SlowStart()
        start.begin(at: t0, kind: .firstStart)
        start.guestRestarted(at: t0 + 100, startUnfinished: true)
        #expect(start.longByNature && start.restarts == 1)
        // A running session's restart is an ordinary boot of its own.
        start.guestRestarted(at: t0 + 900, startUnfinished: false)
        #expect(!start.longByNature && start.restarts == 0 && start.began == t0 + 900)
    }

    @Test func theNoticeCountsOnlyTheTimeOfAClockThatTheOwnerHoldsStill() {
        // The owner's clock does not move while the guest is held (a
        // background span, a pause for space): ten running seconds, then five
        // held minutes, are still ten seconds, and a reading that jumped
        // forward by itself is not time.
        var start = SlowStart()
        start.begin(at: 0)
        let first = start.update(at: 10)
        #expect(!first && start.elapsedSeconds(at: 10) == 10)
        let afterTheHold = start.update(at: 10)
        #expect(!afterTheHold && start.elapsedSeconds(at: 10) == 10)
        let running = start.update(at: 10 + 589)
        #expect(!running)
        let reached = start.update(at: 10 + 590)
        #expect(reached)
    }

    @Test func theReportNamesTheStepInEnglish() {
        let names = (0..<BootSteps.count).map { BootSteps.reportName(ofStep: $0, recovery: false) }
        #expect(names == ["System image", "Linux kernel", "Storage", "Startup"])
        #expect(BootSteps.reportName(ofStep: BootSteps.count - 1, recovery: true) == "Recovery")
    }
}
