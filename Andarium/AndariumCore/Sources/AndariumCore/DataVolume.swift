// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

extension TwoDiskStorage {
    /// Read a stopped disk only. A copied image can have every host block
    /// allocated even though the filesystem inside it is almost empty.
    public func measuredDataUsedBytes() -> UInt64? {
        do {
            let file = try FileHandle(forReadingFrom: locations.data)
            defer { try? file.close() }
            return try DataVolume.usedBytes(in: file)
        } catch CocoaError.fileNoSuchFile, CocoaError.fileReadNoSuchFile {
            return 0
        } catch {
            return nil
        }
    }
}

enum DataVolume {
    /// Android data disk v1 has 512-byte sectors, with userdata third.
    /// Bound all reads to the partition and never mount or replay a journal.
    static func usedBytes(in file: FileHandle) throws -> UInt64? {
        let sectors = try file.seekToEnd() / 512
        try file.seek(toOffset: 512)
        guard let gpt = try file.read(upToCount: 1024), gpt.count == 1024,
              gpt.starts(with: "EFI PART".utf8), gpt.little(UInt64.self, at: 72) == 2,
              gpt.little(UInt32.self, at: 80) >= 3, gpt.little(UInt32.self, at: 84) == 128 else { return nil }
        let entry = 512 + 2 * 128
        let first = gpt.little(UInt64.self, at: entry + 32)
        let last = gpt.little(UInt64.self, at: entry + 40)
        guard first >= 34, last < sectors, last >= first, last - first >= 7,
              gpt[(entry + 56)...].starts(with: "userdata\0".utf16.flatMap { [UInt8($0), 0] }) else { return nil }
        try file.seek(toOffset: first * 512 + 1024)
        guard let sb = try file.read(upToCount: 1024), sb.count == 1024 else { return nil }
        return ext4(sb, partitionBytes: (last - first + 1) * 512)
    }

    /// With the guest's 4 KiB ext4 layout, statfs excludes filesystem
    /// overhead from the total and counts all free blocks, including reserved
    /// blocks, as free. An unclean disk cannot give a reliable stopped count.
    private static func ext4(_ sb: Data, partitionBytes: UInt64) -> UInt64? {
        let incompatible = sb.little(UInt32.self, at: 0x60)
        guard sb.little(UInt16.self, at: 0x38) == 0xef53,
              sb.little(UInt16.self, at: 0x3a) == 1,
              incompatible & 0x4 == 0, // no pending journal replay
              sb.little(UInt32.self, at: 0x64) & 0x200 == 0, // no bigalloc
              sb.little(UInt32.self, at: 0x18) == 2,
              sb.little(UInt32.self, at: 0x1c) == 2 else { return nil }
        func blocks(_ low: Int, _ high: Int) -> UInt64 {
            let upper = incompatible & 0x80 == 0 ? 0 : UInt64(sb.little(UInt32.self, at: high))
            return upper << 32 | UInt64(sb.little(UInt32.self, at: low))
        }
        let total = blocks(0x04, 0x150)
        let free = blocks(0x0c, 0x158)
        let overhead = UInt64(sb.little(UInt32.self, at: 0x248))
        guard total <= partitionBytes / 4096, overhead > 0, overhead < total,
              free <= total - overhead else { return nil }
        return (total - overhead - free) * 4096
    }
}

private extension Data {
    func little<T: FixedWidthInteger>(_ type: T.Type, at offset: Int) -> T {
        withUnsafeBytes { T(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: type)) }
    }
}
