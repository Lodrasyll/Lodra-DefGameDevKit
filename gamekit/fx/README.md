# GameKit FX

`gamekit.fx.fx` 是组件效果与全屏效果的语义表现层。游戏内容只调用效果名和参数；只有 collection-local bridge 知道 Sprite material constant 名，只有 Render Script 拥有 Render Target 和后处理 constant。

## 范围与架构

组件 material 在一个 Sprite shader 中组合 `tint/fade`、`grayscale`、palette-level quantization、`outline`、`dissolve`、组件 `flash`。全屏 `screen_flash` 使用独立持久 GUI node。第二条路径在一次 Render Target composite pass 中组合 `vignette`、`blur`、`glitch`、`chromatic` aberration、`pixelate` 和轻量无阴影 2D 光照。光照提供 ambient color 和按优先级选择的 radial light；shadow map、normal map、occluder 明确不属于当前 baseline。

```text
Narrative / 游戏内容
        |
        v
game.service("fx") -----> Sequence（dt、pause、owner cancellation）
        |                           |
        | 语义 model                | 标量动画
        v                           v
main Bootstrap -- msg.post --> proxy-local effect.script
                                      |
                                      v
                            Sprite material constant

game.service("fx").flash_screen() --> 持久 Transition GUI flash node

game.service("fx").post_set()/post_play()/lighting_set()/light_register()
        |
        | 扁平语义 post model
        v
      @render: gamekit.render_script
        |                         不活动：scene ----------------> backbuffer
        | 活动
        +--> scene + GUI --> 一个 RGBA/depth/stencil Render Target
                                  |
                                  v
                         一次 full-screen composite pass
                                  |
                                  v
                              backbuffer
```

组件 bridge 是必需的，因为主 collection 内的 script 不能直接操作 Collection Proxy world 中的 component。它注册稳定 `effect_id`，接收扁平 model message，并在本地调用 `go.set()`。后处理层则向 Engine render socket 发送消息。游戏内容绝不创建、缩放、绑定或删除 Render Target。

## 公共 API

```lua
local game = require("gamekit.game")

local fx_api = game.service("fx")
local target_id = hash("scene_b_character")

fx_api.set(target_id, {
	tint = vmath.vector4(0.9, 0.8, 1, 1),
	grayscale = 0.25,
	palette = 0.4,
	palette_levels = 5,
	outline = 1,
	outline_width = 1,
	outline_color = vmath.vector4(0.1, 0.05, 0.2, 1),
})

local handle = fx_api.play(target_id, "dissolve", {
	from = 1,
	to = 0,
	duration = 0.4,
	easing = "inoutquad",
	owner = "scene.scene_b",
	softness = 0.04,
	scale = 12,
	color = vmath.vector4(1, 0.35, 0.05, 0.08),
})

fx_api.play(target_id, "flash", {
	amount = 1,
	duration = 0.12,
	color = vmath.vector4(1, 1, 1, 1),
	owner = "combat.hit",
})

fx_api.flash_screen(vmath.vector4(0.85, 0.92, 1, 1), 0.12)

fx_api.post_set({
	vignette = 0.35,
	vignette_softness = 0.4,
	vignette_color = vmath.vector4(0.01, 0.02, 0.05, 1),
})

fx_api.post_play("chromatic", {
	from = 0.7,
	to = 0,
	duration = 0.25,
	offset = 3,
	owner = "scene.scene_b",
})

fx_api.post_play("glitch", {
	to = 0.45,
	duration = 0.12,
	bands = 30,
	speed = 16,
	owner = "narrative.signal_break",
})

fx_api.light_register(hash("magic_lamp"), {
	space = "world",
	position = vmath.vector3(480, 330, 0),
	radius = 260,
	color = vmath.vector4(0.55, 0.68, 1, 1),
	intensity = 1.35,
	falloff = 1.8,
	priority = 10,
	owner = "scene.scene_b",
})

fx_api.lighting_set({
	amount = 1,
	ambient_color = vmath.vector4(0.3, 0.35, 0.5, 1),
	ambient_intensity = 0.38,
})

fx_api.lighting_play({
	from = 0,
	to = 0.72,
	duration = 0.36,
	owner = "scene.scene_b",
})

fx_api.set_quality("medium")
fx_api.cancel_owner("scene.scene_b")
fx_api.post_clear()
fx_api.lighting_clear()
fx_api.clear(target_id)
```

`play()` 返回底层 Sequence handle。可动画 effect ID 为 `fade`、`grayscale`、`palette`、`outline`、`dissolve`、`flash`。除 flash 外，被取消的动画会恢复动画前捕获的完整 target model，除非设置 `restore_on_cancel = false`；组件 flash 取消时始终恢复 snapshot，正常完成时归零。

`post_play()` 也返回 Sequence handle。Effect ID 为 `vignette`、`blur`、`glitch`、`chromatic`、`pixelate`。完成后保留请求的最终值；owner cancellation 会恢复动画前完整 post model，除非设置 `restore_on_cancel = false`。`cancel_owner()` 会取消使用同一语义 owner 的组件与后处理动画。`post_clear()` 取消全部活动 post animation 并恢复默认值。`post_model()` 返回供工具/测试使用的防御性副本，不是可直接修改的 table。

注册通常由 `effect.script` 自动完成。Framework/Bootstrap 集成也可以通过 service API 调用 `register`、`unregister`、`model`。正常游玩期间，游戏内容不应注册 bridge 或读取 `model()`。

## 组件参数

| 参数 | 默认值 | 合法范围 | 含义 |
|---|---:|---:|---|
| `tint` | `(1,1,1,1)` | vector4 | RGB 着色，以及 alpha／淡入淡出强度 |
| `grayscale` | `0` | `0..1` | 从原始颜色混合到灰度亮度 |
| `palette` | `0` | `0..1` | 混合到逐 RGB 通道的色阶量化结果 |
| `palette_levels` / `levels` | `4` | `2..32` | 每个 RGB 通道保留的色阶数 |
| `outline` | `0` | `0..1` | 描边不透明度 |
| `outline_width` / `width` | `1` | `0..4` | 以纹素步长计算的采样半径 |
| `outline_color` | 深紫色 | vector4 | 预乘 Alpha 的描边源颜色与不透明度 |
| `dissolve` | `0` | `0..1` | `0` 完全可见，`1` 完全溶解 |
| `dissolve_softness` / `softness` | `0.04` | `0.0001..0.5` | 溶解阈值边缘的柔化宽度 |
| `dissolve_scale` / `scale` | `12` | `1..64` | 程序化溶解图案的密度 |
| `dissolve_color` / `color` | 橙色 | vector4 | RGB 保存边缘颜色；Alpha 保存边缘宽度 |
| `flash` / `amount` | `0` | `0..1` | 组件闪白颜色的混合强度 |
| `flash_color` / `color` | 白色 | vector4 | 组件闪白所用颜色 |

当前 `palette` 效果是确定性 RGB level quantization，不是 texture-LUT palette remap。精心设计的颜色 LUT 需要额外 sampler 和匹配 Atlas frame metadata；应作为独立效果契约加入，不能静默改变现有语义。

### 后处理参数

| 效果/参数 | 默认值 | 合法范围 | 含义 |
|---|---:|---:|---|
| `vignette` | `0` | `0..1` | 画面边缘变暗的混合强度 |
| `vignette_softness` / `softness` | `0.45` | `0.01..1` | 径向过渡区域的宽度 |
| `vignette_color` / `color` | 近黑蓝色 | vector4 | 画面边缘的目标颜色 |
| `blur` | `0` | `0..1` | 原图与九次采样模糊结果的混合强度 |
| `blur_radius` / `radius` | `1.5` | `0..4` | 以后处理渲染目标纹素计算的采样半径 |
| `glitch` | `0` | `0..1` | 水平扫描条带错位的强度 |
| `glitch_bands` / `bands` | `24` | `4..128` | 可独立启停的水平条带数量 |
| `glitch_speed` / `speed` | `12` | `0.1..60` | 程序化故障图案每秒更新次数 |
| `chromatic` | `0` | `0..1` | 红、蓝颜色通道分离的强度 |
| `chromatic_offset` / `offset` | `2` | `0..8` | 以后处理渲染目标纹素计算的最大通道偏移 |
| `pixelate` | `0` | `0..1` | 从原始 UV 到量化 UV 的混合强度 |
| `pixel_size` / `size` | `6` | `1..64` | 以后处理渲染目标像素计算的色块大小 |
| `quality` | `high` | `low/medium/high` | 渲染目标缩放比例：`0.5/0.75/1.0` |

`set_quality()` 改变 Render Target 分辨率档位，不改变 Gameplay 坐标。Resize 或 quality change 只会按所需尺寸删除并重建后处理 target。只有 post model 活动、glitch 非零且 FX service 没有 paused 时，glitch time 才会前进。

### 2D 光照参数与坐标契约

Lighting 有意定位为无阴影美术指导层，而不是物理光照 Engine。公共操作为 `light_register`、`light_set`、`light_unregister`、`lighting_set`、`lighting_play`、`lighting_model`、`lighting_clear`。

| 参数 | 默认值 | 合法范围 | 含义 |
|---|---:|---:|---|
| environment `amount` | `0` | `0..1` | 从原始画面到光照结果的混合强度 |
| `ambient_color` | 白色 | vector4 | 点光源范围外区域的 RGB 颜色乘数 |
| `ambient_intensity` | `0.25` | `0..4` | 环境光乘数强度 |
| light `space` | `world` | `world/screen` | 坐标转换模式 |
| `position` | 中心 | vector3 | 世界坐标单位，或规范化视口坐标 `(0..1, 0..1)` |
| `radius` | `0.25` | 正数 | `world` 模式使用世界坐标单位；`screen` 模式使用视口高度的比例 |
| `color` | 白色 | vector4 | 点光源的 RGB 颜色 |
| `intensity` | `1` | `0..4` | 点光源的颜色乘数强度 |
| `falloff` | `2` | `0.1..8` | 径向衰减指数 |
| `priority` | `0` | number | 数值越高，越优先保留在当前画质档位的灯光上限内 |
| `enabled` | `true` | boolean | 无需注销即可暂时停用一盏灯 |
| `owner` | 无 | string | 调用 `cancel_owner()` 时一并移除的场景／内容所有者 |

每个活动帧都会通过注入的 Camera facade 转换 world light。Radius 通过转换中心和 world-X offset 投影，再按 viewport height 规范化；因此能跟随 Orthographic move/zoom。Screen light 直接使用左下角为原点的 normalized viewport coordinate。Priority 相同时，以稳定注册顺序打破平局。

当前 quality 契约：`low` 最多选择一盏灯，`medium` 两盏，`high` 四盏。额外 enabled light 保持注册，但不会进入 shader。`lighting_play()` 只动画 global amount，使用与其他效果相同的 Sequence pause/owner/cancel-restore 语义。`cancel_owner()` 还会移除该 owner 注册的 light。

## 合成顺序

组合组件 shader 具有固定顺序：

1. 读取 premultiplied Sprite texel，并恢复 straight RGB。
2. 应用 grayscale。
3. 应用 palette-level quantization。
4. 构建 alpha-neighbor outline，并合成选定颜色。
5. 应用组件 flash。
6. 应用 procedural dissolve 与 edge color。
7. 应用 premultiplied tint 和 fade alpha。

该顺序让 fade 成为最终组件控制；outline color 不受 grayscale/palette 影响；dissolve 会同时移除 Sprite 和 outline。

后处理 shader 也有固定的单 pass 顺序：

1. 为 pixelation 量化 UV。
2. 应用 procedural horizontal glitch displacement。
3. 采样 source，并按需计算 nine-tap blur。
4. 偏移红/蓝采样，实现 chromatic aberration。
5. 乘以 ambient 加 aspect-correct radial light，并按 global lighting amount 混合。
6. 在屏幕边缘合成 aspect-correct vignette color。

全部后处理和光照共享一个 scene sampler 与一次 full-screen draw。Conditional branch 避免不需要的 blur neighbor read、chromatic side read 和 light calculation。当前 pass 会一起捕获 world、particle、debug geometry、GUI、debug text，因此后处理和光照会有意影响完整呈现 frame。Composition 活动时，持久 screen flash 会被绘入捕获的 GUI。

## Atlas 与 Outline 限制

Outline 会采样四个邻近 Atlas texel，且无法扩展 Sprite geometry。因此 source image 需要在自身 Sprite rectangle 内有透明 padding。`effect.script` 暴露 `texel_step_x`、`texel_step_y`；将它们设为编译后 Atlas page 尺寸的倒数。Demo 使用单张 128×128 image，两个轴默认都是 `1/128`。

Production Atlas 必须：

- 为最大支持 outline width 提供足够透明 padding/extrusion；
- 让无关 image 与 outline sampling radius 保持足够距离；
- 编译 page 不是 128×128 时，覆盖两个 texel-step property；
- 无法保证 padding metadata 时，mobile/low-quality 回退使用 width `0`。

## 性能与 Batching

当前 baseline 已建立确定性成本类别、功能 quality profile，以及 Desktop/HTML5 frame-time 实测证据。这些测量满足 Phase 4 实现退出条件，但不是低端 Mobile 性能声明。

- Outline 关闭时，shader 执行一次 texture sample，只使用 arithmetic/procedural noise；coherent uniform branch 会跳过四个 neighbor sample。
- Outline 开启时，每 fragment 执行五次 texture sample。
- 不同值的 per-component material constant 会拆分 Defold batch，并可能增加 draw call。效果应集中用于重要角色与 interactable，不应用于每个装饰 tile。
- Low tier：tint/fade、grayscale、palette quantization、component flash；强制 outline 为零；可降低 dissolve scale。
- Medium tier：dissolve，以及选中角色的一像素 outline。
- High tier：选中大角色最多四像素 outline，前提是 overdraw 已测量。
- Screen flash 是一次 GUI box animation，单独使用不需要 Render Target。
- 五种 post amount 与 lighting amount 全为零时，Render Script 把 scene/GUI 直接绘制到 backbuffer，不发出 full-screen composite draw。
- Render Target 即使不活动也会分配以供复用。`960x640` high profile 包含 RGBA color surface 加 depth/stencil；low、medium 分别使用 high 像素数的 25%、56.25%。精确内存依赖 backend format，不能只根据该估算宣称。
- 活动 pass 通常采样 scene 一次；blur 把对应部分提高到九次，chromatic 再增加两次 channel sample。Glitch、pixelation、vignette 除已需要的 source sample 外只使用算术。
- Low tier 使用 half-resolution target，应关闭 blur 或只短时使用；medium 使用 3/4 分辨率；high 使用完整 window 分辨率。Pixelation 天然适合低 target resolution；小 UI 文本和 chromatic offset 必须目视复核。
- Lighting 不增加 texture read。Low/medium/high tier 最多增加 1/2/4 次 radial distance、power、color 计算；不分配 shadow map、normal map 或 occlusion buffer。

两个 shader path 都使用 `#version 140`、uniform block、现代 `in/out` 和 `texture()`；post shader 使用一个 sampler。Desktop、HTML5 build/runtime validation 与 low/medium/high 语义 profile test 均已通过。如果产品面向低端 Mobile，仍需收集真实设备测量；不要把该发布证据与 Framework 实现完成度混为一谈。

### 可重现 Desktop 基准

设置 `[gamekit] fx_benchmark = 1`，通过 Defold Editor 构建。按需启用的 runner 先完成正常纵向切片，保证 Scene B、Camera、GUI、Proxy lifecycle 都是真实状态，再执行三个 profile。每档预热 90 帧、采样 180 帧，记录 process CPU/memory，并调用 `profiler.dump_frame()` 获取 Defold Engine scope/counter。结束后清理全部 benchmark effect。非基准运行保持设置为 `0`。

记录于 2026-08-22：Defold Engine 1.13.1、Windows 10 Pro 10.0.19045、AMD Ryzen 7 3700X、NVIDIA GeForce RTX 3060 Ti driver 32.0.15.8129、960×640 window：

| Profile | Target | 效果 | Light | 平均 dt / FPS | 最大 dt / 最差 FPS | Defold dump frame | Draw call | Working set |
|---|---:|---|---:|---:|---:|---:|---:|---:|
| `baseline_direct` | direct 960×640 backbuffer | 无 | 0 | 0.679 ms / 1472.10 | 2.396 ms / 417.36 | 0.712 ms | 1 | 317.11 MB |
| `high_full` | 960×640 | vignette + 9-tap blur + glitch + chromatic + pixelate + lighting | 4 | 0.816 ms / 1225.15 | 3.084 ms / 324.25 | 0.634 ms | 2 | 317.14 MB |
| `low_full` | 480×320 | 相同语义效果 | 1 | 0.808 ms / 1237.40 | 2.597 ms / 385.06 | 0.640 ms | 2 | 317.18 MB |

三个 profile 的 process CPU sample 都为 `0.05`。该 OS sample 和亚毫秒无上限 frame interval 只作为本机比较证据，不代表通用能力。Demo scene 有意保持轻量；driver command submission 可能异步；单个 dump frame 不是 percentile distribution；working-set 变化小于 process/allocation noise。可靠架构结论是：不活动 composition 保持一次 draw call；活动 composition 只增加一次 draw call；quality selection 将 target 从 960×640 改为 480×320，同时把选中 light 从四盏减少为一盏；没有 lifecycle/render error。

### 可重现 HTML5/WASM 基准

`gamekit/fx/html5_benchmark.settings` 只包含按需 `fx_benchmark = 1` override。项目使用官方 Bob 1.13.1 打包 `wasm-web`，通过本地 HTTP 提供，在 Codex in-app Chromium browser 中打开，并完成相同自动纵向切片和三个 profile。Browser 创建 1600×847 canvas。Console review 没有 warning/error；唯一 HTTP 404 是可选 `/favicon.ico`，不影响 Defold archive 或 WASM runtime。

记录于 2026-08-22：同一 Windows 10 / Ryzen 7 3700X / RTX 3060 Ti 主机，in-app Chromium browser，1600×847 HTML5 canvas：

| Profile | Target | 效果 | Light | 平均 dt / FPS | 最大 dt / 最差 FPS | Composite |
|---|---:|---|---:|---:|---:|---:|
| `baseline_direct` | direct 1600×847 backbuffer | 无 | 0 | 16.681 ms / 59.95 | 17.000 ms / 58.82 | 否 |
| `high_full` | 1600×847 | vignette + 9-tap blur + glitch + chromatic + pixelate + lighting | 4 | 16.766 ms / 59.65 | 33.333 ms / 30.00 | 是 |
| `low_full` | 800×423 | 相同语义效果 | 1 | 16.680 ms / 59.95 | 17.200 ms / 58.14 | 是 |

Browser 受 VSync 限制在约 60 FPS，所以平均时间不能暴露剩余 GPU headroom。High profile 有一次 33.333 ms sample；low 保持在 17.200 ms 内。单个 outlier 不是 percentile 或诊断，但会如实保留而非平均掉。Defold process CPU/memory profiler function 在 HTML5 不可用，因此 runner 为这些字段报告 `-1`，不伪造数据。该运行证明真实 WebGL/WASM bundle 能加载、自定义 shader 能编译、纵向切片能完成、direct/composite branch 能渲染、low profile 会减半 target 并降低 light budget。它是 Desktop browser 硬件上的 platform/runtime validation，不替代代表性低端 phone、集成 GPU 或重内容生产 scene。产品发布声明必须在实际目标硬件与内容预算上重新建立。

## 生命周期、取消与 Hot Reload

- Proxy-local bridge 在 `init()` 注册、`final()` 注销；Engine shutdown 时 main socket 可能已经消失，因此 teardown post 受到保护。
- Scene unload 会在 target teardown 前或期间，按稳定 owner 取消 FX Sequence。
- `clear()` 恢复语义默认值并重置全部 material constant。
- `post_clear()` 取消 post-process Sequence、关闭 composite path，并重新应用默认语义 model。
- `lighting_clear()` 取消 lighting Sequence、移除全部注册 light、恢复 ambient 默认值并关闭 lighting。Scene `cancel_owner()` 只移除该 Scene 的 light。
- Pause 冻结 post-process Sequence interpolation 和 procedural glitch clock。持久静态 post value 仍保持可见，与冻结画面状态一致。
- Graphics context restore 或 size/profile 变化后，Render Script 会重建 target；替换前先删除旧 target。
- FX service shutdown 清除 Renderer state、取消 screen flash，并重置仍存活的组件 target。
- Script reload 或 Proxy reload 会再次执行 bridge init、重应用 texel-step 配置并发布新注册。

## 自定义 Render Script 的兼容与回退

`/gamekit/render/gamekit.render_script` 派生自 Defold 默认 render flow。它保留 camera-component selection，以及 `model`、`tile`、`particle`、`gui`、`debug_text`、debug-3D path，只增加 `gamekit_post` predicate。`/gamekit/render/postprocess.go` 是带 post-process material 的持久 2×2 built-in quad；identity view/projection 覆盖输出 target。

需要自定义 script，是因为 blur、chromatic offset、glitch displacement 和 pixelation 必须采样完整 frame；component material 与 GUI overlay 不能采样已合成 scene。最小运行回退是 `fx_api.post_clear()` 加 `fx_api.lighting_clear()`，或把全部 amount 设为零：保留 custom script，但走 direct-backbuffer branch。结构回退是在 `[bootstrap]` 删除 `render = /gamekit/render/gamekit.renderc`，并删除 postprocess Game Object；组件效果和 GUI screen flash 仍可使用，但所有 `post_*` 与 lighting call 必须由配置/内容策略关闭，因为已经没有 receiver。

以后对 render predicate、multi-camera layering、render-to-texture consumer、Spine/custom material、HDR/color space 或平台专用 buffer 的任何变更，都必须在此合并，并通过 Engine Build 与视觉回归。不要用新版 Defold 默认 Render Script 直接覆盖本文件；必须重新应用并验证 GameKit post branch。

## 依赖决策

自定义实现前已评估 Asset Store 候选。Sharp Sprite 1.0.0 是优秀的 Sprite 缩小 RGSS 方案，但安装它会为 Sprite、GUI、Font、Label、Tilemap、ParticleFX 建立全项目 material baseline，却不提供 GameKit 语义组合/取消层。Dissolve FX 1.2.0 是使用 noise/ramp texture 和 Atlas metadata 的专用多 texture dissolve 示例，但不覆盖其余组合效果契约。本阶段均不安装。

光照专项评审比较了 Light and Shadows v0.9（Asset Store 143 stars）、Illumination 1.0.3（58）和 Defold PBR 0.1.0。它们都是 3D forward-lighting/material/renderer system；Light and Shadows 会替换或深度注入 Renderer，使用 1024—4096 shadow map、shadow predicate/material variant 和最多 16 盏 point light。这对 2.5D/3D 项目很有价值，但相对当前平面 2D Sprite/post 契约过重且不兼容。因此没有安装依赖。如果游戏需要 cast shadow、normal-mapped Sprite、occluder、spot light 或 3D normal，不能拉伸本 radial baseline 并声称具备这些能力；必须创建新 Renderer ADR，并重新评估这些 Library。
