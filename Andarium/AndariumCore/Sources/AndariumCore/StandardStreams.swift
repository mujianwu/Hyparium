// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

/// A detached debugger can leave a pipe with an open reader that never drains.
/// Keep the console intact for launches that collect diagnostics.
public enum StandardStreams {
    public static func shouldDiscardPipes(environment: [String: String], hosted: Bool, onMac: Bool) -> Bool {
        guard !hosted, !onMac else { return false }
        let consumers = ["XCTest", "DEVICECTL_CHILD_", "ANDARIUM_", "KERNARIUM_", "VMTEST_", "HYPARIUM_"]
        return !environment.keys.contains { key in consumers.contains { key.hasPrefix($0) } }
    }

    /// Replace only this descriptor. Setting O_NONBLOCK would also change
    /// other processes or descriptors sharing the same open file description.
    @discardableResult
    public static func redirectPipe(_ descriptor: Int32) -> Bool {
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFIFO else { return false }
        let sink = open("/dev/null", O_WRONLY | O_CLOEXEC)
        guard sink >= 0 else { return false }
        defer { close(sink) }
        return dup2(sink, descriptor) == descriptor
    }
}
