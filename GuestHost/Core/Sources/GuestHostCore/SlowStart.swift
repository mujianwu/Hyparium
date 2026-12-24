// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

/// The slow-start notice and its stop request. An unfinished boot keeps its
/// time and stop state across guest restarts. The caller supplies readings
/// of a monotonic clock that excludes time the guest is held.
public struct SlowStart: Equatable, Sendable {
    /// Active boot time before the screen offers Stop, for every kind of start.
    public static let threshold: TimeInterval = 600

    /// The reading when the start under way began; nil when none is.
    public private(set) var began: TimeInterval?
    /// The start is one that is long by its nature: a first start, or the
    /// first after an update.
    public private(set) var longByNature = false
    /// The notice is up.
    public private(set) var showing = false
    /// The person asked to stop the start, and the run has not ended yet.
    public private(set) var stopping = false
    /// How many times the guest restarted itself in this start.
    public private(set) var restarts = 0

    public init() {}

    /// Begins timing a fresh start. The kind affects only the notice title.
    public mutating func begin(at reading: TimeInterval, longByNature: Bool) {
        self = SlowStart()
        began = reading
        self.longByNature = longByNature
    }

    /// The guest restarted in place. The start continues when it was
    /// unfinished (`startUnfinished`), with its count of restarts; a running
    /// session's restart begins a boot of its own.
    public mutating func guestRestarted(at reading: TimeInterval, startUnfinished: Bool) {
        if startUnfinished, began != nil {
            restarts += 1
        } else {
            begin(at: reading, longByNature: false)
        }
    }

    /// The boot finished or the run ended.
    public mutating func finish() {
        self = SlowStart()
    }

    /// Seconds into the start at `reading`; zero before it began or for a
    /// reading before its beginning.
    public func elapsedSeconds(at reading: TimeInterval) -> Int {
        guard let began else { return 0 }
        return Int(max(reading - began, 0))
    }

    /// Looks at the clock. Returns true on the call that puts the notice up,
    /// once for each start.
    @discardableResult
    public mutating func update(at reading: TimeInterval) -> Bool {
        guard let began, !showing, reading - began >= Self.threshold else { return false }
        showing = true
        return true
    }

    /// The person chose Stop. Returns false when it was chosen before, which
    /// changes nothing.
    @discardableResult
    public mutating func requestStop() -> Bool {
        guard began != nil, !stopping else { return false }
        stopping = true
        return true
    }
}
