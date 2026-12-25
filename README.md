<!-- SPDX-License-Identifier: GPL-2.0-or-later -->

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/Hyparium-Dark.png">
    <img src="docs/assets/Hyparium-Default.png" width="144" height="144" alt="Hyparium 标志，蓝色光环中的两层玻璃">
  </picture>
</p>

<h1 align="center">Hyparium</h1>

<p align="center">在 iPhone 和 iPad 上本地运行小米澎湃 OS。</p>

<p align="center">
  <strong>简体中文</strong> · <a href="docs/README.en.md">English</a>
</p>

## 关于 Hyparium

**Hyparium 是一款内置小米澎湃 OS（Xiaomi HyperOS）的虚拟机应用。**
它基于 Andarium 开发，使用 [Kernarium](https://github.com/imxieyi/Kernarium) 运行时。系统镜像随应用一起打包，创建虚拟机时无需另外导入 ROM。

Hyparium 在独立的应用沙盒中管理虚拟磁盘。你可以创建多台虚拟机，每次运行一台。应用不会自动导入 Andarium 或 Kernarium 的虚拟磁盘。

## 为澎湃 OS 优化

后续开发将围绕澎湃 OS 的日常使用体验展开，优先改善应用切换时的响应速度、滚动流畅度和长时间运行的稳定性。目前已适配以下交互。

- **转屏与窗口缩放**　旋转设备时，Android 通过方向传感器切换横竖屏。调整窗口大小时，画面随窗口缩放，虚拟屏幕的物理分辨率保持不变。
- **触控与指针**　手指、鼠标和触控笔共用同一套坐标转换，转屏后仍能点中画面上的对应位置。
- **悬浮电源键**　按住时向 Android 发送长按事件。持续按住 12 秒后，Hyparium 会先松开按键，再询问是否正常关闭虚拟机。

[查看客户端源码](Andarium/) · [构建 Hyparium](Andarium/README.md#build) · [查看分层图标](Andarium/Andarium/Shared/Hyparium.icon/)

## 相关应用

| 应用 | 用途 | 入口 |
| --- | --- | --- |
| **Hyparium** | 内置小米澎湃 OS，针对 iPhone 和 iPad 优化 | [项目说明](Andarium/README.md) |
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

**构建时优先打包澎湃 OS。** 仓库保存[镜像校验清单](Andarium/Config/HyperOS.json)，系统镜像需在本地准备。请按[构建指南](Andarium/README.md#build)将适配好的澎湃 OS 镜像目录放在或链接到 `.build/hyperos-system`。

如果找不到澎湃 OS 系统盘，构建会自动回退到本地已验收的 LineageOS 24。也可以在 `xcodebuild` 命令中指定 `HYPARIUM_SYSTEM=lineageos`。每次只打包一个系统，所选镜像校验失败时会停止构建。

在 Xcode 中打开 [Andarium.xcodeproj](Andarium/Andarium.xcodeproj/)，选择 `Andarium` Scheme 构建 `Hyparium.app`。当前[澎湃 OS 镜像](Andarium/README.md#hyperos-proof-images)用于开发和测试，尚未通过 Release 或 AltStore 的归档验收。

[文档索引](docs/README.md) · [运行时架构](docs/architecture.md) · [构建与测试](docs/testing.md) · [开发约定](AGENTS.md)

## 许可证

本项目采用 [GPL-2.0-or-later](LICENSE) 许可证。若文件中的 SPDX 标识另有规定，以该标识为准。详见[许可证说明](LICENSES/README.md)。
