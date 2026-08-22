# GameKit 更新日志

GameKit 的重要变更均记录于此。发布版本遵循[语义化版本](https://semver.org/lang/zh-CN/)。从 `1.0.0` 开始，公共 API 或持久化数据的不兼容变更必须提升 major 版本；同一 major 发布线保持向后兼容。

## [未发布]

### 计划

- 扩展 Linux、macOS、Android 与 iOS 的真实目标 Runtime 证据；未验证平台不会从交叉构建结果推断为通过。
- 继续调查 Defold 1.13.1 本机 graphical/custom-engine 在首个 Lua marker 前发生的环境级 assertion。

### 变更

- 发布后的本机独立消费工作区统一为仓库外的 `E:\EmptyProJTest`；仓库 CI 改为临时生成同契约的消费者，不再要求仓库包含第二个项目。
- 文档与发布自动化统一采用实际的无 `v` 标签 `1.0.0`，并记录公开资产的下载、哈希、独立构建与 fresh-process Runtime 证据。

## [1.0.0] - 2026-08-23

### 新增

- 将既有 33 个公共/SPI 模块、259 个导出符号冻结为整个 `1.x` major 发布线的兼容基线。
- 发布归档现在包含仓库所有者选择的 MIT `LICENSE.md`；第三方声明继续保留五项锁定依赖与 Robert Penner BSD 原文。
- 打包门禁现在同时校验 `M.MAJOR/MINOR/PATCH/STRING`、API major、根许可证唯一性、版本元数据、诊断默认值和 Library 资源边界。
- 增加许可证缺失、许可证归档和 API 发布线漂移的自动回归测试。
- 增加 GitHub Actions 验证与 tag 发布工作流；发布任务从源码读取版本、记录 SHA-256，并在创建不可变 Release 前执行离线、独立消费者、可选 UI、包体和跨目标门禁。
- 增加 Windows 主机专用、临时作用域的 iOS `cp -r`/`zip -qr` 兼容工具，使 Bob 1.13.1 能生成 x86_64/arm64 unsigned IPA，而不修改系统 PATH。

### 变更

- Package 版本从 `0.6.0` 提升为 `1.0.0`；`gamekit.version.is_compatible(1, 0)` 成为 1.x 消费者兼容检查。
- 独立消费者、最小包体探针、基准样例、安装说明和迁移指南全部切换到 `1.0.0` 契约。

### 兼容性

- 1.0 不删除或重命名 `0.6.0` 已记录的公共 API；Save schema 仍为 `1`，无需存档迁移。
- Windows Editor、Windows x86_64 headless 独立消费者与 HTML5/WASM 保持已验证支持；其余平台状态以 `gamekit/COMPATIBILITY.md` 为准，未验证不等于失败或支持。
- 同一 1.0 发布树的 release build-only 已通过 Linux x86_64/arm64、macOS x86_64/arm64、HTML5/WASM、Android arm64 AAB 与 iOS x86_64/arm64 unsigned IPA；移动端 runtime、签名与设备能力仍为独立门禁。

## [0.6.0] - 2026-08-22

### 新增

- 通过 `[library] include_dirs = gamekit` 导出 Defold Library Project。
- 可在运行时读取的 `gamekit.version` 契约，包含语义版本字段与 API level。
- 确定性发布归档构建器和隔离的 Library 消费者验收 fixture。
- 公共/私有资源边界文档以及发布、升级政策。
- 覆盖迁移、备份回退与未来版本拒绝的跨版本存档 envelope fixture。
- 第三方依赖/许可证清单与发布元数据一致性门禁。
- 独立 release-URL 消费者和 10 进程 Library 组合基准工具。
- 机器可读的 `0.6.x` 公共 API baseline 和打包门禁，覆盖 33 个模块、259 个导出符号。
- 带独立构建和运行 marker 的最小空白消费者编译包体 A/B 验证器。
- 独立消费者验证器的 `--platform/--build-only` 支持；Linux x86_64/arm64、macOS x86_64/arm64 和 `wasm-web` release bundle 已成功构建。

### 变更

- 将仅供演示使用的 Sound 与角色资源从 `/gamekit/` 移至 `/game/`，保证每个导出的 Defold 资源只位于共享层级内，或只引用 Defold built-in 资源。
- 声明项目版本 `0.6.0`，并将 `/gamekit/` 设为唯一导出的顶层命名空间。
- 记录并实证 Defold 的显式消费者依赖契约：核心需要三个 Library；只有可选 UI adapter 才额外需要 Event/Druid。

### 兼容性

- 保留 v0.1—v0.5 引入的公共运行时模块名称。
- Save schema 仍为版本 `1`；本次发布不要求数据迁移。
- 根 `hooks.editor_script` 仍由消费者拥有。Library 用户可以在自己的根 hook 文件中组合 `gamekit.editor.hooks`。
- Windows x86_64 headless 消费者运行、v1→v3 存档迁移/损坏/未来版本 fixture 和 13 服务基准均在全新进程中通过；graphical/custom native-engine 启动仍因 Lua 执行前的 Defold assertion 而未验证。

## [0.5.0] - 2026-08-22

### 新增

- Editor 模板、Story/本地化/资产校验、确定性 Story Database 生成和 Sprite Shader Material 生成。
- token 保护的本地 HTTP bridge、标准 Editor Build 和选定场景运行。
- build/bundle 生命周期 hook 和离线 Python 验证门禁。

## [0.4.0] - 2026-08-22

### 新增

- 组合式组件 FX shader、按需启用的单 Render Target 后处理管线和无阴影 2D 光照。
- Windows 桌面与 HTML5/WASM 的兼容性和性能验证。

## [0.3.0] - 2026-08-22

### 新增

- Sequence、Audio、Camera、Screen、Interaction 与表现命令系统。
- 从 Title 到 Gameplay 的完整纵向切片，包含 Pause、Settings、quick save 和 Continue。

## [0.2.0] - 2026-08-22

### 新增

- 数据驱动 Narrative runner、校验、可恢复 snapshot 和持久 Dialogue 表现。

## [0.1.0] - 2026-08-22

### 新增

- Core 服务生命周期、事件、任务、输入上下文、状态、A/B 存档 generation、场景切换和转场。
