// SPDX-License-Identifier: GPL-2.0-or-later

#if DEBUG
import CryptoKit
import Foundation
import GuestHostCore

/// Per-run overrides for Android bundles. Never persist the launch environment.
nonisolated struct AndroidGuestLaunch {
    let requestJIT: Bool
    let disableAOT: Bool
    let adbKey: String?
    let requestRoot: Bool

    init(bundle: URL, recovery: Bool, defaults: UserDefaults, environment: [String: String]) {
        requestJIT = environment["VMTEST_JIT_DEBUGGER"] == "1"
        disableAOT = environment["KERNARIUM_DISABLE_AOT"] == "1"
        // Accept a single loopback rule only. The runtime checks the key's format.
        if environment["KERNARIUM_HOST_FORWARD"] == "tcp:127.0.0.1:15557-5555" {
            adbKey = environment["VMTEST_ADB_PUBLIC_KEY"]
        } else {
            adbKey = nil
        }
        let temporary =
            environment["VMTEST_MAGISK"] == "1"
            && environment["KERNARIUM_ROOTFS"] == bundle.lastPathComponent
        requestRoot = !recovery && (temporary || defaults.bool(forKey: Self.rootKey(bundle.lastPathComponent)))
    }

    static func rootKey(_ filename: String) -> String {
        "vmtest.magisk." + filename
    }

    static let bootImage = "root/init_boot-magisk.img"

    /// Match both sides of the supported stock / patched ramdisk pair.
    /// A bundle's own manifest cannot vouch for a replacement image.
    static func acceptsBootImage(in bundle: URL) -> Bool {
        let size = 3_874_816
        guard
            let layout = BoundedFile.readRegular(
                bundle.appendingPathComponent("guest/partition-layout.json"), limit: 64 * 1024),
            layout.count <= 64 * 1024,
            let record = try? JSONSerialization.jsonObject(with: layout) as? [String: Any],
            let disk = record["system_disk"] as? [String: Any],
            let partitions = disk["partitions"] as? [[String: Any]],
            let stock = partitions.first(where: { $0["name"] as? String == "init_boot" }),
            stock["sha256"] as? String == "f92cfdb29aafe3e6cf56a25489963ad32e76004295478af092da7e49b5098d91",
            let image = BoundedFile.readRegular(bundle.appendingPathComponent(bootImage), limit: size),
            image.count == size
        else { return false }
        return SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()
            == "331ac3a559b26f42fbff6b9b0b68ec0d9793bc189b32cce88e805e698f328496"
    }
}
#endif
