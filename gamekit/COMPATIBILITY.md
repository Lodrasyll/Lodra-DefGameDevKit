# GameKit 兼容性矩阵

本矩阵记录证据，而不是愿望。状态“通过”表示对应构建/运行路径已被真实执行；“未验证”不能根据其他平台结果推断为通过。

## Engine 与工具

| 验证面 | 版本 | 状态 | 证据/限制 |
|---|---:|---|---|
| Defold Editor + Windows engine | 1.13.1 (`574678c`) | 通过 | Editor Build 返回 `success: true`、`issues: []`；Core/Foundation/Narrative/Presentation runtime suite 通过，Title scene 成为活动场景。 |
| Defold Bob + HTML5/WASM | 1.13.1 | 通过 | Debug `wasm-web` bundle 在 Chromium 中完整运行纵向切片与三档 FX profile；Engine/shader console 无 warning/error。 |
| 独立 Library 消费者 + Windows headless | 1.13.1 (`574678c`) | 通过 | 第二项目解析生成的 release ZIP 和三个显式 core 依赖，完成 build/bundle，在全新进程中执行 Foundation save fixture 并输出 runtime smoke marker。 |
| 独立 Library 消费者 + Windows debug/release | 1.13.1 (`574678c`) | 环境阻塞 | 两个 bundle 均能构建，但 Engine 在 Lua 执行前于 `script_crash.cpp` assertion。其他条件相同且**不含 GameKit**的 baseline 在两种 variant 中也复现，证明触发源不是 GameKit。 |
| 可选 Druid/Event native-extension 消费者 | 1.13.1 (`574678c`) | Build 通过 / Runtime 环境阻塞 | 独立消费者已显式解析 Event 21 与 Druid 1.2.6，并成功编译 `gamekit.ui.druid_adapter`。Custom headless engine 启动时仍在 GameKit Lua 之前遇到与 graphical baseline 相同的 assertion，因此不能把 build 结果冒充 runtime 证据。 |
| 独立 release-ZIP 跨目标 bundle | 1.13.1 (`574678c`) | Build 通过 | 同一 `1.0.0` 发布树已通过 `x86_64-linux`、`arm64-linux`、`x86_64-macos`、`arm64-macos`、`wasm-web`、Android arm64 AAB，以及 iOS x86_64/arm64 unsigned IPA。iOS 在 Windows 上只使用仓库内受限 `cp`/`zip` 兼容工具补足 Bob 1.13.1 的主机命令假设；目标 runtime 仍按平台分别列示。 |
| Editor Script API | 1.13.1 | 通过 | 已执行 command、lifecycle hook、preference、内存资源文本、十二条 HTTP route 和 `/openapi.json`。该 API 为 experimental，升级 Engine 后必须重测。 |
| Python 离线工具 | 契约：3.11+；实测：3.14.7 | 通过 | 十四项内容/package/API/benchmark-parser 单测通过；源码采用 Python 3.11 语言和标准库契约。 |

## 目标平台

| 平台 | Build | Runtime | 当前结论 |
|---|---|---|---|
| Windows x86_64 | 通过 | 部分通过 | Editor target 和独立 headless 消费者通过。Bob graphical debug/release 启动因 assertion 受环境阻塞；无 GameKit 时同样复现。 |
| HTML5 `wasm-web` | 通过 | 通过 | 已在 Chromium 证明兼容和 quality switching；受 VSync 限制的结果不是通用 GPU 基准。 |
| Linux x86_64/arm64 | 通过 | 未验证 | 两种架构的独立消费者 release bundle 均通过；当前没有 Linux runtime。 |
| macOS x86_64/arm64 | 通过 | 未验证 | 两种架构的独立消费者 release bundle 均通过；当前没有 macOS runtime。 |
| Android arm64 | 通过（AAB） | 未验证 | 独立消费者以 Bob 官方 `--bundle-format aab` 成功生成发布 AAB。当前 Windows 环境继续派生 Universal APK 时仍可能遇到 bundletool 临时 JAR `AccessDeniedException`；AAB build 通过不替代设备安装、生命周期、GPU、audio focus、safe area 和存储验证。 |
| iOS x86_64/arm64 | 通过（unsigned IPA） | 未验证 | 两种架构均完成 unsigned IPA。Windows 验证器在临时目录构建只支持 Bob 所需 `cp -r` 与 `zip -qr` 的受限兼容工具，不修改系统 PATH；签名、真实设备/模拟器 lifecycle、audio session、存储和 Metal 仍待验证。 |
| Console | 当前范围外 | 当前范围外 | 需要平台访问权限与单独兼容计划。 |

## 锁定依赖矩阵

Defold 不递归安装 Library Project 自身的依赖 URL。消费者必须显式列出 GameKit 和所需依赖：Lang、Orthographic、Tweener 构成已实测 core 集合；只有可选 Druid adapter 才需要 Event、Druid。仓库参考游戏声明全部五项。

| 依赖 | 版本 | GameKit 边界 | 替换规则 |
|---|---:|---|---|
| Defold Lang | 5 | `gamekit.localization.localization` | 只能在 localization facade 后替换；Story 只保存 key。 |
| Defold Event | 21 | 通过 Druid 间接使用 | 不暴露为 GameKit event bus API。 |
| Druid | 1.2.6 | GUI view code 中的 `gamekit.ui.druid_adapter` | UI 业务逻辑保持纯消息通信。 |
| Orthographic | 3.6.3 | `gamekit.camera.camera` 加 local bridge | 保留 GameKit state/ownership 契约。 |
| Defold Tweener | 6 | Sequence 内的 easing 计算 | Sequence 拥有时间、pause、skip 和 cancellation。 |

## Renderer 能力矩阵

| 能力 | Desktop | HTML5 | Mobile |
|---|---|---|---|
| 组件 tint/fade/grayscale/quantization/outline/dissolve/flash | 通过 | 通过 | 未验证 |
| Direct-backbuffer 回退 | 通过 | 通过 | 未验证 |
| 单 Render Target composite pass | 通过 | 通过 | 未验证 |
| Vignette/blur/glitch/chromatic/pixelation | 通过 | 通过 | 未验证 |
| 无阴影 ambient + 1/2/4 radial light | 通过 | 通过 | 未验证 |
| Shadow、occluder、normal map、HDR/PBR | 不支持 | 不支持 | 不支持 |

## 升级政策

Defold、依赖或 shader language 的版本变更，只会使可能受影响的矩阵行失效，而不是让整个矩阵失效。将某一行重新标为“通过”前，必须重跑对应 build、runtime、内容验证和 benchmark。新增测量必须记录精确 Engine commit、target、variant、分辨率和硬件。
