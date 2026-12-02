# MAC 地址工具 / MAC Address Tool

临时修改并恢复 macOS 网卡 MAC 地址的小工具。  
A small macOS utility for temporarily changing a network interface’s MAC address and restoring it.

![应用图标 / App icon](Assets/AppIcon.png)

## 中文

### 安装

从 [Releases](https://github.com/Aoody743/MACAddressTool/releases) 下载最新的 DMG，打开后将 **MAC 地址工具** 拖入“应用程序”文件夹。发布的应用和 DMG 使用 Developer ID 签名，并通过 Apple 公证。

当前版本支持 Apple Silicon Mac，最低系统为 macOS 14，并在 macOS 15 上测试过。

### 使用

1. 选择网卡，输入完整的 MAC 地址。
2. 点击“应用”，并在系统提示时完成管理员授权。
3. 需要还原时，点击“恢复原地址”。

程序会记录第一次应用前读到的地址，退出后仍然可以恢复。修改 Wi-Fi 地址时会断开 Wi-Fi，程序不会主动连接任何网络。

地址作用于所选网卡，而不是某一个 Wi-Fi 网络。macOS 可能在切换网络或重启后重新设置该地址。

### 从源码构建

需要 Xcode 或命令行开发者工具：

```sh
bash build.sh
```

生成的应用位于 `build/MAC 地址工具.app`。默认构建使用本机临时签名。设置 `MAC_TOOL_SIGN_IDENTITY` 后，可以使用指定的 Developer ID Application 证书签名；公证需要另行提交。

## English

### Install

Download the latest DMG from [Releases](https://github.com/Aoody743/MACAddressTool/releases), open it, and drag **MAC 地址工具** into the Applications folder. Release builds and disk images are signed with a Developer ID certificate and notarized by Apple.

The current build runs on Apple Silicon Macs with macOS 14 or later. It has been tested on macOS 15.

### Use

1. Choose a network interface and enter a complete MAC address.
2. Click Apply and approve the administrator prompt when macOS asks.
3. Click Restore Original Address to put back the saved address.

The app remembers the address it read before the first change, so it can restore that address after quitting. Changing a Wi-Fi interface disconnects Wi-Fi. The app does not join any network on its own.

The address applies to the selected interface, not to one particular Wi-Fi network. macOS may set the address again after a network change or a restart.

### Build from source

Xcode or the Command Line Tools are required:

```sh
bash build.sh
```

The built app is `build/MAC 地址工具.app`. A local build is ad-hoc signed. Set `MAC_TOOL_SIGN_IDENTITY` to sign with a Developer ID Application certificate. Notarization is a separate step.
