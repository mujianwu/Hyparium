// SPDX-License-Identifier: GPL-2.0-or-later

#if ANDARIUM_SIGNED_IMAGE
import CryptoKit
import Foundation

/// This distribution trusts a specific publisher and release. The inner Android
/// manifest retains its original provenance and isolated-disk semantics.
nonisolated enum SignedImage {
    private struct Manifest: Decodable {
        let format: String
        let files: [String: String]
    }

    enum Failure: Error { case invalidRelease, damagedFile(String) }

    private static func digest(_ data: SHA256.Digest) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    private static func regular(_ url: URL) throws {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { throw Failure.invalidRelease }
    }

    /// Check the metadata before interpreting it. Stream the full disk on a
    /// worker before any boot prepares or modifies a data volume.
    static func verify(_ folder: URL, includingDisk: Bool) throws {
        // Reject unlisted payloads and symlinks, including intermediate directories.
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
        var expected = Set(files + [descriptorName + ".json", descriptorName + ".sig"])
        var pending = [(folder, "")]
        while let (directory, prefix) = pending.popLast() {
            let values = try directory.resourceValues(forKeys: Set(keys))
            guard values.isDirectory == true, values.isSymbolicLink != true else { throw Failure.invalidRelease }
            for child in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys) {
                let path = prefix + child.lastPathComponent
                let info = try child.resourceValues(forKeys: Set(keys))
                guard info.isSymbolicLink != true else { throw Failure.invalidRelease }
                if info.isDirectory == true, files.contains(where: { $0.hasPrefix(path + "/") }) {
                    pending.append((child, path + "/"))
                } else if expected.remove(path) == nil {
                    throw Failure.invalidRelease
                }
            }
        }
        guard expected.isEmpty else { throw Failure.invalidRelease }
        let manifest = folder.appendingPathComponent(descriptorName + ".json")
        let signature = folder.appendingPathComponent(descriptorName + ".sig")
        try regular(manifest)
        try regular(signature)
        let data = try Data(contentsOf: manifest)
        let encoded = try String(contentsOf: signature, encoding: .utf8)
        guard let bytes = Data(base64Encoded: publisher),
            let sig = Data(base64Encoded: encoded.trimmingCharacters(in: .newlines)),
            try Curve25519.Signing.PublicKey(rawRepresentation: bytes).isValidSignature(sig, for: data),
            digest(SHA256.hash(data: data)) == revision
        else { throw Failure.invalidRelease }
        let release = try JSONDecoder().decode(Manifest.self, from: data)
        guard release.format == format, Set(release.files.keys) == Set(files)
        else { throw Failure.invalidRelease }
        for name in files {
            let url = folder.appendingPathComponent(name)
            try regular(url)
            if name == disk && !includingDisk { continue }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            var hash = SHA256()
            while let block = try autoreleasepool(invoking: { try handle.read(upToCount: 4 << 20) }),
                !block.isEmpty
            {
                hash.update(data: block)
            }
            guard digest(hash.finalize()) == release.files[name] else { throw Failure.damagedFile(name) }
        }
    }
}

#if os(macOS) && SIGNED_IMAGE_CHECK
@main
struct VerifySignedImage {
    static func main() {
        do {
            guard CommandLine.arguments.count == 2 else { exit(2) }
            try SignedImage.verify(URL(fileURLWithPath: CommandLine.arguments[1]), includingDisk: true)
            print("Andarium Ed25519 signature and all file digests verified")
        } catch {
            print("error: signed image verification failed (\(error))")
            exit(1)
        }
    }
}
#endif
#endif
