<!-- SPDX-License-Identifier: GPL-2.0-or-later -->

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/Hyparium-Dark.png">
    <img src="assets/Hyparium-Default.png" width="144" height="144" alt="Hyparium logo with two glass layers inside a blue halo">
  </picture>
</p>

<h1 align="center">Hyparium</h1>

<p align="center">Run Android locally on iPhone and iPad with experimental support for Xiaomi HyperOS.</p>

<p align="center">
  <a href="../README.md">简体中文</a> · <strong>English</strong>
</p>

## About Hyparium

Hyparium is a standalone fork of Andarium, the Android client for
[Kernarium](https://github.com/imxieyi/Kernarium). Android runs on your device.
You can create multiple virtual machines and run one at a time. Hyparium has
its own app sandbox and does not automatically import virtual disks from
Andarium or Kernarium.

**The default build uses [LineageOS 24 (Android 17)](../android/lineage-24/README.md).**
Xiaomi HyperOS support is experimental. This repository does not include a
HyperOS image. Developers need to supply a [compatible test image](../Andarium/README.md#hyperos-proof-images).

Hyparium adapts these controls for compatible HyperOS images.

- **Rotation and resizing** — Android uses its orientation sensor to switch
  between portrait and landscape. The display scales to fit the window while
  the virtual panel keeps its original resolution.
- **Touch and pointer input** — Fingers, mice and styluses use the same
  coordinate mapping so input stays aligned with the display after rotation.
- **Floating power button** — Holding the button sends a long press to Android.
  After 12 seconds, Hyparium releases the button and asks whether to shut down
  the virtual machine gracefully.

[Client source](../Andarium/) · [Build Hyparium](../Andarium/README.md#build) · [Layered app icon](../Andarium/Andarium/Shared/Hyparium.icon/)

## Related apps

| App | Purpose | Resources |
| --- | --- | --- |
| **Hyparium** | The Android client in this fork, with a focus on HyperOS | [Project guide](../Andarium/README.md) |
| **Andarium** | The upstream Android client, removed from the App Store | [Upstream source](https://github.com/imxieyi/Kernarium/tree/main/Andarium) · [AltStore / SideStore installation guide](https://kernarium.com/andarium/#install) |
| **Kernarium** | A general-purpose developer app for Linux distributions and Android guests | [Project guide](../Kernarium/README.md) |

## How it works

Kernarium compiles the [User-mode Linux](https://en.wikipedia.org/wiki/User-mode_Linux)
kernel to native arm64 code and links it into an iOS runtime framework.
The kernel runs directly on the device, while an interpreter or JIT runs
userspace programs. [KosmicKrisp](https://docs.mesa3d.org/drivers/kosmickrisp.html)
translates Vulkan calls to Metal.

Beyond Android, Kernarium can run Linux desktops, Docker containers and
Wine/Proton. The table covers the runtime as a whole. Availability depends
on the client, guest image and device configuration.

| Component | Capabilities |
| --- | --- |
| Kernel | Linux 6.18 LTS, SMP, namespaces and SELinux |
| CPU | arm64, arm32 and x86_64 instructions, with interpreter and JIT execution modes |
| Graphics | Vulkan 1.4, plus OpenGL 4.6 and OpenGL ES 3.2 via [Zink](https://docs.mesa3d.org/drivers/zink.html) |
| Video | Hardware H.264 and HEVC encoding and decoding, plus VP9 decoding via [VideoToolbox](https://developer.apple.com/documentation/videotoolbox) |
| Storage | UBD virtual disks with discard support, ext2/3/4, EROFS, XFS, loop devices and FUSE |
| Networking | The Linux networking stack with external connectivity via [libslirp](https://gitlab.freedesktop.org/slirp/libslirp) |

## Build and development

This fork keeps the upstream Xcode project and scheme names. Follow the
[client build guide](../Andarium/README.md#build) to prepare the runtime
frameworks and system image. Open [Andarium.xcodeproj](../Andarium/Andarium.xcodeproj/)
in Xcode and select the `Andarium` scheme to build `Hyparium.app`.

The default build can use [prebuilt images from upstream releases](https://github.com/imxieyi/Kernarium/releases).
To build Android from source, follow the [image build guide](../android/lineage-24/README.md)
on an x86_64 Linux host that meets the [Android build requirements](https://source.android.com/docs/setup/start/requirements).

[Documentation map](README.md) · [Runtime architecture](architecture.md) · [Build and test workflows](testing.md) · [Contributor guide](../AGENTS.md)

## License

The project uses [GPL-2.0-or-later](../LICENSE) unless a file's SPDX identifier
specifies another license. See the [licensing guide](../LICENSES/README.md).
