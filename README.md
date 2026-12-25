<!-- SPDX-License-Identifier: GPL-2.0-or-later -->

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/Hyparium-Dark.png">
    <img src="docs/assets/Hyparium-Default.png" width="144" height="144" alt="Hyparium 标志，蓝色光环中的两层玻璃">
  </picture>
</p>

<h1 align="center">Hyparium</h1>

<p align="center">在 iPhone 和 iPad 上本地运行 Android，实验性支持小米澎湃 OS。</p>

<p align="center">
  <strong>简体中文</strong> · <a href="docs/README.en.md">English</a>
</p>

## 关于 Hyparium

Hyparium 是基于 Andarium 开发的独立 Android 客户端，使用 [Kernarium](https://github.com/imxieyi/Kernarium) 运行时。
Android 系统在设备本地运行。你可以创建多个虚拟机，每次运行一个。Hyparium 使用独立的应用沙盒，不会自动导入 Andarium 或 Kernarium 的虚拟磁盘。

**默认构建使用 [LineageOS 24（Android 17）](android/lineage-24/README.md)。**
小米澎湃 OS（HyperOS）支持仍处于实验阶段。仓库不附带澎湃 OS 镜像，开发者需自行准备[与客户端匹配的测试镜像](Andarium/README.md#hyperos-proof-images)。

在适配的澎湃 OS 镜像上，Hyparium 针对以下交互做了调整。

- **转屏与窗口缩放**　旋转设备时，Android 通过方向传感器切换横竖屏。调整窗口大小时，画面随窗口缩放，虚拟屏幕的物理分辨率保持不变。
- **触控与指针**　手指、鼠标和触控笔共用同一套坐标转换，转屏后仍能点中画面上的对应位置。
- **悬浮电源键**　按住时向 Android 发送长按事件。持续按住 12 秒后，Hyparium 会先松开按键，再询问是否正常关闭虚拟机。

[查看客户端源码](Andarium/) · [构建 Hyparium](Andarium/README.md#build) · [查看分层图标](Andarium/Andarium/Shared/Hyparium.icon/)

## 相关应用

| 应用 | 用途 | 入口 |
| --- | --- | --- |
| **Hyparium** | 本分支的 Android 客户端，重点适配澎湃 OS | [项目说明](Andarium/README.md) |
| **Andarium** | 上游 Android 客户端，已从 App Store 下架 | [上游源码](https://github.com/imxieyi/Kernarium/tree/main/Andarium) · [AltStore / SideStore 安装指南](https://kernarium.com/andarium/#install) |
| **Kernarium** | 面向开发者的通用客户端，可运行 Linux 发行版和 Android 来宾系统 | [项目说明](Kernarium/README.md) |

## 工作原理

Kernarium 将 [User-mode Linux](https://en.wikipedia.org/wiki/User-mode_Linux) 内核编译为原生 arm64 代码，链接到 iOS 运行时框架。
Linux 内核直接在设备上执行，用户空间程序由解释器或 JIT 执行。图形栈通过 [KosmicKrisp](https://docs.mesa3d.org/drivers/kosmickrisp.html) 将 Vulkan 调用转换为 Metal 调用。

除了 Android，Kernarium 还可以运行 Linux 桌面、Docker 容器和 Wine/Proton。下表概括了运行时的能力，具体支持取决于客户端、系统镜像和设备配置。

| 组件 | 支持范围 |
| --- | --- |
| 内核 | Linux 6.18 LTS、SMP、命名空间、SELinux |
| CPU | arm64、arm32、x86_64 指令，支持解释执行和 JIT |
| 图形 | Vulkan 1.4，通过 [Zink](https://docs.mesa3d.org/drivers/zink.html) 支持 OpenGL 4.6 和 OpenGL ES 3.2 |
| 视频 | 通过 [VideoToolbox](https://developer.apple.com/documentation/videotoolbox) 支持 H.264 和 HEVC 硬件编解码，以及 VP9 硬件解码 |
| 存储 | UBD 虚拟磁盘与空间回收，ext2/3/4、EROFS、XFS、loop 设备和 FUSE |
| 网络 | Linux 网络协议栈，通过 [libslirp](https://gitlab.freedesktop.org/slirp/libslirp) 访问外部网络 |

## 构建与开发

本分支沿用上游的工程名和 Scheme。按照[客户端构建指南](Andarium/README.md#build)准备运行时框架和系统镜像后，在 Xcode 中打开 [Andarium.xcodeproj](Andarium/Andarium.xcodeproj/)，选择 `Andarium` Scheme，生成的应用是 `Hyparium.app`。

构建默认系统时，可以使用[上游发布的预构建镜像](https://github.com/imxieyi/Kernarium/releases)。
如需从源码构建 Android 镜像，请在符合 [Android 构建要求](https://source.android.com/docs/setup/start/requirements)的 x86_64 Linux 主机上按[镜像构建指南](android/lineage-24/README.md)操作。

[文档索引](docs/README.md) · [运行时架构](docs/architecture.md) · [构建与测试](docs/testing.md) · [开发约定](AGENTS.md)

## 许可证

本项目采用 [GPL-2.0-or-later](LICENSE) 许可证。若文件中的 SPDX 标识另有规定，以该标识为准。详见[许可证说明](LICENSES/README.md)。
