// SPDX-License-Identifier: GPL-2.0-or-later

public typealias EndPowerPress = @MainActor () -> Void

// One down and one up per touch. End the guest press before presenting
// a modal, since the modal can consume the user's eventual touch-up.
@MainActor
public final class GuestPowerPress {
    public init() {}

    static let threshold: Duration = .seconds(12)
    private var release: EndPowerPress?
    private var timer: Task<Void, Never>?
    private var serial: UInt64 = 0
    public var isDown: Bool { release != nil }

    public func begin(send: @escaping @MainActor (Bool) -> Void,
                      confirm: @escaping @MainActor () -> Void) -> EndPowerPress? {
        guard !isDown else { return nil }
        serial &+= 1
        let id = serial
        let started = ContinuousClock.now
        let deadline = started.advanced(by: Self.threshold)
        release = {
            send(false)
            #if DEBUG
            let elapsed = started.duration(to: .now).components
            let ms = elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000
            print("HyperOS power released ms=\(ms)")
            #endif
        }
        send(true)
        timer = Task { @MainActor [weak self] in
            do { try await Task.sleep(until: deadline, clock: .continuous) }
            catch { return }
            guard let self, self.serial == id, self.isDown else { return }
            self.cancel()
            confirm()
        }
        return { [weak self] in
            guard let self, self.serial == id else { return }
            self.cancel()
        }
    }

    public func cancel() {
        timer?.cancel()
        timer = nil
        let up = release
        release = nil
        up?()
    }
}
