# GameKit Runtime

GameKit 是本 Defold 项目的可复用运行时层。完整架构和路线图见 `/DEFOLD_GAMEKIT_MASTER_PLAN.md`。

当前 package 发布线为 `1.0.0`，通过 `[library] include_dirs = gamekit` 导出。首次接入先读 `QUICKSTART.md`；把 `API.md` 作为公共模块契约；发布集成和日常维护查阅 `LIBRARY.md`、`COMPATIBILITY.md`、`BENCHMARKS.md`、`MIGRATING.md`、`TROUBLESHOOTING.md`。

## 当前实现

- `gamekit.core.app`：拥有应用状态，并协调 service、event、task、config 和 log。
- `gamekit.core.service`：解析依赖，按确定顺序执行 `init`、`start`、`update`，并反向执行 `shutdown`。
- `gamekit.core.event`：基于实例的 event bus，使用 subscription token，并支持分发期间安全移除。
- `gamekit.core.signal`：实例 event bus 的单通道 wrapper。
- `gamekit.core.task`：最小可取消 update-task runner。
- `gamekit.core.config`：实例配置存储。
- `gamekit.core.log`：带 scope 的运行时日志。
- `gamekit.game`：shared-state 应用 facade。`game.init()` 创建唯一活动 App；`game.shutdown()` 释放它。
- `gamekit.input.input`：设备动作规范化、逻辑动作、pressed 状态和 owner 跟踪的 LIFO 上下文栈：`gameplay`、`dialogue`、`menu`、`cutscene`、`debug`。
- `gamekit.localization.localization`：面向 GameKit 的本地化服务，底层使用锁定 release 的 Defold Lang 5；内容代码只接触 `text/format/has/set_language`。
- `gamekit.narrative.*`：Story loader、validator、context、可扩展 command registry、九种 core command、可恢复 runner、service facade 和 Scene command adapter。
- `gamekit.narrative.presentation_commands`：可选的 `audio`、`camera`、`sequence`、`interaction`、`fx` Story command；全部通过 Narrative signal 边界分发。
- `gamekit.presentation.transition`：Scene 事务使用的持久 GUI fade adapter。
- `gamekit.sequence.sequence`：确定性的 serial/parallel/call/wait/tween/custom timeline，支持 skip、owner cancellation、pause 和 exactly-once cleanup callback。
- `gamekit.audio.audio`：基于 Defold Sound component 的 clip registry、master/category 设置、mute、pause、fade、crossfade 和 owner cleanup。
- `gamekit.camera.camera`：位于 Orthographic 3.6.3 之上的 GameKit camera facade，带 collection-local bridge、camera state stack、move、zoom、follow、shake 和坐标转换。
- `gamekit.ui.screen`：与 owner-token Input Context 耦合的 modal Screen 栈；`gamekit.ui.druid_adapter` 把 Druid 限定在 GUI view code。
- `gamekit.interaction.interaction`：可复用 kind/instance registry，包含范围、优先级、可用性、激活和场景安全 component 注册。
- `gamekit.fx.fx`：语义化组件/屏幕 FX facade，包含 proxy-local material bridge、Sequence 所有的动画/取消、组合 Sprite shader、持久 GUI screen flash 和可组合 Render Target 后处理层。
- `gamekit.fx.postprocess`：经范围校验的 vignette、blur、glitch、chromatic aberration、pixelation 状态与动画，支持 owner cleanup、pause-aware time 和 low/medium/high 分辨率档位。
- `gamekit.fx.lighting`：无阴影 2D ambient 加 screen/world-space radial light registry，支持 priority/quality 选择、owner cleanup 和 Sequence 动画。
- `gamekit/render/*`：兼容默认 Render Script 行为的自定义脚本和一次 full-screen composite pass；后处理和光照不活动时直接绘制到 backbuffer。
- `gamekit.scene.scene`：Collection Proxy 场景状态机，带 last-request-wins 排队和 pause/resume 时间步控制。
- `gamekit.state.state`：权威 `global`、`scene`、`runtime` domain，支持点路径访问、变更事件和排除 runtime 的持久 snapshot。
- `gamekit.save.save`：版本化 slot 持久化，带 payload validation、migration、quick-save/load alias、metadata、A/B generation 和 write-after-read 验证。
- `gamekit.tests.core_test`：验证状态隔离、event、signal、task、依赖顺序、反向 shutdown、重复 service、依赖环和缺失依赖。
- `gamekit.tests.foundation_test`：验证 Input Context 所有权、持久/runtime 状态分离、Save generation、损坏回退、migration 和 future-version 拒绝。
- `gamekit.tests.narrative_test`：验证九种 command、校验失败、Choice 单次提交、pause/resume/skip、call stack、snapshot、restore 和即时循环保护。
- `gamekit.tests.presentation_test`：验证 Sequence 顺序/cancel/skip、Audio crossfade/设置、Camera stack/运动、Screen LIFO 所有权、Interaction 选择、组件 FX、后处理、quality profile、pause-aware glitch time 和 cleanup/error path。
- `gamekit.editor.*`、根 `hooks.editor_script` 与 `tools/validate_gamekit.py`：已完成 Phase 5 的 Editor-only 模板、稳定 ID、Story/本地化/资产校验、Story Database、Sprite Shader Material、build/test-scene、生命周期 hook、认证本地 HTTP 工具和离线 CI 门禁。详见 `gamekit/editor/README.md`；Editor script 不是 runtime service。

`game.project` 已显式使用 `/input/game.input_bindingc`。Keyboard 和 mouse binding 会发出相同逻辑动作：`confirm`、`cancel`、`interact`、`menu`、`skip`、`pause`、`debug`、`up`、`down`、`left`、`right`。

外部依赖均锁定 release：[Defold Lang 5](https://github.com/Insality/defold-lang/tree/5)、Defold Event 21 与 [Druid 1.2.6](https://github.com/Insality/druid/tree/1.2.6)、[Orthographic 3.6.3](https://github.com/britzl/defold-orthographic/tree/3.6.3)、[Defold Tweener 6](https://github.com/Insality/defold-tweener/tree/6)。每个依赖都位于 GameKit 边界之后。Input、State、Save、Scene、Screen、Sequence、Audio policy、Camera policy 和 Interaction 仍由 GameKit 自己拥有。

## 表现与交互 API

Demo 已包含真实的 Phase 3 纵向切片。按 `P` 打开 modal Pause screen；Pause 会冻结当前 Proxy world、State play-time、Narrative、Sequence 和 Camera 运动，同时保留 Menu input。Settings 可以静音或调整 master volume。Druid button 只存在于 GUI view，并把 intent message 返回 Bootstrap。

```lua
local game = require("gamekit.game")
local sequence = require("gamekit.sequence.sequence")

local audio_api = game.service("audio")
audio_api.play("ui_select", { owner = "inventory" })
audio_api.crossfade("music", "night_theme", 1.5)

local camera_api = game.service("camera")
local token = camera_api.push_state({ zoom = 1.2 }, "dialogue.closeup")
camera_api.shake(0.02, 0.25)
camera_api.pop_state(token, "dialogue.closeup")

local sequence_api = game.service("sequence")
sequence_api.play(sequence.serial({
	sequence.wait(0.1),
	sequence.tween(0, 1, 0.25, function(value)
		-- 通过注入的表现 adapter 应用这个语义值。
	end),
}), { owner = "scene.apartment" })
```

真实 Orthographic Game Object 包含 `camera_bridge.script`。Defold 禁止主 collection 中的 script 对 Proxy collection 里的对象调用 `go.set_position()`，因此 facade 会向 bridge 发送位置消息，并由自身保存权威逻辑 camera position。

Phase 4 FX 在同一个 `game.service("fx")` 边界后使用两条有意分开的路径。组件效果向 Proxy world 内的 `effect.script` 发送扁平语义 model，只有该 bridge 会为本地 Sprite 设置 constant。全屏效果把语义化 post/lighting model 发送给 `@render:`；自定义 Render Script 只在效果活动时捕获完整 world 和 GUI，然后通过一次 full-screen pass 合成 vignette、blur、glitch、chromatic aberration、pixelation 和轻量无阴影 2D 光照。光照支持 ambient color 加按优先级选择的 world/screen-space radial light，low/medium/high quality 分别限制为 1/2/4 盏灯。组合组件 material 支持 tint/fade、grayscale、palette-level quantization、outline、dissolve、flash；持久 GUI 提供无需 Render Target 的 screen flash。API、范围、合成顺序、Atlas 限制、quality tier、取消语义和 render-pipeline 回退见 [`gamekit/fx/README.md`](./fx/README.md)。

Interaction 对照片、NPC 和门使用同一种 registry 模型。场景 component 发布 `id`、`kind`、position、radius、priority、enabled；中央 service 选择范围内 priority 最高的候选，并调用已注册 kind behavior。场景清理会注销实例，service shutdown 也会清空 registry。

临时设置 `[gamekit] integration_test = 1` 可运行自动纵向切片回归。测试会驱动 New Game、Dialogue、Choice、表现命令、Scene B、Sequence、Pause/Settings、quick save、Title、Continue，然后输出 `[GameKit][Integration] vertical slice passed`。正常使用必须保持 `0`。

只有执行按需启用的 Phase 4 Renderer 基准时，才设置 `[gamekit] fx_benchmark = 1`。它会运行相同纵向切片，然后用 Defold Profiler counter 采样 direct-backbuffer、high/full-composite、low/full-composite。结果和精确条件见 [`gamekit/fx/README.md`](./fx/README.md)。正常使用保持 `0`。

使用隔离的 Library benchmark fixture 测量参考服务组合的初始化 CPU、Lua heap 增量和 process-memory 增量。锁定的 10 进程 Windows headless baseline、输出契约与限制见 `gamekit/BENCHMARKS.md`。正常 `game.project` 保持 `[gamekit] library_benchmark = 0`。

同一 FX benchmark 还以官方 Defold 1.13.1 `wasm-web` bundle 在真实 Chromium 的 1600×847 canvas 中通过。全部 GameKit 测试和纵向切片完成，自定义 WebGL shader 渲染没有 browser warning/error；low profile 使用 800×423 target 和一盏选中灯。Browser 被 VSync 限制在约 60 FPS，因此结果证明的是 HTML5 兼容和 quality switching，不是通用 GPU 性能；精确测量和限制见 FX README。

## Scene API

使用 `go_to`，不要使用 `goto`。`goto` 是 Defold runtime Lua grammar 的关键字，不能安全地作为点函数名使用。

```lua
local game = require("gamekit.game")

local scene_api = game.service("scene")
scene_api.go_to("scene_b")
```

当前 Bootstrap 通过 Gameplay 使用的同一个 Scene Registry 打开 Title scene。Title GUI 只负责表现：Bootstrap 把允许的逻辑动作转发给它，它则返回 `new_game` 或 `continue` intent message。Continue 会先恢复 State 和精确 Narrative cursor，再请求已记录场景；New Game 会重置所有 State domain、启动 Scene A 并打开 demo chapter。随后，chapter 的数据驱动 Scene command 会移动到 Scene B。

现在每次场景激活都以真实 fade-in 结束。切换活动场景执行 `fade out → unload → load → init/enable → fade in`；整个事务期间，Bootstrap 会把 `cutscene` Input Context 保持在 Gameplay 之上。Title scene 只在 fade-in 完成后压入 `menu`。

## Input API

Context 受 stack 所有权管理。普通代码必须弹出精确栈顶 token；子系统清理可以释放稳定 owner ID 拥有的全部 context。

```lua
local input = require("gamekit.input.input")

local input_state = input.new()
local token = input.push_context(input_state, input.CONTEXT.MENU, "pause_menu")
local recognized, dispatched = input.on_input(input_state, action_id, action)
input.pop_context(input_state, token, "pause_menu")
```

即使当前 context 阻止 dispatch，Bootstrap 仍会消费已识别动作。允许的动作会发出 `input.action`，payload 包含逻辑名称、当前 context 和原始 Defold action 数据。

## Narrative API

Story 是普通 Lua 数据。Loader 会把 command 名规范为小写。文本始终是 localization key；Runner 不包含最终文案。

```lua
local command_registry = require("gamekit.narrative.command_registry")
local commands = require("gamekit.narrative.commands")
local context = require("gamekit.narrative.context")
local story = require("gamekit.narrative.story")
local validator = require("gamekit.narrative.validator")

local registry_state = command_registry.new()
commands.register_all(registry_state)

local chapter = story.load({
	id = "chapter_one",
	entry = "intro",
	nodes = {
		intro = {
			{
				type = "say",
				speaker_id = "guide",
				text_key = "story.chapter_one.intro",
			},
			{ type = "end" },
		},
	},
})

local result = validator.validate(registry_state, chapter, {
	has_localization = function(text_key)
		return game.service("localization").has(text_key)
	end,
})
```

内置 command 为 `say`、`choice`、`set`、`if`、`jump`、`call`、`wait`、`signal`、`end`。Command 返回小型控制结果：`continue`、`jump`、`call`、`wait` 或 `end`，因此内置 Scene command 等扩展无需修改 Runner dispatch 即可注册。

Runner snapshot 包含 Story ID、node/command cursor、call stack、phase、wait descriptor、variable 和已提交 Choice。已提交 Choice 会先推进 cursor，再执行后续 effect；恢复之后的 checkpoint 因此不能重复提交。External wait 会保留稳定 ID 和 resume data——demo 在 Scene 事务中保存时，会知道 Narrative 继续前必须完成哪个 scene。

持久 Dialogue GUI 遵循与 Title 相同的分离原则：通过消息接收扁平 view-model，只返回 `advance`、`choose`、`skip` intent。它绝不 require Narrative、State、Scene 或 Localization 模块。

## State API

```lua
local state = require("gamekit.state.state")

local state_state = state.new()
state.set(state_state, state.DOMAIN.GLOBAL, "player.health", 10)
state.set(state_state, state.DOMAIN.SCENE, "scene_a.door_open", true)
state.set(state_state, state.DOMAIN.RUNTIME, "cursor.hover", "door")

local persistent = state.snapshot_persistent(state_state)
-- persistent 包含 global 和 scene；runtime 被有意省略。
```

`state.set()` 拒绝 `nil`；删除值时使用 `state.remove()`。恢复持久 snapshot 会把 runtime domain 重置为默认值。

## Save API 与失败模型

```lua
local save = require("gamekit.save.save")

local save_state = save.new({
	application_id = "my_game",
	current_version = 1,
	game_version = "1.0.0",
	validate_payload = function(payload)
		return type(payload.current_scene) == "string", "current_scene is required"
	end,
})

local saved, metadata_or_error = save.write(save_state, 1, payload)
local loaded_payload, loaded_metadata_or_error = save.load(save_state, 1)
```

每个 slot 在 generation `a` 和 `b` 之间交替。写入会选择不含最新健康 revision 的 generation，然后重新加载并验证。即使最新 generation 写入失败或损坏，之前 generation 仍可加载。高于 `current_version` 的存档会以 `future_version` 拒绝；旧版本要求每一个版本步都存在 migration function。

Engine 的 `sys.save()` 格式限制为 512 KB，并且每个 table 最多 65,536 行。GameKit 会捕获路径、读取、写入错误并返回明确失败字符串，不把 `sys.save()` 未记录的返回值当作成功标志。

## Service 契约

Service 是普通数据 table，不使用 metatable。Service 可以定义：

```lua
{
	name = "example",
	dependencies = { "another_service" },
	init = function(context) end,
	start = function(context) end,
	update = function(context, dt) end,
	shutdown = function(context) end,
	api = {},
}
```

不要依赖 Defold Game Object 顺序。Bootstrap 会显式启动 GameKit，Service Registry 会在调用生命周期 callback 前解析依赖。
