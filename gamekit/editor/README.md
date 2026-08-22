# GameKit Editor 工具

本目录是 Phase 5 的 Editor-only 生产层。`gamekit_tools.editor_script` 运行在 Defold Editor 的 Lua 5.2 环境，不会包含在游戏 runtime 中，runtime 也不需要它。`tools.lua` 保存确定性 ID、模板、Story/本地化校验逻辑，以便复用和测试。

## Editor 命令

修改 script 后先 Reload Editor Extension。随后 Project 菜单会出现：

- `GameKit: Create Narrative Scene Template`
- `GameKit: Create Character Template`
- `GameKit: Create Dialogue Template`
- `GameKit: Create Sprite Shader Material`
- `GameKit: Validate Story`
- `GameKit: Validate Assets`
- `GameKit: Check Missing Localization`
- `GameKit: Build Story Database`
- `GameKit: Generate ID`
- `GameKit: Show HTTP Bridge Session`
- `GameKit: Run Selected Scene (Target Stopped)`

创建命令使用带 timestamp 的稳定 ID，在已配置的固定项目目录中创建恰好一个 data-only Lua 资源，然后打开它供立即改名/编辑。`editor.create_resources()` 用于写新文件，不属于可撤销的 `editor.transact()` 操作；因此工具遇到已有路径会拒绝，并为每次创建打印审计记录。Validation 读取 Editor 内存中的 `text` 属性，所以未保存编辑也会参与校验。

Story 和 locale 输入被有意限制为“返回 table 的 data-only Lua 文件”。工具在空 environment 中编译它们：求值期间不能使用任意 global、Engine API 或 `require()`。

## 本地 HTTP Bridge

Editor 会在 console 打印 bridge base URL，以及每次 reload 都会更新的 session write token。任何 route 都不会返回 token。以下只读 validation/normalization endpoint 不需要 token：

```text
GET  /gamekit/status
POST /gamekit/validate_story
POST /gamekit/check_missing_localization
POST /gamekit/generate_id
POST /gamekit/validate_assets
```

JSON 示例：

```json
{"story_path":"/game/story/demo_story.lua","locale_path":"/game/locales/en.lua"}
```

```json
{"value":"Chapter 01 / Rooftop"}
```

创建 endpoint 要求 request header 中携带当前 editor-script session 打印的精确 `x-gamekit-token`：

```text
POST /gamekit/create_scene
POST /gamekit/create_character
POST /gamekit/create_dialogue
POST /gamekit/create_shader_material
POST /gamekit/build_story_database
POST /gamekit/build
POST /gamekit/test_scene
```

每个创建 route 接受 `{"id":"stable_snake_case_id"}`，并且只能写入由 project-scoped `gamekit_tools.content_root` preference 派生的 root：

| Endpoint | 资源 root |
|---|---|
| `create_scene` | `/game/story/` |
| `create_character` | `/game/characters/` |
| `create_dialogue` | `/game/dialogue/` |
| `create_shader_material` | `/game/shaders/`（原子创建 `.vp`、`.fp`、`.material`） |

`build_story_database` 扫描 `<content_root>/story/*.lua` 和 `<content_root>/dialogue/*.lua`，验证每个 Story、拒绝重复 ID，并按稳定 ID 顺序更新 `<content_root>/generated/story_database.lua`。已有 database 使用可撤销的 `editor.tx.set()` 更新；只有首次创建使用 `editor.create_resources()`。

`build` 首先执行与菜单/build hook 相同的 asset validation，然后调用当前 Editor 的标准 build command，并返回结构化 response。默认 layout 下，`test_scene` 接受 `{"collection_path":"/game/scene_a.collection"}`。选中文件必须是直接位于 `<content_root>/<stable_id>.collection` 的资源，而且 target hook 必须报告 `stopped`。命令会临时附加 `--config=<editor_scene_config>=<stable_id>`，启动已配置的正常 Bootstrap，并立刻恢复用户原有 Engine Arguments。宿主 Bootstrap 必须实现该 custom config 契约，启动全部 GameKit service，然后请求选中 Scene。工具有意拒绝强杀已有进程；使用前先关闭正在运行的游戏。

## 项目布局 Preference

Library 提供安全约定，但不再依赖本仓库的具体 demo 文件。所有值都是 project-scoped Editor preference；相关值会由 `GET /gamekit/status` 以规范化形式返回：

| Preference | 默认值 | 契约 |
|---|---|---|
| `gamekit_tools.content_root` | `/game` | 绝对宿主内容目录；创建与扫描 root 从它派生。 |
| `gamekit_tools.main_collection_path` | `/main/main.collection` | Validate Assets 检查的必需宿主 Bootstrap collection。 |
| `gamekit_tools.input_binding_path` | `/input/game.input_binding` | Validate Assets 检查的必需宿主 input binding。 |
| `gamekit_tools.default_story_id` | `demo_story` | 没有选中或提供 Story 资源时使用的稳定 ID。 |
| `gamekit_tools.default_locale_id` | `en` | 解析为 `<content_root>/locales/<id>.lua` 的稳定 ID。 |
| `gamekit_tools.editor_scene_config` | `gamekit.editor_scene` | 宿主 Bootstrap 用于 selected-scene launch 的 `category.setting` key。 |

已经认证的 Editor HTTP client 可以通过标准 `/prefs/{path}` API 更新这些值。GameKit 使用前会验证路径规范化、稳定 ID 和 config-key 形式。Request body 仍不能提供创建 root，因此 session-token 边界不能被用于任意路径写入。

Bridge 是本地开发接口，不是生产服务器或远程协作服务。Defold 将 Editor HTTP API 标记为 experimental。不要把 Editor port 暴露到受信任开发机器之外；Reload Editor Extension 可以使当前 write token 失效。当前 bridge 不提供 delete、overwrite、shell execution 或 arbitrary-path 操作。Session token 还会镜像到 encrypted project preference，使已经通过认证的 Editor `/eval` client 在 game console 被清空后仍可取回；任何 GameKit route 都不会返回它。

## Build Hook 与离线 CI

根 `/hooks.editor_script` 委托给 `gamekit.editor.hooks`。Editor build/bundle 会在编译前调用 `/gamekit/validate_assets`；Story、本地化、Character、scene-proxy 或必需资源数据无效时会中止。Target lifecycle hook 保护 Run Selected Scene，避免另一个 target 活动时产生虚假启动。Bob 不执行这些 Editor-only hook。

不依赖 Editor 的 CI 使用：

```text
python tools/validate_gamekit.py --json
python -m unittest discover -s tools -p "test_*.py" -v
```

Python 3.11-compatible validator 实现相同的 data-only Lua 子集，并检查 Story 结构/图/命令、本地化、Scene Proxy、Character asset、必需资源、重复 Story ID 和 Story Database 新鲜度。Runtime Narrative Validator 仍是实时行为的权威；CLI 是便携离线门禁。

## 范围边界

Phase 5 计划的首批 command、route、hook 和离线 validation 均已实现。菜单创建有意生成安全、带 timestamp 的 placeholder ID；需要精确 ID 的确定性自动化入口是经过认证的 HTTP 创建。丰富 modal form 和 node-graph Narrative Editor 属于以后可选的产品体验工作，不是 `GameKit v0.5` 前提。生成的 Sprite material 有意保持为简单 unlit/tinted `tile` material；高级组合 FX 继续由 `/gamekit/fx/` 拥有，3D/PBR 模板需要单独 schema 和 Renderer 决策。
