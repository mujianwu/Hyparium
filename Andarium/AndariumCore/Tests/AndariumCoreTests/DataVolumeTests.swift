// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import Testing
@testable import AndariumCore

struct DataVolumeTests {
    private func sample() -> Data {
        var disk = Data(count: 8 << 20)
        func put(_ offset: Int, _ value: UInt32) {
            withUnsafeBytes(of: value.littleEndian) { disk.replaceSubrange(offset..<(offset + 4), with: $0) }
        }
        disk.replaceSubrange(512..<520, with: "EFI PART".utf8)
        put(512 + 72, 2)
        put(512 + 80, 128)
        put(512 + 84, 128)
        let entry = 1024 + 2 * 128
        put(entry + 32, 2048)
        put(entry + 40, 16383)
        disk.replaceSubrange((entry + 56)..<(entry + 72), with: "userdata".utf8.flatMap { [$0, 0] })
        let sb = (1 << 20) + 1024
        put(sb + 4, 1600)
        put(sb + 8, 30)
        put(sb + 12, 1000)
        put(sb + 24, 2)
        put(sb + 28, 2)
        put(sb + 56, 0x0001ef53)
        put(sb + 0x248, 100)
        return disk
    }

    @Test func countsFilesystemBlocksForBothDenseAndSparseCopies() throws {
        let disk = sample()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try disk.write(to: url)
        let file = try FileHandle(forUpdating: url)
        defer { try? file.close() }
        #expect(try DataVolume.usedBytes(in: file) == 500 * 4096)
        try file.truncate(atOffset: 0)
        try file.truncate(atOffset: UInt64(disk.count))
        try file.seek(toOffset: 0)
        try file.write(contentsOf: disk.prefix(1536))
        try file.seek(toOffset: 1 << 20)
        try file.write(contentsOf: disk[(1 << 20)..<((1 << 20) + 2048)])
        #expect(try DataVolume.usedBytes(in: file) == 500 * 4096)
        #expect(try Data(contentsOf: url) == disk)
    }

    @Test func rejectsUntrustedHeaders() throws {
        let disk = sample()
        let sb = (1 << 20) + 1024
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try disk.write(to: url)
        let file = try FileHandle(forUpdating: url)
        defer { try? file.close() }
        for (position, byte) in [(512, 0), (1336, 0), (1327, 255), (sb + 56, 0), (sb + 58, 2),
                                 (sb + 96, 4), (sb + 13, 255), (sb + 5, 255), (sb + 0x248, 0),
                                 (sb + 24, 3), (sb + 101, 2)] {
            try file.seek(toOffset: UInt64(position))
            try file.write(contentsOf: [UInt8(byte)])
            #expect(try DataVolume.usedBytes(in: file) == nil)
            try file.seek(toOffset: UInt64(position))
            try file.write(contentsOf: [disk[position]])
        }
        try file.truncate(atOffset: 900)
        #expect(try DataVolume.usedBytes(in: file) == nil)
    }
}
