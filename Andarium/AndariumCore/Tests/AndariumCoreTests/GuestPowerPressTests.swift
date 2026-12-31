// SPDX-License-Identifier: GPL-2.0-or-later

import Testing
@testable import AndariumCore

@MainActor
struct GuestPowerPressTests {
    @Test func cancellationAndLateTouchUpReleaseOnlyTheirOwnPress() throws {
        let key = GuestPowerPress()
        var events: [Bool] = []
        func press() -> EndPowerPress? {
            key.begin(send: { events.append($0) }, confirm: { Issue.record("Unexpected shutdown prompt") })
        }

        #expect(GuestPowerPress.threshold == .seconds(12))
        let first = try #require(press())
        #expect(press() == nil)
        key.cancel()
        let second = try #require(press())
        first()
        #expect(key.isDown)
        #expect(events == [true, false, true])
        second()
        second()
        key.cancel()
        #expect(!key.isDown)
        #expect(events == [true, false, true, false])
    }

    @Test(.timeLimit(.minutes(2))) func releaseBeforePromptAndIgnoreDelayedTouchUp() async throws {
        let key = GuestPowerPress()
        var events: [String] = []
        let started = ContinuousClock.now
        let pending = key.begin(
            send: { down in
                // Check the release itself. A busy main actor can resume a sleeping test after the prompt.
                if !down { #expect(started.duration(to: .now) >= GuestPowerPress.threshold) }
                events.append(down ? "down" : "up")
            },
            confirm: { events.append("confirm") })
        let release = try #require(pending)
        #expect(key.isDown)
        #expect(events == ["down"])
        while key.isDown {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(events == ["down", "up", "confirm"])
        release()
        #expect(events == ["down", "up", "confirm"])
    }
}
