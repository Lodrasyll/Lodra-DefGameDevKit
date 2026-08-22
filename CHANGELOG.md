# GameKit 更新日志

GameKit 的重要变更均记录于此。发布版本遵循[语义化版本](https://semver.org/lang/zh-CN/)。在 `1.0.0` 之前，minor 版本可以包含已明确记录的公共 API 破坏性变更；patch 版本在同一 minor 发布线内保持向后兼容。

## [未发布]

### 计划

- 完成 Phase 6 剩余的 graphical/custom-engine/移动端兼容矩阵。
- 在 `1.0.0` 前发布不可变 release URL，并加入仓库所有者选定的 GameKit 许可证。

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
