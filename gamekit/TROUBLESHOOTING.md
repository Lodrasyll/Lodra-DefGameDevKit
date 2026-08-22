# GameKit 故障排查

## 已 Fetch Library，但看不到 `/gamekit/`

- 确认 dependency URL 指向的 ZIP 在 archive root 包含 `game.project`。
- 确认 manifest 包含 `[library] include_dirs = gamekit`。
- 使用不可变 release archive，然后执行 **Project ▸ Fetch Libraries**。
- 检查是否有另一个依赖也导出同名 `gamekit` root；Defold 遇到 include-dir 名冲突时只保留最后一个依赖。
- 不要期待 `hooks.editor_script` 等根文件通过 Library 出现。Defold Library 只导出子目录。

## Fetch 后出现 broken resource reference

运行 `python tools/package_gamekit.py`。它的边界检查会拒绝指向宿主 `/game/`、`/main/`、`/input/`、`/assets/` 的导出 Proto 资源。允许的外部 root 只包括 Defold built-in 和 GameKit 锁定依赖。

如果错误来自宿主内容，把依赖媒体的 definition 移入宿主命名空间，只在 `/gamekit/` 保留通用 adapter/material。

## `require("gamekit...")` 失败

- 验证点分 module path 和括号；不要使用前导 `/`。
- Dependency URL 变化后重新 Fetch Libraries。
- 先检查 `gamekit.version.STRING`，区分“依赖缺失”和“模块改名”。
- 如果模块使用 adapter dependency，确认对应精确锁定依赖也已经 resolve。

## Build hook 没有执行

Library command 会自动发现，但 Defold 有意不从依赖自动安装根 lifecycle hook。创建消费者的 `/hooks.editor_script`：

```lua
return require("gamekit.editor.hooks")
```

多个 Library 都有 hook 时，在同一个根文件中显式组合 callback 并定义失败顺序。Bob 永远不运行 Editor-only hook；CI 必须单独调用离线 validator。

## Editor route 返回 403

Write/build/test route 要求当前 extension session 输出的 `x-gamekit-token`。在本机使用 **GameKit: Show HTTP Bridge Session** 查看。Reload extension 会轮换 token。只读 validation route 不要求 token。

标准 Editor `/eval` bearer token 与 GameKit session token 属于不同信任边界。绝不能把任一 port/token 暴露到不可信网络。

## Editor route 返回 422

JSON response 包含可操作错误。常见原因：

- ID 不稳定，必须符合小写 snake_case；
- target path 重复，创建操作绝不覆盖；
- Story 或 locale 不是 data-only Lua；
- 缺失 localization key 或 Story target；
- 运行选中 scene 前，target process 没有明确处于 stopped；
- 某项 `gamekit_tools.*` layout preference 没有规范化。

调用 write route 前，先使用只读 route 验证。

## Validate Assets 查错目录

查看 `GET /gamekit/status`。按照 `editor/README.md` 修改 project-scoped Editor preference。创建 root 从 `gamekit_tools.content_root` 派生，不能由 HTTP request body 覆盖。

## Scene transition 卡住

- 确保每个 scene ID 都映射到真实 Collection Proxy URL。
- 把 Proxy lifecycle message 连同原始 sender 转发给 `scene.on_message()`。
- 把持久 transition GUI 保存在 Bootstrap collection。
- 不要在 Scene service 外 unload Proxy。
- 如果宿主 callback 在 cleanup 前失败，检查是否遗留旧 Input Context owner。

## Dialogue 接受两次输入或永不恢复

- GUI script 只能发送 intent message，不能直接 require Narrative。
- Choice 会在副作用前提交并推进。Restore 后不要再次提交同一个 option。
- 验证当前 Input Context（`dialogue` 对比 `gameplay/menu/cutscene`）和 owner token。
- 检查 Narrative snapshot phase/wait descriptor 和稳定 external wait ID。

## Save load 失败

第二返回值会说明失败类型：`not_found`、`corrupt`、`future_version`、validation/migration error 等。诊断期间保留 A/B 两个 generation。最新 generation 损坏时应回退之前的健康 revision；future schema 必须继续拒绝。

不要把 `sys.save()` 当作返回成功 boolean——官方 API 没有记录返回值。GameKit 通过受保护 I/O 加 write-after-read validation 判断成功。

## Camera 在 Proxy world 中不移动

主 collection 内的 script 不能直接修改另一个 Proxy collection 中的 Game Object。在 Orthographic camera 旁添加 local `/gamekit/camera/camera_bridge.script` component，并把它的 collection-local URL 注册到 facade。

## FX target 没有视觉变化

- 目标 Sprite 需要 `/gamekit/fx/gamekit_sprite.material` 和 local `/gamekit/fx/effect.script` bridge。
- 应用语义 FX 前先注册 target。
- Outline 需要透明 Atlas padding 和正确 texel-step 值。
- 不同 per-component constant 会拆分 batch；高成本 variant 只用于选中角色。

## 后处理或光照没有出现

- 配置 `/gamekit/render/gamekit.renderc`，并持久实例化 `/gamekit/render/postprocess.go`。
- 保持 `gamekit_post` material tag 与默认 camera/world/GUI predicate 不变。
- 检查 effect/lighting amount 是否非零。零值会有意绕过 Render Target。
- 当前 pass 影响完整合成的 world 加 GUI；分离 UI 需要 Renderer ADR 和回归测试。

## 新设备性能更差

不要外推 Windows/Chromium 参考数字。先使用 low profile，关闭 blur/chromatic sampling，减少不同 Sprite constant 和选中 light，然后用 Defold runtime/resource profiler 测量真实目标。每次比较都记录 Engine version、variant、分辨率、硬件和 scene load。
