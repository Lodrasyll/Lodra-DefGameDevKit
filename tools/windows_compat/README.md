# Windows 上的 Bob iOS 交叉打包兼容命令

Defold 1.13.1 的 `IOSBundler` 在生成未签名 IPA 的最后阶段调用 Unix `cp -r` 与 `zip -qr`。Windows 默认没有这两个命令，因此即使资源、Engine 和 `.app` 已经成功生成，Bob 仍会在包装 IPA 时失败。

本目录提供一个最小 C# 命令垫片，验证器会在系统临时目录中编译一次，并把同一程序以两个入口名运行：

- `cp.exe`：只接受 `cp -r <source> <destination>`；
- `zip.exe`：只接受 `zip -qr <output> <inputs...>`。

它通过 .NET `System.IO` 与 `System.IO.Compression` 实现 Bob 需要的固定行为，不是通用 Unix 命令替代品，不加入系统 PATH，也不进入 GameKit Library release ZIP。源码默认目标为 `net8.0`；验证器要求 .NET SDK 5 或更高版本，并且只在临时项目副本中把目标 major 调整为当前已安装 SDK，仓库源文件保持不变。GitHub Actions 明确安装并使用 .NET 8。验证器把源码复制到临时目录构建，因此仓库不会产生 `bin/`、`obj/` 或可执行文件。使用时追加：

```powershell
python tools/verify_library_consumer.py `
	--bob-classpath <Defold-Editor-JAR> `
	--java <Defold-Java> `
	--platform arm64-ios `
	--variant release `
	--build-only `
	--windows-ios-compat
```

这只能证明未签名 IPA 的交叉构建完成。签名、安装、生命周期、Metal、音频会话和存储仍必须在 macOS/iOS 真实目标上验证。
