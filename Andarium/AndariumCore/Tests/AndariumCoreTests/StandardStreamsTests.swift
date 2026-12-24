// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import Testing
@testable import AndariumCore

struct StandardStreamsTests {
    @Test func launchesThatCollectLogsKeepBothStreams() {
        func discard(_ environment: [String: String] = [:], hosted: Bool = false, onMac: Bool = false) -> Bool {
            StandardStreams.shouldDiscardPipes(environment: environment, hosted: hosted, onMac: onMac)
        }
        #expect(discard(["HOME": "/tmp"]))
        #expect(!discard(hosted: true))
        #expect(!discard(onMac: true))
        for key in [
            "XCTestConfigurationFilePath", "XCTestBundlePath", "DEVICECTL_CHILD_TEST",
            "ANDARIUM_STATS", "KERNARIUM_ROOTFS", "VMTEST_JIT_DEBUGGER", "HYPARIUM_TEST",
        ] {
            #expect(!discard([key: "1"]))
        }
    }

    @Test func redirectLeavesOtherWritersAndTheirFlagsIntact() throws {
        var ends: [Int32] = [-1, -1]
        try #require(pipe(&ends) == 0)
        defer { for fd in ends { close(fd) } }
        let reader = ends[0]
        let writer = ends[1]
        let other = dup(writer)
        try #require(other >= 0)
        defer { close(other) }
        let flags = fcntl(other, F_GETFL)
        try #require(flags >= 0)
        try #require(fcntl(reader, F_SETFL, O_NONBLOCK) == 0)
        try #require(StandardStreams.redirectPipe(writer))
        #expect(fcntl(other, F_GETFL) == flags)
        // A regression must fail before any large write to a blocking pipe.
        var info = stat()
        try #require(fstat(writer, &info) == 0)
        try #require(info.st_mode & S_IFMT == S_IFCHR)
        let bytes = [UInt8](repeating: 1, count: 4096)
        for _ in 0..<128 {
            try #require(Foundation.write(writer, bytes, bytes.count) == bytes.count)
        }
        try #require(Foundation.write(other, "x", 1) == 1)
        var byte: UInt8 = 0
        #expect(Foundation.read(reader, &byte, 1) == 1 && byte == 0x78)
        #expect(!StandardStreams.redirectPipe(writer))
    }

    @Test func regularFilesAndInvalidDescriptorsAreUntouched() throws {
        #expect(!StandardStreams.redirectPipe(-1))
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
        let file = open(path, O_CREAT | O_EXCL | O_WRONLY, 0o600)
        try #require(file >= 0)
        defer {
            close(file)
            unlink(path)
        }
        #expect(!StandardStreams.redirectPipe(file))
        #expect(Foundation.write(file, "log", 3) == 3)
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "log")
    }
}
