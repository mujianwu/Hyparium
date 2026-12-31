#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Verify the selected signed Android port, its device runtime and the host before archiving."""

import hashlib
import json
import os
import runpy
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ANDARIUM = ROOT / "Andarium"
sys.path.insert(0, str(ROOT / "scripts"))
from packaged_runtime import path_digest  # noqa: E402


def require(condition, message):
    if not condition:
        raise SystemExit(f"error: signed image: {message}")


def descriptor_name():
    signatures = list((ANDARIUM / "Config").glob("*.sig"))
    require(len(signatures) == 1, "expected one pinned signature")
    return signatures[0].stem


def verify_image(folder):
    # Compile exactly the implementation the device uses, targeting the Mac
    # even when called from an iphoneos build phase.
    env = {key: os.environ[key] for key in ("HOME", "PATH", "TMPDIR", "DEVELOPER_DIR") if key in os.environ}
    with tempfile.TemporaryDirectory() as scratch:
        verifier = Path(scratch) / "verify"
        subprocess.run(
            [
                "xcrun", "--sdk", "macosx", "swiftc", "-O", "-parse-as-library",
                "-D", "ANDARIUM_SIGNED_IMAGE", "-D", "SIGNED_IMAGE_CHECK",
                ANDARIUM / "Andarium/Live/SignedImage.swift",
                ANDARIUM / "Andarium/Live/SignedImagePolicy.swift", "-o", verifier,
            ],
            env=env, check=True, timeout=90,
        )
        subprocess.run([verifier, folder], env=env, check=True, timeout=180)
    stem = descriptor_name()
    for suffix in ("json", "sig"):
        name = f"{stem}.{suffix}"
        source = ANDARIUM / "Config" / name
        require((folder / name).read_bytes() == source.read_bytes(), name)
    release = json.loads((folder / f"{stem}.json").read_bytes())
    allowed = set(release["files"]) | {f"{stem}.json", f"{stem}.sig"}
    for item in folder.rglob("*"):
        require(not item.is_symlink(), "symlink in image")
        require(item.is_dir() or str(item.relative_to(folder)) in allowed, "extra system file")
    return release


def accepted_kernel(folder, release):
    kernel = folder.resolve(strict=True)
    require(release["aot"] is False, "unsupported AOT configuration")
    require(path_digest(kernel) == release["kernelBundle"], "local kernel differs from release")
    return kernel


def verify_runtime(app, release):
    gate = runpy.run_path(str(ROOT / "scripts/check-embedded-artifacts.py"))
    name = gate["KERNELS"]["android"]["framework"]
    framework = app / "Frameworks" / (name + ".framework")
    stamp = json.loads((framework / "PackagedFrom.json").read_bytes())
    require(stamp["external"]["kernel"] == release["kernelBundle"], "kernel bundle")
    commit = subprocess.check_output(["git", "-C", ROOT, "rev-parse", "HEAD"], timeout=30).decode().strip()
    packaged = list((app / "Frameworks").glob("*.framework/PackagedFrom.json"))
    require({p.parent.stem for p in packaged} == {name, "MesaGallium", "MesaEGL", "KosmicKrisp"},
            "unexpected framework set")
    for record in packaged:
        details = json.loads(record.read_bytes())
        require(details["arguments"] == "--runtimes android --signed-image --sdk device", "runtime product")
        require(details["commit"] == commit and details["configure"] == [], "runtime inputs")
    kernel = accepted_kernel(ROOT / ".build/signed-kernel", release)
    metadata = gate["descriptor_of"](ROOT, gate["KERNELS"]["android"]["metadata"])
    require(metadata["UML_KERNEL_FINAL_TREE"] == release["kernelTree"], "kernel input tree")
    binary = framework / name
    image = gate["macho_section"](binary, gate["ELF_SECTION"])
    require(image and image == (kernel / "kernel/vmlinux").read_bytes(), "embedded kernel bytes")
    require(gate["kernel_banner_builders"](image) == [gate["NEUTRAL_BUILDER"]], "kernel builder")
    require(gate["kernel_banner_releases"](image) == [release["kernel"]], "kernel banner")
    require(gate["runtime"].recorded_kernel_release(framework) == release["kernel"], "kernel record")
    config = gate["embedded_config"](image)
    require(config and not gate["config_mismatches"](ROOT, gate["KERNELS"]["android"], config), "kernel config")
    require(release["aot"] is False and not list(app.rglob("*UmlArm64Aot*")), "unexpected AOT")
    for path in (app / "Acknowledgements.json", ANDARIUM / "Andarium/Shared/Acknowledgements.json"):
        require(hashlib.sha256(path.read_bytes()).hexdigest() == release["acknowledgements"], "notices")
    host = (app / "Andarium").read_bytes()
    require(hashlib.sha256((app / f"andarium-system/{descriptor_name()}.json").read_bytes()).hexdigest().encode() in host,
            "host does not pin this signed release")
    for data in (host, binary.read_bytes()):
        require(b"getprop ro.product.device" not in data, "unexpected phone overlay")
        for token in (b"HostTransitionCapture", b"PhoneCheck", b"PhoneBench", b"PhonePanel ", b"HyperOSMSL9",
                      b"VMTEST_LOCAL_PROBE", b"ANDARIUM_LOCAL_CHECK", b"HyperOSPandora80",
                      b"HYPARIUM_SCROLL_AUDIT", b"HostScrollWindow", b"PandoraPane",
                      b"ANDARIUM_INPUT_PROBE", b"ANDARIUM_ERASE", b"ANDARIUM_GUEST_INSTANCE"):
            require(token not in data, "test marker " + token.decode())
    require(not list(app.rglob("*.debug.dylib")), "debug dylib")


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--kernel":
        descriptor = json.loads((ANDARIUM / f"Config/{descriptor_name()}.json").read_bytes())
        print(accepted_kernel(Path(sys.argv[2]), descriptor))
        sys.exit(0)
    application = Path(sys.argv[1])
    require(not subprocess.check_output(["git", "-C", ROOT, "status", "--porcelain"], timeout=30),
            "archive requires a clean source tree")
    verify_runtime(application, verify_image(application / "andarium-system"))
    print("Verified signed Android release, kernel, runtime flags, acknowledgements and host")
