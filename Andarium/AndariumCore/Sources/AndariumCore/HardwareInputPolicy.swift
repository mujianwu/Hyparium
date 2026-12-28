// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

/// When the guest has a keyboard and a mouse, and where the system pointer's
/// clicks go.
///
/// Android shows a cursor as soon as it has a mouse and hides its on-screen
/// keyboard when it has a keyboard, so the guest's devices are plugged only
/// while iOS has the hardware, and the guest's own touch behaviour is kept
/// where it does not. The policy holds what iOS has said and what the person
/// has done, and answers what the guest should have. Time is whatever clock
/// the caller reads, in seconds.
///
/// - A keyboard already reported at startup waits for its first key. A new
///   connection after an observed absence can plug it without a key. Short
///   disconnects preserve the device, and a key also works without a report.
/// - The mouse is plugged once iOS reports one and the person has used it: it
///   moved over the display, clicked or scrolled. The Simulator reports a
///   mouse that is not there, and a stray report must not put a cursor on the
///   guest's screen. Unplugging waits `unplugDelay` after the report goes, and
///   the next mouse has to be used again. An iPhone has no pointer to give
///   the guest, and the person's "Use the pointer as touch" keeps the mouse
///   away so that the system pointer's clicks stay touches.
public struct HardwareInputPolicy: Equatable, Sendable {
    private static let keyboardDisconnectDelay = 0.8
    private static let keyboardConnectDelay = 0.25
    private static let initialAbsence = 1.0
    // Allow the runtime's 500 ms EventQueue::readerSettle to finish.
    private static let readerDelay = 0.6

    /// Grace for the mouse and keys received without a hardware report.
    public static let unplugDelay: Double = 3

    /// What the guest should have now.
    public struct Plan: Equatable, Sendable {
        public var keyboardPlugged = false
        public var mousePlugged = false
        /// The system pointer's events go to the guest's mouse, even before it
        /// is plugged: the first of them is what plugs it.
        public var routesPointer = false
        /// The time at which the plan changes by itself, if nothing happens.
        public var nextChange: Double?
    }

    /// The guest's run has started, so its devices exist; the plan is empty
    /// before and after, and nothing plugged survives the run.
    public var running = false {
        didSet {
            guard !running, oldValue else { return }
            keyboardPlugged = false
            keyboardLastKeyAt = nil
            keyboardReported = false
            keyboardAbsentSince = nil
            startupUntil = nil
            keyboardConnectAt = nil
            keyboardReadyAt = nil
            keysHeld = false
            mousePlugged = false
            mouseUsed = false
            mouseGoneAt = nil
        }
    }
    /// The device can have a pointer: not an iPhone.
    public var supportsMouse = true
    /// The person turned "Use the pointer as touch" on.
    public var pointerAsTouch = false

    private var keyboardReported = false
    private var keyboardPlugged = false
    private var keyboardLastKeyAt: Double?
    private var keyboardAbsentSince: Double?
    private var startupUntil: Double?
    private var keyboardConnectAt: Double?
    private var keyboardReadyAt: Double?

    private var keysHeld = false

    public func needsKeyboardConfirmation(at now: Double) -> Bool {
        if let keyboardConnectAt { return now >= keyboardConnectAt }
        return false
    }

    private var mouseReported = false
    private var mouseUsed = false
    private var mousePlugged = false
    private var mouseGoneAt: Double?

    public init() {}

    /// A snapshot may be an aggregate that was already present before this
    /// run. Only a new keyboard notification can start a hands-free plug.
    public mutating func keyboardReported(_ connected: Bool, at now: Double, notification: Bool = false) {
        guard running else { return }
        if startupUntil == nil { startupUntil = now + Self.initialAbsence }
        if connected {
            if notification, !keyboardReported, !keyboardPlugged, keyboardAbsentSince != nil,
               let startupUntil, now >= startupUntil {
                keyboardConnectAt = now + Self.keyboardConnectDelay
            }
            keyboardAbsentSince = nil
        } else {
            keyboardConnectAt = nil
            if keyboardAbsentSince == nil { keyboardAbsentSince = now }
        }
        keyboardReported = connected
    }

    public mutating func keyboardRegistered(_ on: Bool, at now: Double) {
        keyboardReadyAt = on && keyboardPlugged ? now + Self.readerDelay : nil
    }

    /// The first key plugs the keyboard before the runtime queues that key.
    public mutating func keyDown(at now: Double) {
        guard running else { return }
        keyboardLastKeyAt = now
        keyboardConnectAt = nil
        keyboardPlugged = true
    }

    /// Whether any key is held down. A held key keeps the keyboard.
    public mutating func keysHeld(_ held: Bool) {
        keysHeld = held
    }

    /// iOS reports a mouse, or no longer does.
    public mutating func mouseReported(_ connected: Bool, at now: Double) {
        if connected {
            mouseGoneAt = nil
        } else if mouseReported {
            mouseGoneAt = now
        }
        if !connected, !mousePlugged { mouseUsed = false }
        mouseReported = connected
    }

    /// The person moved the pointer over the display, clicked it or scrolled.
    /// Only a mouse the system pointer's events are routed to counts.
    public mutating func pointerUsed() {
        guard running, supportsMouse, !pointerAsTouch, mouseReported || mousePlugged else { return }
        mouseUsed = true
    }

    /// What the guest should have at `now`; time passing is part of it.
    public mutating func plan(at now: Double) -> Plan {
        var plan = Plan()
        guard running else { return plan }
        var changes: [Double] = []

        if let connectAt = keyboardConnectAt {
            if now >= connectAt {
                keyboardPlugged = true
                keyboardConnectAt = nil
            } else {
                changes.append(connectAt)
            }
        }
        if keyboardPlugged, !keyboardReported, !keysHeld {
            let absent = keyboardAbsentSince ?? -.infinity
            var due = absent + Self.keyboardDisconnectDelay
            if let key = keyboardLastKeyAt {
                // A keyboard with no presence report has only its keys for
                // liveness. Also bound the wait for a missing registration.
                if key >= absent || keyboardReadyAt == nil {
                    due = max(due, key + Self.unplugDelay)
                } else if let ready = keyboardReadyAt {
                    due = max(due, ready)
                }
            }
            if now >= due {
                keyboardPlugged = false
                keyboardLastKeyAt = nil
                keyboardReadyAt = nil
            } else {
                changes.append(due)
            }
        }

        let mouseAllowed = supportsMouse && !pointerAsTouch
        if !mouseAllowed {
            mousePlugged = false
        } else if mouseReported, mouseUsed {
            mousePlugged = true
        } else if mousePlugged, let goneAt = mouseGoneAt {
            let due = goneAt + Self.unplugDelay
            if now >= due {
                mousePlugged = false
                mouseUsed = false
                mouseGoneAt = nil
            } else {
                changes.append(due)
            }
        }

        plan.keyboardPlugged = keyboardPlugged
        plan.mousePlugged = mousePlugged
        plan.routesPointer = mouseAllowed && (mouseReported || mousePlugged)
        plan.nextChange = changes.min()
        return plan
    }
}
