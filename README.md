# MAC 地址工具

一个用于临时修改和恢复 macOS 网卡 MAC 地址的小工具。

![应用图标](Assets/AppIcon.png)

## 安装

从 [Releases](https://github.com/Aoody743/MACAddressTool/releases) 下载最新的 DMG，打开后将应用拖入“应用程序”文件夹。发布的应用和 DMG 使用 Developer ID 签名并通过 Apple 公证。

当前版本支持 Apple Silicon Mac，最低要求 macOS 14。已在 macOS 15 上测试。

## 使用

1. 选择要修改的网卡，输入完整 MAC 地址。
2. 点击“应用”，并在系统提示时进行管理员授权。
3. 需要还原时点击“恢复原地址”。

程序会记录第一次应用前读取到的地址，退出后仍可恢复。修改 Wi-Fi 地址时会断开 Wi-Fi，程序不会主动连接网络。

地址作用于所选网卡，并非针对某一个 Wi-Fi 网络。macOS 可能在切换网络或重启后重新设置地址。

## 从源码构建

需要 Xcode 或命令行开发者工具：

```sh
bash build.sh
```

生成的应用位于 `build/MAC 地址工具.app`。默认构建使用临时签名。设置 `MAC_TOOL_SIGN_IDENTITY` 后可以使用指定的 Developer ID Application 证书签名；公证需另行提交。
