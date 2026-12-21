// SPDX-License-Identifier: GPL-2.0-or-later

#if DEBUG
import Foundation
import Testing
@testable import Kernarium

struct AndroidGuestLaunchTests {
    private func launch(
        _ environment: [String: String], saved: String? = nil, recovery: Bool = false
    ) throws -> AndroidGuestLaunch {
        let suite = "launch-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        if let saved { defaults.set(true, forKey: AndroidGuestLaunch.rootKey(saved)) }
        let bundle = FileManager.default.temporaryDirectory.appendingPathComponent("Chosen.kern")
        let result = AndroidGuestLaunch(
            bundle: bundle, recovery: recovery, defaults: defaults, environment: environment)
        #expect(defaults.bool(forKey: AndroidGuestLaunch.rootKey("Chosen.kern")) == (saved == "Chosen.kern"))
        return result
    }

    @Test func engineOverridesAreOptIn() throws {
        let plain = try launch([:])
        #expect(!plain.requestJIT && !plain.disableAOT && !plain.requestRoot && plain.adbKey == nil)
        let debug = try launch(["VMTEST_JIT_DEBUGGER": "1", "KERNARIUM_DISABLE_AOT": "1"])
        #expect(debug.requestJIT && debug.disableAOT)
    }

    @Test func aPublicKeyNeedsTheSingleLoopbackForward() throws {
        let rule = "tcp:127.0.0.1:15557-5555"
        var environment = ["VMTEST_ADB_PUBLIC_KEY": "placeholder"]
        #expect(try launch(environment).adbKey == nil)
        for other in ["tcp::15557-5555", rule + ",tcp::15558-5555", "tcp:127.0.0.1:15557-22"] {
            environment["KERNARIUM_HOST_FORWARD"] = other
            #expect(try launch(environment).adbKey == nil)
        }
        environment["KERNARIUM_HOST_FORWARD"] = rule
        #expect(try launch(environment).adbKey == "placeholder")
    }

    @Test func rootIsScopedToTheSelectedGuestAndNeverForcedInRecovery() throws {
        var environment = ["VMTEST_MAGISK": "1"]
        #expect(try !launch(environment).requestRoot)
        environment["KERNARIUM_ROOTFS"] = "Other.kern"
        #expect(try !launch(environment, saved: "Other.kern").requestRoot)
        environment["KERNARIUM_ROOTFS"] = "Chosen.kern"
        #expect(try launch(environment).requestRoot)
        #expect(try launch([:], saved: "Chosen.kern").requestRoot)
        #expect(try !launch(environment, saved: "Chosen.kern", recovery: true).requestRoot)
    }

    @Test func missingRamdiskIsRejected() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #expect(!AndroidGuestLaunch.acceptsBootImage(in: folder))
    }
}
#endif
