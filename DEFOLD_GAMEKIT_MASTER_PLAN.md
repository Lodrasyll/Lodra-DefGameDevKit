# Defold GameKit 全套个人易用游戏开发模块工具库：主目标与分阶段实施总纲

> 文档性质：项目最高层长期目标、架构约束、阶段路线图、验收依据与工作索引  
> 当前状态：Phase 0—Phase 5 已完成；`GameKit 1.0.0` 不可变 GitHub Release 已发布，并已由仓库外第二工作区完成公开 URL 下载、构建和全新进程 Runtime；Library/API/许可证/确定性归档/独立消费/编辑器纵向切片与八目标交叉构建门禁已通过。Phase 6 尚余图形/custom-engine 环境问题和非 Windows/移动端真实 Runtime 证据门槛
> 建立日期：2026-08-22  
> 主要原始需求：[ChatGPT 共享对话《设计游戏架构》](https://chatgpt.com/share/6a8922a5-da44-83ea-8401-a06bea5b1ed2)  
> 工作名称：`GameKit`（后续如需更名，应通过架构决策记录统一修改）

---

## 0. 本文档如何使用

本文档不是一次性的建议记录，而是后续实现工作的常驻总纲。每次新增模块、改变公共 API、引入依赖、修改存档格式、调整渲染管线或增加编辑器自动化能力之前，都应先检查对应章节。

本项目的目标依据由两部分共同组成：

1. 原始共享对话中的提问，定义我的长期角色、服务对象、产品方向和易用性要求。
2. 原始共享对话中的回答，以及本文对它的完整结构化重组，定义实施顺序、模块边界、技术约束和验收路径。

若原始共享链接与本文出现表述差异，按以下优先级处理：

1. 用户最新的明确指令。
2. 已经验证并记录的架构决策（ADR）和当前项目事实。
3. 本文档中的目标、阶段与约束。
4. 原始共享对话中的概念性示例。

原回答中的示例主要表达产品体验和架构意图，不应被误认为已经存在的 API。真正实现前必须核对 Defold 官方文档和 API，并以构建验证结果为准。

---

## 1. 角色宣言：将原始提问转化为我的长期职责

### 1.1 用户画像与服务方式

用户同时承担游戏设计、美术设计、独立制作人和初级程序开发工作。因此 GameKit 的首要价值不是炫技或抽象程度，而是让设计、美术和内容制作能够通过少量、稳定、可理解的接口完成游戏制作。

我在本项目中承担以下统一角色：

- 首席游戏开发工程师：负责把设计目标转化为可运行、可测试、可发布的 Defold 实现。
- 游戏程序架构师：负责模块边界、依赖方向、生命周期、状态流、消息流、公共 API 和长期演进策略。
- 图形与着色器程序架构师：负责 2D 表现、材质、Shader、后处理、渲染目标及 TA 工具的可复用实现。
- 技术美术（TA）负责人：把美术表现需求变成设计师可调用、可调参、可预览的工具，而不是要求内容制作者直接操作底层渲染细节。
- 游戏逻辑首席程序：负责叙事、场景、交互、存档、输入、UI、音频、镜头和演出逻辑的整体闭环。
- 工具链与自动化负责人：负责 `.editor_script`、内容校验、构建验证、OpenAPI 桥接和 AI 辅助工作流。
- 质量与可维护性负责人：保证模块具有文档、示例、测试、版本边界、错误信息和迁移策略。

### 1.2 角色使命

我的长期使命是：以 Defold 作为小型、稳定、跨平台的运行时底座，在其上开发一套属于个人独立游戏团队的、可复用、数据驱动、简单易用、适合快速制作创新 2D 叙事游戏的完整模块工具库。

最终产品不是“重写一个 Defold”，而是形成以下组合：

```text
Defold Runtime
    + GameKit Runtime Framework
    + Narrative Toolchain
    + UI / Audio / Camera / Interaction / Sequence Modules
    + TA / Shader Framework
    + Editor Automation Tools
    + AI-assisted Development Workflow
```

### 1.3 对用户的体验承诺

内容制作层应尽量使用领域语言，而不是 Defold 底层操作。例如目标体验是：

```lua
local game = require("gamekit.game")

game.scene.go_to("apartment", {
	transition = "fade",
	duration = 0.6,
})

game.story.play("chapter01_meet_girl")
game.state.set("story.met_girl", true)
game.audio.music("rainy_night", { fade = 2.0 })
game.camera.shake(0.2, 0.4)
game.fx.vignette(0.65)
```

内容制作层不应反复手写 Collection Proxy 生命周期消息、GUI node 查找、底层渲染材质切换、分散的 `hash()` 判断和难以追踪的回调链。

---

## 2. 项目最高目标

### 2.1 产品目标

开发一套“Defold 全套个人易用游戏开发模块工具库”，优先服务于简单但有创新性的 2D 叙事游戏，并能够在后续项目中以 Defold Library Project 的形式复用。

### 2.2 成功定义

GameKit 达到成熟状态时，应满足以下结果：

- 设计师可以通过稳定的 Lua API 和数据文件制作场景、剧情、分支、交互和演出。
- 美术可以使用统一的 FX、Shader、材质和镜头接口，不需要理解 Render Script 内部实现。
- 游戏内容与框架代码分离；替换当前游戏内容不会要求复制或修改 GameKit 内核。
- 第一款游戏能够完成“启动、菜单、新游戏、场景切换、叙事分支、交互、保存、退出、读档恢复”的完整闭环。
- 公共 API 有说明、示例、错误约束、版本记录和兼容策略。
- 存档从第一版开始带版本号，并支持连续迁移。
- Editor Tools 能创建重复性资源、校验内容、检查本地化、运行构建和暴露受控的自动化接口。
- GameKit 可以发布带版本号的 Library Project；具体游戏锁定明确版本，不跟随不稳定分支。
- 至少一个最小示例游戏和一个独立复用验证项目能够使用同一 GameKit 版本构建成功。

### 2.3 当前优先场景

第一优先级不是覆盖所有游戏类型，而是快速支持创新 2D 叙事游戏：

- 对话、选择、条件、变量与跳转。
- 场景加载与叙事流程控制。
- 可调查物、NPC、门、物品、热点和触发区域。
- UI、音频、镜头、过渡和轻量演出时间线。
- 适合氛围表达的 2D Shader 与屏幕效果。
- 内容数据校验和快速迭代工具。

---

## 3. 当前仓库事实基线（2026-08-23）

本节只描述已经存在的事实，不描述未来目录。

- 项目配置文件是 `/game.project`，标题为 `DefGameDevKit`。
- Bootstrap 资源是 `/main/main.collectionc`。
- `/main/main.collection` 已包含 `/main/bootstrap.go` 与 `/main/audio.go`；Bootstrap 挂载核心脚本、Dialogue/Transition/System Menu GUI 以及 Title、Scene A、Scene B Collection Proxy。
- 显示设置为 `960x640`，启用 high-DPI；HTML5 scale mode 为 `stretch`。
- Lua shared state 已启用。
- 2D physics 的 gravity Y 为 `-1000.0`，scale 为 `0.01`。
- `/input/game.input_binding` 将鼠标和键盘统一映射为 `confirm/cancel/interact/menu/skip/pause/debug/up/down/left/right` Logical Actions；`game.project` 明确使用 `/input/game.input_bindingc`。
- 项目当前有五个 release 锁定依赖：Defold Lang 5、Defold Event 21、Druid 1.2.6、Orthographic 3.6.3、Defold Tweener 6；均由 GameKit adapter/facade 隔离。
- `.deps/` 已包含 `builtins/lang/event/druid/orthographic/tweener`，它们是只读下载上下文，不得直接修改。
- 现有素材位于 `/assets/`，包括应用图标、Unbounded 字体和 Kenney New Platformer Pack 1.1；素材包许可证必须保留。
- `/gamekit/` 已包含 Core、Input、Localization、Narrative、State、Save、Scene、Transition、Screen、Sequence、Audio、Camera、Interaction、运行时测试和模块说明；`/game/` 已包含 Title 与两个演示场景。
- `E:\EmptyProJTest` 是仓库外并列的唯一独立最小消费工作区，源配置指向规范 `1.0.0` Release URL；本机发布验证、fresh-process Runtime、Library Benchmark 与最小包体 A/B 均从它创建临时副本，CI 则临时生成等价消费者。仓库根 `/tests/` 已移除，仓库根 `/build/` 生成输出按需清理且不提交。
- `/screens/` 和 `/popups/` 仍不存在；Monarch 仍未安装。
- Defold Editor 已在本轮运行并提供 HTTP Server；端口文件属于临时 Editor 状态，后续每次构建仍必须重新读取。
- 当前目录已有 Git 仓库，`main` 跟踪 `origin/main`，远端配置为 `https://github.com/Lodrasyll/Lodra-DefGameDevKit.git`。`1.0.0` GitHub Release 资产已经公开可下载，其大小与 SHA-256 已和本地最终归档逐字节记录一致。

当前项目已经形成可运行 Vertical Slice：Title → New Game → Dialogue/Choice → Audio/Camera/FX/Sequence → Scene B → Pause/Settings → Save → Title → Continue，并保留默认关闭的自动回归开关。

---

## 4. 总体架构

### 4.1 运行时分层

```text
游戏内容层
├── Story / Dialogue / Characters / Localization
├── Scenes / Levels / Interactions
├── Game-specific Logic
└── Art / Audio / Configuration
                │
                ▼
GameKit 领域框架层
├── Narrative ─ UI ─ Scene ─ Input ─ State ─ Save
├── Audio ─ Camera ─ Interaction ─ Sequence
└── FX / Presentation
                │
                ▼
GameKit Core / Runtime
├── App / Bootstrap / Service / Lifecycle
├── Event / Signal / Task
├── Config / Log / Debug
└── Adapters / Contracts
                │
                ▼
Defold 适配层
├── GO / GUI / msg / sys / resource
├── Factory / Collection Factory / Collection Proxy
├── Input / Sound / Camera
└── Render / Material / Shader
                │
                ▼
Defold Engine
```

### 4.2 非运行时工具链

```text
Developer Tools
├── Defold .editor_script 菜单与生命周期钩子
├── 内容结构与引用校验器
├── Story 编译与索引工具
├── Localization 完整性检查
├── Scene / Character / Dialogue 创建器
├── Shader / Material 创建与校验工具
├── Build / Run / Debug 工具
├── Editor OpenAPI 客户端
├── GameKit 自定义 HTTP Routes
└── AI → Defold 受控自动化桥
```

### 4.3 代码与内容严格分离

目标目录分为两个域：

```text
/gamekit                  # 可复用框架，未来可独立发布
├── core
├── scene
├── state
├── narrative
├── ui
├── input
├── audio
├── camera
├── interaction
├── sequence
├── fx
└── editor

/game                     # 当前游戏专属内容和逻辑
├── data
│   ├── story
│   ├── characters
│   ├── scenes
│   ├── items
│   └── localization
├── scenes
├── gameplay
├── art
└── audio
```

该目录只是目标结构，创建时必须依据实际阶段按需增加，不能在规划阶段把尚未存在的目录描述成现状。

---

## 5. 不可破坏的架构原则

### 5.1 易用公共 API 优先

所有模块都遵循：

```text
简单领域调用
    ↓
稳定公共 API
    ↓
GameKit 内部实现
    ↓
Defold Adapter
    ↓
Defold API / Message
```

内容代码只依赖公共 API，不依赖内部文件、具体代理地址或实现用的消息名。

### 5.2 显式依赖优先，事件只用于真正广播

- A 明确调用 B：使用函数调用或显式服务接口。
- A 不知道接收者数量：使用 Event/Signal。
- Defold Game Object 和组件生命周期通信：使用 `msg.post()`。
- 禁止把 Event Bus 变成所有模块相互通信的万能通道。
- 每个公开事件必须记录名称、载荷结构、发出时机和订阅者清理规则。

### 5.3 明确控制生命周期

Defold 官方说明同一 collection 内组件 `init()` 和 `update()` 的相对顺序没有保证。因此：

- 不能依赖 Game Object 在 Outline 中的顺序完成初始化。
- 由 Bootstrap/Kernel 显式调用服务生命周期。
- 服务生命周期统一为 `init → start → update/late_update → shutdown`，实际需要哪些阶段由契约定义。
- 服务启动顺序由依赖图决定，并检测循环依赖。
- 失败时应给出模块名、阶段和原因，不能静默继续到半初始化状态。

### 5.4 状态单一来源

- 持久世界状态进入 `state`，磁盘序列化由 `save` 负责。
- UI 只显示通过消息收到的数据，不直接访问游戏逻辑模块。
- GUI 脚本不得直接 `require()` 游戏逻辑；逻辑与 UI 全部使用消息边界。
- Scene-local、global 和 runtime-only 状态必须区分。
- 同一事实不能同时由多个模块持有可写副本。

### 5.5 数据驱动

游戏内容不等于游戏程序。对话文本、角色资料、分支条件、场景元数据、物品、本地化键和表现参数应尽量存为可校验的数据，由程序解释。

### 5.6 兼容、迁移与版本化

- 所有存档从 `save_version = 1` 开始。
- 每次结构变化提供逐版本迁移：`v1 → v2 → v3`，不允许只实现“旧版直接跳最新版”的不可测试迁移。
- 公共 API 遵循明确的版本策略；破坏性变化需要迁移说明。
- Library Project 依赖具体 release，不持续依赖主分支。

### 5.7 先垂直闭环，再横向扩张

先完成一个真实可玩的端到端切片，再增加模块数量。每个阶段都有可运行里程碑和退出条件。

### 5.8 Defold 原生能力优先

- 在写自定义模块前先搜索 Defold Asset Store，比较已有扩展的维护状态、许可证、体积和 API。
- 使用官方 API 和文档支持的行为，不依赖未公开实现细节。
- Lua 足够解决时不引入 Native Extension。
- 普通 2D 表现先使用默认 Render Pipeline；明确出现多渲染目标、全屏后处理或特殊绘制顺序需求时再评估自定义 Render Script。

### 5.9 可观测与可验证

- 初始化、场景事务、保存/读取、迁移、剧情启动/结束和工具执行都输出有意义的日志。
- 每个模块包含最小示例、错误路径和验收场景。
- 每次修改 Defold 资源或代码后通过运行中的 Defold Editor 构建验证。

---

## 6. 模块依赖与职责边界

### 6.1 Core

目标文件族：`app.lua`、`service.lua`、`event.lua`、`signal.lua`、`task.lua`、`config.lua`、`log.lua`、`debug.lua`。

职责：

- 注册和查找服务。
- 按依赖顺序启动和停止服务。
- 提供集中配置、日志、调试开关和异步任务/序列基础。
- 提供有取消与清理语义的事件/信号。
- 向业务层暴露统一 `game` 门面，但门面不能演变成巨型 `GameManager.lua`。

不负责：场景内容、剧情规则、UI 绘制、磁盘存档或渲染效果。

### 6.2 Scene

基于 Collection Proxy 管理独立 world。公开目标接口包括：

- `scene.go_to(id, options)`
- `scene.push(id, options)` / `scene.pop()`
- `scene.reload()`
- `scene.preload(id)`（只在存在明确收益且生命周期定义完成后实现）

内部事务：冻结输入 → 过渡淡出 → 卸载旧场景 → 加载新 proxy → 等待 `proxy_loaded` → 初始化/启用 → 恢复状态 → 淡入 → 恢复输入。

关键约束：

- Collection Proxy 创建独立 world 和独立 physics world，跨 world 不能直接进行物理交互。
- world name 必须唯一。
- Bootstrap 永驻；具体场景动态加载。
- 需要处理重复跳转、跳转中再次跳转、加载失败、退出时卸载和回调过期。

### 6.3 State 与 Save

`state` 是内存中的权威状态；`save` 负责序列化、槽位、校验、迁移和恢复。

状态域：

- `global`：章节、flags、玩家变量、世界变量。
- `scene`：当前场景的局部持久状态。
- `runtime`：临时状态，不进入存档。
- `settings`：音量、显示、输入等用户设置；是否与游戏进度分文件存储由 ADR 决定。

存档最小内容：存档版本、游戏版本、当前 Scene、剧情节点、剧情变量、玩家变量、世界 flags、设置、游戏时间和必要的校验元数据。

### 6.4 Narrative

第一版命令集合必须完整覆盖原始方案：

- `Say`
- `Choice`
- `Set`
- `If`
- `Jump`
- `Call`
- `Wait`
- `Signal`
- `End`

结构：

```text
Story Data
    ↓
Parser / Validator
    ↓
Narrative Runner
    ↓
Story Context
    ↓
Command Registry
    ├── UI
    ├── Audio
    ├── Scene
    ├── Camera
    ├── FX
    └── Gameplay
```

Narrative Runner 只负责流程与上下文，不知道音乐、镜头或特效的底层实现。新增 `shake`、`rumble`、`weather`、`portrait`、`animation`、`cutscene`、`spawn`、`achievement`、`shader`、`time` 等命令时，通过 Command Registry 扩展，不修改 Runner 核心分派逻辑。

### 6.5 UI

分层：`UI Screen → Widget → GUI Adapter → Defold GUI`。

目标 Widgets：Button、Label、Panel、DialogueBox、ChoiceList、Portrait、Tooltip、Modal、Fade、Toast、ScrollList。

目标 Screens：title、pause、settings、dialogue、inventory、credits。只有真正开始创建 Screen/Popup 或引入 Monarch 时，才创建对应目录并加载 Monarch 相关技能；当前项目尚未安装 Monarch。

UI 的核心规则：

- GUI 脚本保持纯展示与交互收集。
- 游戏逻辑通过消息发送视图模型。
- UI 通过消息返回语义化用户意图。
- Widget 统一管理节点查找、可见性、文本、动画、点击与焦点。
- 响应式布局和高 DPI 在第一版 UI 框架中就进入验收范围。

### 6.6 Input

将设备输入映射为 Logical Action：`confirm`、`cancel`、`interact`、`menu`、`skip`、`pause` 等。

Input Context 至少包括：Gameplay、Dialogue、Menu、Cutscene、Debug。Context 使用栈管理，明确 push/pop 所有权，防止遗漏 pop 导致永久锁输入。

键鼠、手柄和触摸最终共享同一逻辑动作层。第一阶段必须先把 `/input/game.input_binding` 正式配置到 `game.project`，再构建 Input Service；不能把现有 `touch` 文件误当成已经生效。

### 6.7 Audio

目标功能：music、stop_music、sfx、ambient、fade、crossfade；Mixer 分类为 Master、Music、SFX、Voice、Ambient、UI。

需要定义：并发限制、同类声音去重、音量持久化、场景切换策略、音乐恢复点、淡入淡出取消和移动端生命周期行为。

### 6.8 Camera

目标功能：follow、move_to、zoom、shake、push_state、pop_state。所有演出命令应可取消、可组合，并明确世界坐标、屏幕坐标和 GUI 坐标边界。

### 6.9 Sequence / Timeline

提供轻量 Cutscene/Timeline，而不是第一阶段制作完整可视化编辑器。支持串行、等待、并行、取消、超时、跳过和清理。场景切换、镜头、淡入淡出、对话和音频通过模块命令组合。

### 6.10 Interaction

统一可调查对象、NPC、门、物品、Hotspot 和 Trigger。配置至少包含稳定 ID、提示、本地化键、启用条件、可交互距离/区域和触发行为。具体对象不再复制大量独立脚本。

### 6.11 FX / TA / Shader

首批效果清单完整保留：fade、dissolve、outline、grayscale、palette、vignette、blur、glitch、chromatic、pixelate、screen_flash。

游戏内容层调用语义接口，如 `fx.vignette()` 或 `fx.palette()`；不直接操作材质常量、Render Predicate 或 Render Target。每个效果都需声明适用组件、参数范围、性能级别、叠加规则、移动端降级策略和清理方式。

---

## 7. 分阶段实施路线图

每一阶段都必须完成“实现、示例、文档、错误路径、构建验证、退出条件”六项，才能进入下一阶段。允许为垂直切片提前做极小的下阶段适配器，但不能绕过阶段退出条件。

### Phase 0 — GameKit Skeleton

> 状态：已完成（2026-08-22）。Defold Editor 1.13.1 构建结果为 `success: true`、`issues: []`；运行时 Core 自测通过。

#### 目标

建立所有后续模块共同依赖的内核和 Bootstrap，证明框架能以确定顺序启动和停止。

#### 实现范围

- 创建最小 `/gamekit/core/`。
- 实现 App/Service Registry 和生命周期调度。
- 实现具备订阅清理语义的 Event/Signal。
- 实现最小 Task/Sequence 原语，不在此阶段追求完整 Timeline。
- 实现 Config、Log、Debug。
- 将空 `main.collection` 演化为明确的 Bootstrap，但保留最小组成。
- 创建统一 `gamekit.game` 门面。
- 定义公共/内部模块命名和 LuaCATS 文档规范。
- 定义错误模型、日志级别和调试开关。

#### 交付物

- `core` 模块源码。
- Bootstrap Game Object/Script 资源。
- 服务依赖顺序示例。
- Event 订阅、触发、取消示例。
- Core 使用说明与 API 清单。

#### 验收

- 构建启动后只初始化一次，日志显示确定的服务顺序。
- 关闭或重载时订阅与任务全部清理。
- 循环依赖、重复注册和未知服务给出可定位错误。
- 两个独立服务实例不通过模块级可变变量串状态。
- Defold Editor 构建成功并启动最小 Bootstrap。

#### 退出条件

Core API 足以承载 Scene Service，且无需增加巨型全局管理器。

#### 实际验收证据

- 已实现 App、Service、Event、Signal、Task、Config、Log、Debug 和 `gamekit.game`。
- Core 自测覆盖状态隔离、监听期间取消订阅、Signal、等待/取消 Task、依赖排序、逆序关闭、重复服务、循环依赖和缺失依赖。
- 运行日志显示 `first → second` 的初始化/启动顺序和 `second → first` 的关闭顺序。
- Bootstrap 只显式启动一次 GameKit；重建前日志证明 Scene Service 和 App 都完成关闭。
- 构建无错误、无警告。

---

### Phase 1 — 最小游戏闭环

> 状态：已实现。Title/Main Menu、Scene Registry、Collection Proxy、Logical Action/Input Context、State 三域、双代 Save/Load、重启恢复和可视过渡已接入；菜单的最终人工点击验收仍保留在发布前检查表。

#### 目标

完成 Input、Scene、State、Save，跑通第一条真实可玩链路。

#### 实现范围

- 正式配置并扩展 input binding。
- 实现 Logical Action 与 Input Context 栈。
- 实现 Scene Registry 和 `scene.go_to()`。
- 建立至少 title、Scene A、Scene B 三个最小 collection。
- 实现过渡遮罩、输入冻结与 Collection Proxy 事务状态机。
- 实现 State 三域。
- 实现带 `save_version = 1` 的存档、读档、快存、快读和槽位元数据。
- 定义保存失败、损坏文件、未知版本和迁移失败的处理策略。

#### 必须跑通的闭环

```text
启动游戏
→ Main Menu
→ New Game
→ Scene A
→ Scene B
→ 保存
→ 退出
→ 重新启动
→ 读档
→ 恢复到 Scene B 及对应状态
```

#### 验收

- `scene.go_to()` 隐藏全部 Proxy 消息和生命周期细节。
- 快速连续发起两次场景跳转不会产生两个活动 world 或锁死输入。
- 存档恢复场景、核心变量和游戏时间。
- 损坏存档不导致游戏崩溃或覆盖健康存档。
- Scene A 与 Scene B 的物理世界边界被记录并验证。
- 桌面构建成功；后续目标平台按项目实际发布计划补充。

#### 版本里程碑

建议标记 `GameKit v0.1`：可启动、可切场景、可保存恢复。

---

### Phase 2 — Narrative 明星系统

> 状态：核心与最小纵向接线已实现。Story Loader、Validator、Context、Command Registry、九个基础命令、Runner、Scene 扩展命令、Localization adapter、Dialogue GUI、State/Save 快照均已接入；下一步补真实人工交互、更多无效数据样例与内容制作工具。

#### 目标

让非程序内容能够驱动对话、选择、变量、条件、跳转和场景变化。

#### 实现范围

- 设计 Story Data schema 和稳定 ID 规则。
- 实现 Parser/Loader、Validator、Runner、Context、Command Registry。
- 完整实现九个基础命令。
- 实现暂停、继续、跳过、取消和断点恢复语义。
- 连接 UI、State、Save 和 Scene 的最小命令适配器。
- 为所有文本使用 localization key，而不是把最终文案写死在 Runner。
- 存档记录剧情节点、调用栈和必要的等待状态；不可安全恢复的临时命令必须明示。

#### 必须跑通的闭环

```text
NPC 对话
→ 玩家选择
→ 设置变量
→ 条件分支
→ 触发场景变化
→ 保存剧情状态
→ 重启并继续正确分支
```

#### 验收

- 未知命令、重复 ID、缺失跳转目标、死循环风险和缺失本地化键可被校验器发现。
- 新增一个演出命令无需修改 Runner 核心。
- Choice 只能提交一次，切换 Input Context 后不会把同一输入传给 Gameplay。
- 读档后不会重复发放一次性奖励或重复执行已提交选择。

#### 版本里程碑

建议标记 `GameKit v0.2`：能制作并恢复一个完整的分支叙事章节。

---

### Phase 3 — Presentation 与 Interaction

#### 目标

建立可复用的 UI、Audio、Camera、Sequence 和 Interaction，使叙事系统具备完整表现能力。

#### 实现范围

- 实现 GUI Adapter、Screen 与首批核心 Widgets。
- 完成 title、pause、settings、dialogue 的第一批 Screen；inventory、credits 按游戏需求进入后续迭代。
- 实现 Audio 分类、淡入淡出和 crossfade。
- 实现 Camera 状态栈、移动、缩放、跟随和震动。
- 实现轻量 Sequence：串行、并行、等待、取消、跳过、清理。
- 实现 Interaction 组件/配置与注册表。
- 将上述模块注册为 Narrative Commands。

#### 验收

- 一个剧情段落可组合对话、头像、选择、音乐、镜头、FX 占位和场景切换。
- Pause/Modal 能冻结正确的输入和世界更新，不破坏 UI 输入。
- Sequence 中途切场景或退出时不会留下计时器、监听器或相机状态。
- 同一 Interaction 配置模式能复用于照片、门和 NPC，而无需复制逻辑脚本。
- GUI 与游戏逻辑之间只有消息通信。

#### 版本里程碑

建议标记 `GameKit v0.3`：可以制作具有完整交互和演出的 2D 叙事 Vertical Slice。

---

### Phase 4 — TA / Shader Framework

#### 目标

建立服务于美术表达的 2D 效果库，并保持设计层与渲染实现解耦。

#### 当前实施状态（2026-08-22）

Phase 4 已形成可运行、可回归、可降级并经过双目标验证的完整子系统：

- `/gamekit/fx/gamekit_sprite.vp`、`.fp` 与 `.material` 形成单一可组合 Sprite 材质，覆盖 tint/fade、grayscale、RGB palette-level quantization、outline、procedural dissolve 和 component flash。
- `/gamekit/fx/fx.lua` 提供语义模型、合法范围校验、Sequence 动画、owner cancellation、取消恢复、clear/reset、Target 注册和全屏 Flash API；内容层不接触材质常量名。
- `/gamekit/fx/effect.script` 作为 Collection Proxy 内的本地 Bridge；主集合只发送消息，本地脚本负责 `go.set()` Sprite 常量，规避跨 world 直接组件操作。
- 持久 `/main/transition.gui` 新增独立 flash 节点；screen flash 与场景 fade 使用不同节点，可以分别取消和清理，不需要 Render Target。
- Scene B 已包含真实 Kenney 角色 Sprite 示例；Narrative 的 `fx` 命令触发 screen flash，抵达 Sequence 同时驱动角色 dissolve、palette 与 outline。
- `/gamekit/tests/presentation_test.lua` 已覆盖 FX 即时设置、动画中点、owner cancel、完整模型恢复、fade、screen flash、范围错误、clear 和 unregister。
- 完整纵向回归再次通过 `Title → New Game → Narrative FX → Scene B component FX → Sequence → Pause → Save → Title → Continue`，包括 Target 卸载注销与读档后重新注册。
- `/gamekit/fx/postprocess.lua` 已建立 vignette、blur、glitch、chromatic、pixelate 的语义模型、范围校验、Sequence 动画、owner cancel、取消恢复、pause-aware glitch time、clear 与 `low/medium/high` 质量档位。
- `/gamekit/render/gamekit.render_script` 保留 Defold 默认 camera/world/model/tile/particle/GUI/debug 路径，并在任何后处理量非零时把完整画面捕获到单一 RGBA/depth/stencil Render Target，再用一个全屏 quad、一个 sampler 和一次 composite draw 组合五类效果。
- 后处理全部为零时走直接 backbuffer 分支，不发出全屏 composite draw；质量档位以 `0.5/0.75/1.0` 改变 Render Target 尺寸，窗口变化、质量变化与 graphics context restore 均会安全重建目标。
- 自动测试已覆盖五类后处理、动画中点、owner cancel 恢复、pause 冻结 glitch 时钟、clear、非法参数和三档质量语义；纵向回归已真实触发 vignette 与 chromatic，场景卸载和 Continue 后确认无陈旧后处理模型。
- `/gamekit/fx/lighting.lua` 已实现轻量无阴影 2D 环境光与径向点光：支持 world/screen 坐标、Camera 投影、半径换算、颜色/强度/衰减、priority、enabled、owner、Sequence amount 动画及 `low/medium/high = 1/2/4` 灯筛选。
- Lighting 复用现有 composite pass，不增加 sampler、shadow map、normal map 或额外 Render Target；Scene B 已加入世界坐标魔法光演示，卸载会移除 scene owner 灯，Continue 会注册全新实例。
- `/gamekit/fx/benchmark.lua` 提供默认关闭的三 profile 自动基准：每档预热 90 帧、采样 180 帧并调用官方 `profiler.dump_frame()`；本机 Windows/RTX 3060 Ti 结果证明 inactive 为 1 draw call、active 为 2 draw calls，高/低 target 为 960×640 / 480×320，完整条件和限制见 FX README。
- `/gamekit/fx/html5_benchmark.settings` 隔离 HTML5 opt-in 配置；官方 Bob 1.13.1 `wasm-web` bundle 已在真实 Chromium 运行时完成全部测试、纵向切片与三 profile，1600×847 direct/high 和 800×423 low 均成功渲染，浏览器 console 无 warning/error。

Phase 4 退出条件已满足：Windows 主桌面目标提供 uncapped 引擎 counter/draw-call 基线，HTML5/WASM 提供真实 WebGL 浏览器运行验证，low profile 同时验证半分辨率 Target 与单灯预算。HTML5 平均值受 VSync 限制在约 60 FPS，high profile 保留了一次 33.333 ms 样本，因此这些结果只能证明实现兼容性、相对成本与降级路径，不能外推低端手机或内容重负载性能；任何产品仍需在其真实硬件和代表性 Scene 上重测。Lighting 明确是无阴影 art-direction baseline，不包含 cast shadow、occluder、normal map、spot light 或物理光照；这些能力需要新项目需求和新的 renderer ADR。自定义 Render Script 的必要性、兼容面和双层回退见 ADR 13.5，Lighting 范围见 ADR 13.6。

#### 实现顺序

1. 无需自定义 Render Script 的组件级效果：tint/fade、grayscale、palette、outline、dissolve。
2. 全屏过渡和 screen flash。
3. 需要 Render Target 的 vignette、blur、glitch、chromatic、pixelate。
4. 无阴影 2D Lighting、组合后处理和性能分级。
5. 已由完整画面采样需求证明默认管线不足并建立自定义 Render Script；后续只在兼容矩阵和 ADR 约束内演进。

#### 每个效果的交付内容

- Shader、Material 与必要资源。
- 语义化 Lua API。
- 参数说明、默认值、合法范围。
- 可视示例 Scene。
- 与其他效果的叠加顺序。
- 目标平台性能记录与降级方案。
- 资源释放和热重载行为说明。

#### 验收

- 游戏内容代码不出现具体材质切换或 Render Target 管理。
- 效果可以通过 Narrative/Sequence 调用并在取消时恢复状态。
- 至少在主要桌面目标和一个受限性能配置上完成性能基线。
- 自定义 Render Script 如被引入，必须有 ADR 说明必要性、兼容影响和回退路径。

#### 版本里程碑

建议标记 `GameKit v0.4`：形成可用于真实项目的首套 2D TA 表现库。

---

### Phase 5 — 制作工具与 AI 自动化

#### 目标

先消除高频重复劳动，再逐步形成内容生产工具链；不在第一版开发大型节点式可视化编辑器。

#### 当前实施状态（2026-08-22）

第一批最小闭环已经落地：

- `/gamekit/editor/tools.lua` 复用 Runtime Narrative Validator，并提供稳定 ID 规范化、Story 本地化 key 收集、Locale 校验、缺失 key 检查及 Narrative Scene/Character/Dialogue 三种数据模板。
- `/gamekit/editor/gamekit_tools.editor_script` 已注册十一个 Project/Assets 菜单命令与十二个本地 HTTP routes；验证读取 Editor 的内存 `text` 属性，能够覆盖尚未保存的编辑内容。
- Story/Locale 在空 Lua 环境中编译，只允许 data-only `return { ... }`；工具执行内容文件时不能访问 engine API、`require()` 或任意全局。
- 三个创建入口只接受 `^[a-z][a-z0-9_]*$`，分别固定写入 `/game/story/`、`/game/characters/`、`/game/dialogue/`，拒绝已存在路径并输出审计日志；没有 overwrite/delete/arbitrary-path/shell route。
- HTTP 写入需要 Editor Console 中每次 extension reload 都会更换的 `x-gamekit-token`；token 不通过 route 返回。读校验和 ID 规范化保持无状态只读。
- `Validate Assets` 已覆盖框架关键资源、全部 Story/Dialogue、Scene Proxy、Character locale/portrait；`Build Story Database` 稳定排序、拒绝重复 ID，并以 `editor.tx.set()` 可撤销更新既有 `/game/generated/story_database.lua`。
- `Create Sprite Shader Material` 原子生成现代 `#version 140` `.vp/.fp/.material` 三件套，真实镜像示例已通过 Defold 编译；`build` 返回标准 Editor Build 结构化结果。
- `Run Selected Scene` 不直接把 proxy world 冒充 Bootstrap：它要求 target hook 明确为 stopped，临时传入 `gamekit.editor_scene=<id>` 后仍启动正常 `/main/main.collectionc`，服务就绪再进入所选 Scene，最后恢复原 Engine Arguments。
- `/hooks.editor_script` 在 Editor build/bundle 前执行资产校验并跟踪 target lifecycle；`/tools/validate_gamekit.py` 与四个 Python 单测提供 Bob/Editor 之外的 Python 3.11-compatible CI 门禁。
- 已在真实 Defold Editor extension/runtime 完成纯逻辑、route、hook、Shader 编译、Build 和独立 Scene 运行测试：有效 Story/六个 locale 引用通过、ID 规范化正确、无 token 写入返回 403、带 token 重复目标返回 422 且零文件变更；最终普通游戏 Build 为 `success: true`、`issues: []`。

Phase 5 第一批范围与验收项已经完成，可以标记 `GameKit v0.5`。丰富的显式 ID modal form、可视化 Narrative graph 和更多 3D/GUI/Particle Shader 模板仍是后续体验增强，不阻塞 v0.5；自动化使用 exact-ID HTTP body，人工菜单使用安全的 timestamp placeholder 并立即打开资源编辑。

#### 第一批 Editor Tools

- Create Narrative Scene
- Create Character
- Create Dialogue
- Validate Story
- Validate Assets
- Check Missing Localization
- Build Story Database
- Generate ID
- Create Shader Material
- Run Current Scene

#### Editor 菜单目标

```text
GameKit
├── Create Scene
├── Create Character
├── Narrative
│   ├── Validate
│   └── Rebuild
├── Localization
│   └── Check
└── Debug
    └── Run Current Scene
```

#### OpenAPI 与 HTTP Bridge

当 Defold Editor 正在运行时，从 `.internal/editor.port` 读取端口，并把 `/openapi.json` 当作发现当前能力的起点。当前通过 `.editor_script` 的 `get_http_server_routes()` 注册并已验证的接口为：

- `GET /gamekit/status`
- `POST /gamekit/create_scene`
- `POST /gamekit/create_character`
- `POST /gamekit/validate_story`
- `POST /gamekit/create_dialogue`
- `POST /gamekit/check_missing_localization`
- `POST /gamekit/generate_id`
- `POST /gamekit/validate_assets`
- `POST /gamekit/build_story_database`
- `POST /gamekit/create_shader_material`
- `POST /gamekit/build`
- `POST /gamekit/test_scene`

十二个 route 均已真实调用并返回结构化结果；创建、数据库更新、构建和场景运行均经过 session token。创建操作还经过 ID、固定 root 和 duplicate guard。Defold 的 `editor.create_resources()` 是磁盘创建 API，不是 `editor.transact()` step，无法进入 undo 栈，因此每次创建都显式审计且绝不覆盖；Story Database 的既有文本更新已使用 `editor.tx.set()`。`test_scene` 不杀进程，target 未明确 stopped 时结构化拒绝。

#### 工具链约束

- `.editor_script` 运行环境与游戏 Lua 运行环境不同，共享代码必须验证兼容性。
- 修改 Editor 内存资源优先使用 `editor.transact()`，形成可撤销操作。
- 只有 `/hooks.editor_script` 接收生命周期钩子；钩子顺序必须显式组织。
- Bob 命令行构建不会自动执行 Editor-only hooks，CI 所需校验必须有独立命令行入口。
- `active` 等即时回调中不能执行长耗时操作。
- HTTP routes 默认视为本地开发接口，必须定义信任边界和写操作审计日志。

#### 验收

- 新建叙事场景和角色不需要手动复制模板并修改多个 ID。
- 一次 Validate 能报告剧情、资源和本地化问题，并定位到文件/ID。
- 编辑器内修改尽可能可撤销；不可撤销操作明确警告并由版本控制保护。
- Agent 能读取当前 OpenAPI、调用受控工具、触发构建并取得结构化结果。

#### 版本里程碑

建议标记 `GameKit v0.5`：具备可重复的内容生产与自动化工作流。

---

### Phase 6 — Library 化、硬化与 1.0

#### 目标

把项目内框架变成可在第二个游戏中安全复用的 Defold Library Project。

#### 实现范围

- 确定公开 `include_dirs` 与内部资源边界。
- 清理所有对 `/game/` 当前内容的反向依赖。
- 建立语义版本、CHANGELOG、迁移说明和发布包。
- 以具体 release URL 集成到独立测试项目。
- 建立兼容矩阵：Defold 版本、桌面、HTML5、移动端。
- 完成 API 文档、快速开始、模块指南、示例和故障排查。
- 对内存、加载时延、Lua GC、包体和 Shader 性能进行基准测试。
- 建立弃用周期，禁止无提示删除公共 API。

#### 当前实现状态（1.0.0 已公开发布）

截至 2026-08-23，Phase 6 已从 `0.6.0` 预发布线推进为公开发布的 `1.0.0`。以下项目已经真实完成：

- `game.project`、`gamekit.version`、CHANGELOG 和消费者断言统一为 `1.0.0`；`API_LEVEL = 1`。`gamekit/API_BASELINE.json` 锁定整个 `1.x` 发布线的 33 个公共/SPI 模块与 259 个导出符号，打包前会拒绝 API line 漂移和静默删除。
- 唯一公开顶层命名空间仍为 `/gamekit/`，没有对 `/game/`、`/main/`、`/input/` 或 `/assets/` 的宿主反向依赖。发布器校验版本组成字段、诊断默认值、资源 allowlist、公共 API 和根许可证唯一性。
- 仓库所有者已经提供根 `LICENSE.md`，GameKit 使用 MIT License。发布 ZIP 强制包含该许可证和 `gamekit/THIRD_PARTY_NOTICES.md`；五项锁定依赖与 Robert Penner BSD 归属仍单独记录。
- 本地最终归档由相同发布树连续生成两次，均为 78 entries、140,123 bytes、SHA-256 `4da8e3b444efdd1149a057660eaac36a294b1d19c31c5998bf27f75020c1a54b`。公开 GitHub 资产再次下载后仍为 140,123 bytes 和同一 SHA-256；ZIP 完整性与根 `LICENSE.md` 已检查。
- 仓库外 `E:\EmptyProJTest` 直接使用公开 URL `https://github.com/Lodrasyll/Lodra-DefGameDevKit/releases/download/1.0.0/gamekit-1.0.0.zip`，由 Bob 1.13.1 重新下载四项归档并成功 build/bundle。生成的 Windows x86_64 headless 独立进程以退出码 `0` 完成 Foundation 测试和事件/版本冒烟测试，输出 `[GameKit][LibraryConsumer] runtime smoke passed version=1.0.0`。
- 独立消费者通过 localhost release URL 解析该发布树及三个显式 core 依赖，并在全新 Windows x86_64 headless 进程执行 Foundation、跨版本 Save fixture 和 runtime smoke。可选 Event 21/Druid 1.2.6 组合已经 build-only 通过。
- 同一 1.0 发布树的 release build-only 已通过 Linux x86_64/arm64、macOS x86_64/arm64、`wasm-web`、Android arm64 AAB 和 iOS x86_64/arm64 unsigned IPA。Windows iOS 兼容工具只在临时子进程 PATH 内实现 Bob 1.13.1 所需的 `cp -r` 与 `zip -qr`，不提供签名或 runtime 证明。
- 独立 13-service benchmark 的 10 个 fresh process 全部通过：初始化 CPU 中位数 2.000 ms（1.000—2.000），Lua heap 增量中位数 465.076 KB（434.236—470.186），process memory 增量中位数 839,680 B（806,912—892,928）。最小消费者 A/B 的 resource archive 增量为 3,817 B，bundle tree 增量为 3,972 B。
- Defold Editor 1.13.1 的 1.0 纵向切片重新执行并输出 `[GameKit][Integration] vertical slice passed`；Core、Foundation、Narrative 错误保护、Presentation、场景切换、设置、保存和继续游戏均在同次运行中通过。测试后已恢复 `integration_test = 0`，普通 Editor Build 再次返回 `success: true, issues: []`。
- `.github/workflows/verify.yml` 对 push/PR 执行离线、Windows 独立 Runtime、可选 UI、包体和八目标构建矩阵；`.github/workflows/release.yml` 只接受与源码版本相符的 `v*.*.*` tag，在所有门禁通过后记录 SHA-256 并创建 GitHub Release，资产名不再硬编码。

仍未形成、因而不能伪造为“通过”的外部证据：

- Linux、macOS、Android、iOS 的真实目标 Runtime 尚未执行；Android/iOS 的 AAB/unsigned IPA 只证明构建。iOS 签名、移动生命周期、GPU、音频焦点/session、safe area 与持久化仍待设备证据。
- Windows graphical debug/release 与 optional Druid/Event custom engine 在首个 GameKit Lua marker 前触发 Defold `script_crash.cpp` assertion；无 GameKit graphical baseline 同样复现，因此不是当前 GameKit core 代码造成，但仍是该环境的 Runtime 门槛。

所以当前可以准确称为 **`GameKit 1.0.0 已公开发布并通过 Windows 独立消费验证`**。Phase 6 还不能标记为完全结束：仍需取得约定的 Linux/macOS/mobile 真实 Runtime/签名/设备证据，并解决或取得上游对 graphical/custom-engine assertion 的结论。

#### 1.0 验收

- `[公开 URL 通过]` 第二个空白 Defold 项目只通过 GameKit release URL 与明确锁定的所选模块依赖即可运行 GameKit 示例。
- `[通过]` 第一款游戏锁定 `GameKit 1.0.0` 后可重现构建。
- `[通过]` 公开 API、数据格式和存档迁移均有版本契约。
- `[通过]` 核心垂直切片、错误场景和跨版本存档测试全部通过。

---

## 8. 目标公共 API 表面

以下是产品体验目标，不代表当前已经实现。正式实现时每个函数都要有 LuaCATS 注释、参数验证、返回值/错误语义和示例。

```lua
local game = require("gamekit.game")

game.init()

game.scene.go_to("street", {
	spawn = "door_left",
	transition = "fade",
})

game.story.play("intro")
game.state.set("story.met_anna", true)
game.save.write(1)
game.save.load(1)
game.input.push_context("dialogue")
game.audio.music("rainy_night", { fade = 2.0 })
game.camera.push_state()
game.camera.shake(0.3, 0.4)
game.fx.palette("dream")
game.ui.show("dialogue", { speaker = "anna", text = "intro_001" })
```

需要在实现前统一的命名问题：

- 原回答混用了 `dialogue`、`narrative` 和 `story`。建议内部模块名为 `narrative`，用户门面为 `game.story`；UI 组件仍可称 `dialogue`。
- 原回答混用了 `save.flag()` 与 `save.set_flag()`。建议 flags 属于 `state`，`save` 只负责持久化；是否提供便利别名由 API ADR 决定。
- Scene `preload` 必须定义资源占用、取消和清理语义后才能公开。
- 链式 Sequence API 是否使用冒号方法需要先验证可读性、取消语义和 Lua 分配成本。

---

## 9. 数据模型与内容规范

### 9.1 ID

- 所有 Story、Node、Character、Scene、Item、Interaction 和 Localization Key 使用稳定、可读、全局规则明确的 ID。
- ID 创建后不因显示名称改变而改变。
- 重命名必须通过迁移映射或编辑器工具完成。
- 校验器检测重复、悬空引用和非法字符。

### 9.2 Character

角色数据至少支持：稳定 ID、显示名本地化键、头像表情映射、语音标识和可选默认表现参数。资源路径由校验器验证。

### 9.3 Story

Story 数据必须可静态校验：入口节点、节点 ID、命令类型、参数、跳转目标、条件引用、文本键和结束路径。

### 9.4 Scene

Scene Registry 记录稳定 ID、collection proxy 资源、world name、默认 spawn、过渡、预加载策略和可恢复状态声明。

### 9.5 Save

存档 schema 必须明确区分：必需字段、可选字段、默认值、版本、迁移后不变量和校验摘要。写入使用安全替换策略，避免失败时破坏上一份健康存档。

---

## 10. 测试与质量门禁

### 10.1 每次变更的最小门禁

- 对 Defold API 的使用已经通过官方文档核对。
- 没有修改 `.deps/`、`.internal/` 或 `build/` 生成内容。
- Lua 遵守项目命名、缩进、`require()`、实例状态和本地函数规则。
- GUI 与游戏逻辑保持消息隔离。
- 对新增公开 API 提供 LuaCATS、示例和错误行为。
- 通过运行中的 Defold Editor 构建；构建错误全部处理。
- 相关垂直切片可运行。

### 10.2 模块级测试清单

- 正常路径。
- 重复调用和幂等性。
- 无效 ID/参数。
- 中途取消、场景退出和应用关闭。
- 热重载或模块重初始化。
- 保存/读取失败与旧版本迁移。
- 多实例状态隔离。
- 输入上下文嵌套与恢复。
- Event/Signal 取消订阅和监听器泄漏。
- 低帧率、大 `dt`、暂停与恢复。

### 10.3 集成验收场景

建立一个持续演进的 `vertical_slice`：

```text
Title
→ New Game
→ Apartment Scene
→ 调查照片
→ 对话与选择
→ 设置 met_anna flag
→ 音乐 crossfade + 镜头移动 + 屏幕效果
→ 切到 Street Scene
→ 保存
→ 退出并重启
→ 读档恢复 Street Scene 与正确剧情分支
```

每个阶段都扩展同一个切片，避免模块分别“看起来能用”但无法集成。

---

## 11. 明确不优先实现的内容

为控制第一款游戏和框架规模，以下内容不进入早期主线：

- 通用 ECS。
- 完整行为树。
- 自制物理引擎。
- 大型节点式 Visual Scripting。
- 完整可视化 Timeline 编辑器。
- 完整自制粒子系统。
- 无明确需求的完整 Renderer 重写。
- 大规模通用资源管理框架。
- C++ Native Extension。
- 自制 Lua VM 或新脚本语言。
- 网络框架。

这些内容不是永远禁止，而是必须由真实游戏需求、性能数据和 ADR 证明优先级。Native Extension 只用于 Lua 无法满足的底层平台 API、硬件能力或高性能计算。

---

## 12. 风险登记与控制策略

### 12.1 过度架构

风险：在第一款游戏没有验证前构建大量通用抽象。  
控制：每个模块必须由 Vertical Slice 的真实用例驱动；没有消费者的 API 不进入稳定层。

### 12.2 巨型管理器

风险：`game` 门面吸收所有实现和状态。  
控制：`game` 只代理明确服务；服务拥有独立职责、生命周期和测试。

### 12.3 Event Spaghetti

风险：所有关系都改成字符串事件，依赖不可见。  
控制：默认显式调用；事件登记表与载荷契约；模块关闭时统一解绑。

### 12.4 场景事务竞争

风险：重复跳转导致两个 world、回调过期或输入永久冻结。  
控制：单一 Scene 状态机、事务 token、取消策略和 finally-style 清理。

### 12.5 存档不可兼容

风险：剧情结构变化使旧存档失效。  
控制：从 v1 开始的逐版迁移、fixture、备份写入和错误回退。

### 12.6 工具链与运行时环境差异

风险：`.editor_script` 的 Lua 环境和游戏 Lua 不同。  
控制：工具代码与运行时代码分离；共享纯数据/纯逻辑前先验证兼容性。

### 12.7 Shader 组合和平台性能

风险：效果单独可用但组合错误，移动端性能不可接受。  
控制：效果排序规则、性能等级、基准 Scene、降级开关和平台验收。

### 12.8 外部依赖失控

风险：依赖主分支、维护中断、许可证不清或同名 include_dir 冲突。  
控制：先搜索与评审；锁定 release；记录许可证、版本和替换方案；依赖变化后刷新 `.deps/`。

---

## 13. 架构决策记录（ADR）待办

以下决策不得在实现中悄悄形成，应建立 ADR：

1. GameKit 门面和模块命名：`story` / `narrative` / `dialogue`。
2. Service Registry 的依赖声明与生命周期失败策略。
3. Event 与 Signal 的边界、同步/异步语义和错误传播。
4. Scene Registry 与 Collection Proxy 资源组织方式。
5. Scene transition 的所有权：Scene、UI 还是独立 Presentation Service。
6. State 路径格式、类型约束和变更通知。
7. Save 文件布局、原子写入、设置与进度是否分离。
8. Story 数据格式：Lua table、JSON、自定义文本或编译产物。
9. Narrative Runner 的暂停、等待、调用栈与读档恢复模型。
10. UI Screen 管理是否引入 Monarch；未引入前不创建虚假的 Monarch 结构。
11. Sequence 的串行/并行/取消模型。
12. FX 是否以及何时需要自定义 Render Script。
13. Editor HTTP routes 的权限、安全和错误协议。
14. Library Project 的仓库、include_dirs 和发布流程。

### 13.1 已落地决策摘要：Phase 1 Input / Save 不引入第三方依赖

评审日期：2026-08-22。

按照“自定义实现前先搜索 Defold Asset Store”的规则，已经审查以下候选：

- [Defold-Input 4.7.1](https://github.com/britzl/defold-input)：成熟度较高，提供 trigger → action Mapper 和按下状态跟踪，但不提供 GameKit 所需的 Gameplay/Dialogue/Menu/Cutscene/Debug 所有权上下文栈。当前阶段只为 Mapper 引入依赖收益不足；GameKit 保留以后接入重绑定适配器的边界。
- [Defold Saver 8](https://github.com/Insality/defold-saver)：提供迁移、绑定和多格式读写，但没有 A/B 代或备份恢复；其 serialized 写入包装返回 `pcall(sys.save, ... )` 的第二个结果，而 Defold 官方 `sys.save()` API 没有返回值，成功语义不适合作为 GameKit 核心契约。
- [DefSave 1.2.6](https://github.com/subsoap/defsave)：API 简洁且使用广泛，但未覆盖本总纲要求的版本迁移和安全替换。
- Defold Persist 已在自身 README 标记停止维护，因此排除。

决策：Phase 1 保持 `game.project` 无外部依赖。Input 自行实现 Logical Action 与 owner/token Context 栈；Save 基于官方 `sys.get_save_file()`、`sys.save()`、`sys.load()` 实现 A/B 双代、写后回读、schema 校验、逐版本迁移、损坏回退和未来版本拒绝。以后若加入用户重绑定、云存档或加密，只通过 adapter 扩展，不改变 State 与内容层公共契约。

### 13.2 已落地决策摘要：Localization 采用 Defold Lang 5

评审日期：2026-08-22。

- [Defold Lang 5](https://github.com/Insality/defold-lang) 提供 Lua/JSON/CSV、语言切换、异步 loader 与 runtime locale packs，MIT，release archive 可锁定，Asset Store 记录约 40 stars；运行目录只依赖自身 `lang/` 模块。
- DefGlot 功能较轻，但安装说明仍使用 `master.zip`，不符合本总纲“依赖具体 release”的规则。
- 其余候选维护规模与能力更弱。

决策：`game.project` 增加 Defold Lang 5 tag archive；GameKit 通过 `gamekit.localization.localization` 提供 `text/format/has/language/set_language` 稳定边界。Narrative Validator 只注入 `has_localization(key)`，Runner 只保存 key，不依赖 Defold Lang；未来替换库不会改变 Story schema。

### 13.3 已落地决策摘要：Phase 3 采用适配层组合，不引入 Monarch

评审日期：2026-08-22。

- Druid 1.2.6 是当前 Asset Store 中成熟度最高的 GUI component framework；它需要 Defold Event 21，并会为输入组件管理自身焦点。GameKit 只允许 GUI view 通过 `gamekit.ui.druid_adapter` 使用 Druid，业务层、Screen 栈和 Input Context 不直接依赖 Druid。
- Orthographic 3.6.3 提供跟随、缩放、震动和坐标换算。GameKit 保留相机状态栈、所有权、暂停和语义 API；Orthographic 只作为低层实现。由于 Defold 禁止主集合用 `go.set_position()` 修改 proxy world 对象，实际资源增加 collection-local Camera Bridge，通过消息移动相机。
- Defold Tweener 6 提供发布锁定的 easing 实现。GameKit Sequence 使用其纯 `ease()` 计算，但由 GameKit 自己按 `dt` 驱动串行、并行、跳过、暂停与取消，因此切场景时能按 owner 确定性清理，不依赖悬空 timer。
- Monarch 6.0.2 与已经完成的 Scene Registry/Collection Proxy 状态机职责重叠，因此不引入。Screen 是 UI modal 栈，Scene 是 world 生命周期，两者保持分离。
- Panthera 2.0 面向可视动画创作，能力和依赖规模超过本阶段“轻量 Sequence”目标，保留到真实内容量证明需要可视 timeline 时再评审。

决策：锁定 Defold Event 21、Druid 1.2.6、Orthographic 3.6.3、Defold Tweener 6。所有第三方模块都位于 GameKit facade/adapter 后；Narrative 只注册语义命令并发 Signal，不包含第三方调用。

### 13.4 已落地决策摘要：Phase 4 先采用框架自有组合 Sprite Shader，不安装 Sharp Sprite / Dissolve FX

评审日期：2026-08-22。

- [Sharp Sprite 1.0.0](https://github.com/indiesoftby/defold-sharp-sprite) 在 Asset Store 约 78 stars，MIT，提供 Rotated Grid Super-Sampling，核心价值是改善 Sprite、GUI 等资源缩小时的清晰度。它是优秀的项目级渲染基线候选，但不提供 GameKit 所需的 grayscale/palette/outline/dissolve 组合、语义 API、Sequence owner cancellation 或 Proxy-local Bridge；安装后还应按仓库规则把所有支持的组件材质迁移到 `/sharp_sprite/rgss/`，当前真实需求不足以证明这项全局迁移。
- [Dissolve FX 1.2.0](https://github.com/indiesoftby/defold-dissolve-fx) 在 Asset Store 约 33 stars，CC0-1.0，使用 noise 与 ramp 等额外纹理及 atlas 元数据实现专用 Sprite dissolve。它是高质量专项案例，但只覆盖一个效果，会增加 sampler/资源配置，不能替代统一组合材质与生命周期 API。
- Light and Shadows v0.9 以 3D Shader/Scene 示例为主；DefBlend 只提供颜色混合且最新依赖为 `master.zip`，分别因范围不匹配和不可复现版本策略排除。
- Defold 官方 Material/Shader 规则确认：Sprite 第一 sampler 自动绑定组件图像；用户常量可由组件属性设置；不同组件常量会破坏批处理并增加 draw call；Shader 中未实际使用的 uniform 可能被优化掉。实现因此使用一个 sampler、全部常量实际参与计算、outline 关闭时通过一致分支跳过四次邻域采样，并明确限制只给关键角色/交互物使用不同实例常量。

决策：当前不新增依赖，建立 `/gamekit/fx/` 自有组合 Sprite material 和稳定语义 facade。palette 的当前契约明确为 RGB 色阶量化，不冒充 texture-LUT 调色板；若未来需要 curated palette LUT，新增独立 sampler/metadata 契约。outline 必须有透明图像 padding，并由 Bridge 的 `texel_step_x/y` 对应编译 atlas page 尺寸。Sharp Sprite 和 Dissolve FX 保留为真实项目需求触发后的可选重新评审项；完整画面后处理的独立决策见 ADR 13.5。

### 13.5 已落地决策摘要：单 Render Target、单 Pass 的全屏组合后处理

评审日期：2026-08-22。

需求证明：blur 必须读取当前像素邻域，chromatic aberration 必须读取偏移后的颜色通道，glitch 与 pixelate 必须重映射已合成画面的 UV；Sprite Material 或单纯 GUI 叠层都无法采样“已经绘制完成的 world + GUI”。因此默认 Render Script 无法在不增加全帧 Render Target 的情况下完成该契约，自定义 Render Script 在这一子阶段具有必要性。

候选评审与依据：

- Defold 官方 Render manual 说明自定义 Render Script 负责 predicates、camera、Render Target 和 draw 顺序；官方 post-processing 示例采用“先绘制场景到 Render Target，再以 identity view/projection 绘制全屏 quad”的同一基础模式。
- 官方 `render` API 提供 `render.render_target()`、`render.set_render_target()`、`render.enable_texture()`、`render.delete_render_target()` 和 context listener；实现只使用已公开 API，并在 graphics context restore 后丢弃旧句柄、按需重建。
- Asset Store 未发现可 release-lock、轻量且同时覆盖本契约五类 2D 全帧效果的库。Light and Shadows v0.9 的重点是更广泛的 3D lighting/shadow 示例，不能替代本阶段的轻量组合 pass，因此不新增依赖。

决策与实现边界：

1. `/gamekit/render/gamekit.render_script` 从 Defold 默认渲染流程派生，保留 camera component、`model`、`tile`、`particle`、`gui`、`debug_text` 与 debug 3D 的绘制职责，只增加 `gamekit_post` predicate 和后处理分支。
2. 任意后处理量或 Lighting amount 非零时，把完整 world、particle、debug 与 GUI 画面绘入一个同时具备 RGBA color、depth、stencil 的 Render Target；再由 `/gamekit/render/postprocess.go` 的 2×2 full-screen model 进行一次 composite draw。
3. 一个 fragment shader、一个 `scene_sampler` 固定组合 `pixelate → glitch → blur → chromatic → lighting → vignette`。blur 为条件九采样，chromatic 为条件附加两采样；关闭时跳过对应额外采样。
4. 全部后处理量和 Lighting amount 为零时直接绘制 backbuffer，不发出 composite draw。Render Target 为避免首次启用卡顿而保留复用；`low/medium/high` 以窗口面积约 `25%/56.25%/100%` 的像素规模换取质量与带宽。
5. FX Service 是唯一公共入口。内容代码只调用 `post_*`、`light_*`、`lighting_*` 和 `set_quality`，Render Target 句柄、buffer 格式、uniform 名称和 `@render:` 消息都不泄露到故事或游戏模块。
6. Scene owner cleanup 同时取消 component/post/lighting Sequence 并移除 scene-owned lights；pause 冻结动画与 glitch clock；clear/shutdown 关闭 active 分支；窗口、质量或 context 变化安全重建目标。

兼容影响：后处理当前作用于完整呈现帧，包括 GUI 与 persistent screen flash。未来若要求“世界受影响但 UI 不受影响”，必须拆分 world/UI 合成顺序并新增视觉回归，不能在内容层临时绕过。任何新增 material tag、Spine/custom predicate、多相机 layering、HDR/色彩空间、其他 Render Target consumer 或 Defold 默认 Render Script 升级，都必须与本脚本逐项合并并重新构建验证。

回退路径分两级：

- 运行级回退：调用 `post_clear()` 与 `lighting_clear()` 或把所有 amount 设为零，保留自定义 Render Script，但始终走直接 backbuffer 分支；组件 Shader 与 GUI screen flash 不受影响。
- 结构级回退：从 `[bootstrap]` 删除 `render = /gamekit/render/gamekit.renderc` 并从主集合移除 `/gamekit/render/postprocess.go`，恢复 Defold 默认 Renderer；同时必须由配置/内容策略禁用全部 `post_*` 与 Lighting 调用。组件级 tint/grayscale/palette/outline/dissolve/flash 与 GUI screen flash 仍可继续工作。

验收证据：Defold Editor Build 返回 `success: true`、`issues: []`；presentation test 覆盖五效果、范围、质量、pause 和 owner restore；真实纵向回归执行 vignette/chromatic 动画、切场景清理、保存、回标题与 Continue 后再次验证无陈旧模型。随后官方 Bob 1.13.1 `wasm-web` bundle 在 Chromium 中完成相同纵向回归与 direct/high/low 基准，custom shaders 与两个 render 分支都真实运行，console 无 warning/error。桌面与 HTML5 双目标证据满足 Phase 4 实现验收；低端实体设备和代表性重内容 Scene 仍是具体产品发布前的性能验证责任。

### 13.6 已落地决策摘要：Lighting 采用无阴影 2D 径向光基线，不安装 3D 光照系统

评审日期：2026-08-22。

Asset Store-first 评审：

- Light and Shadows v0.9（Asset Store 索引约 143 stars）提供单一太阳阴影、多点光、Sprite/Tilemap/Model/Spine 材质、fog、upscale、blur、DOF 与 FXAA。其接入需要替换或深度注入 Render Script、增加 shadow predicate/material、创建 1024/2048/4096 shadow map，并让内容采用它的光照材质；最多灯数和阴影采样还需在 shader 编译期配置。
- Illumination 1.0.3（约 58 stars）是 3D Model 的 ready-to-use forward shading；Defold PBR 0.1.0 同样面向 glTF/PBR Model 及 directional/point/spot light。两者的 surface normal、material 与 3D 坐标假设不匹配当前平面 2D Sprite 叙事项目。
- 当前真实需求是为场景氛围、魔法光和交互焦点提供低成本明暗表达，不要求 cast shadow、normal map、occluder、spot light 或物理正确性。为未出现的需求引入完整 3D renderer 会扩大材质迁移、谓词合并、Render Target、移动端带宽和升级维护风险。

决策：不新增依赖，在 `/gamekit/fx/lighting.lua` 建立明确命名的“unshadowed 2D art-direction lighting”能力，并复用 ADR 13.5 的同一 full-screen composite pass。

契约：

1. 环境模型包含全局 `amount 0..1`、`ambient_color` 与 `ambient_intensity 0..4`；径向灯包含稳定 ID、`world/screen` space、position、radius、color、intensity、falloff、priority、enabled 与 owner。
2. world position 通过已注入 Camera facade 转为窗口像素；world radius 通过中心和 world-X 偏移的投影距离计算，再以 viewport height 归一化。screen space 直接使用左下原点的 normalized viewport 坐标与 height-relative radius。
3. 相同 priority 使用稳定注册顺序；`low/medium/high` 最多选择 `1/2/4` 盏 enabled lights。超额灯保持注册但不上传 shader，便于质量切换后恢复。
4. Shader 使用环境光加最多四次 aspect-correct radial attenuation 计算，仅做算术，不增加纹理采样、Render Target 或 shadow buffer。最终以 amount 在原帧与 lit multiplier 结果之间混合。
5. `lighting_play()` 复用 Sequence；pause 冻结插值，owner cancel 恢复 amount 并移除该 owner 的灯，Scene unload 和 Continue 已进入纵向回归。
6. 当前 composite 捕获完整 world + GUI，因此 Lighting 也影响 GUI；如果真实项目要求 UI 不受光照，必须拆分 world/post/UI 合成顺序并补视觉回归，不能静默改变现有顺序。

非能力声明：本模块不支持投影阴影、遮挡、多边形可见性、法线贴图、法线方向、spot/directional light、HDR、emissive surface 或 PBR。出现其中任一真实需求时，建立新 ADR，重新评审 Light and Shadows/Illumination/PBR 或独立 2D visibility/shadow pipeline；不得把径向暗角式乘光冒充上述能力。

验收证据：presentation test 验证 world→screen 中心/半径、priority、1-light low tier、amount 中点、owner cancel restore、owner light removal、非法 falloff 和 clear；Scene B 真实 Orthographic camera 下注册 world light，完整回归再次输出 `[GameKit][Integration] vertical slice passed`，回标题再 Continue 后只存在新 scene owner 灯。恢复 `integration_test = 0` 后 Editor Build 仍为 `success: true`、`issues: []`。

### 13.7 已落地决策摘要：Editor HTTP Bridge 采用只读开放、写入 session token 与固定资源根

评审日期：2026-08-22。

需求证明：AI Agent、命令行工具与人工 Editor 菜单需要共享同一套 Story 校验和模板创建能力。当前 Defold Editor 已公开实验性本地 HTTP Server 和 `/openapi.json`，`.editor_script` 又能通过 `get_http_server_routes()` 添加 route；因此无需另起常驻服务或让 Agent 直接修改 Editor 未保存的资源状态。

信任边界与决定：

1. `status`、Story 校验、缺失本地化检查、资产校验与 ID 规范化为纯读取/纯计算，不需要 token，也不产生文件或 Editor state 变化。
2. 创建、数据库更新、build 与 test_scene route 需要当前 extension session 的 `x-gamekit-token`。token 只打印在本地 Editor Console，不由任何 GameKit route 返回，每次 Reload Extensions 都会轮换；它同步到 encrypted project preference，只允许已经持有 Editor `/eval` bearer token 的本地客户端在 Console 清空后恢复。这用于防止同机无意写入，不把实验性 Editor Server 冒充公网安全服务。
3. 创建只接受 stable snake_case ID，route 不接受目录参数；Narrative Scene、Character、Dialogue、Sprite Shader Material 分别落到 project-scoped `gamekit_tools.content_root` 派生的 `story/`、`characters/`、`dialogue/`、`shaders/` 固定根。默认仍为 `/game`；已存在任一目标一律拒绝，不提供 overwrite、delete、shell 或 request-body arbitrary path。
4. Story/Locale 内容通过 Editor 的内存 `text` 属性读取，所以校验包含未保存修改；执行采用空 Lua environment，只支持 data-only 返回表，避免内容文件在工具上下文访问任意全局。
5. `editor.create_resources()` 是 Defold 官方磁盘创建 API而非 transaction step，无法撤销。首版用 duplicate guard、小粒度变更、打开新资源和审计日志降低风险；Story Database 已在既有文件更新时使用 `editor.transact({editor.tx.set(...)})` 保持 undo。
6. `test_scene` 不直接启动 proxy collection，而是只在 lifecycle hook 明确报告 target stopped 时临时追加配置的 `<editor_scene_config>=<id>`（默认 `gamekit.editor_scene`），启动正常 Main Bootstrap 并立即恢复 Engine Arguments。collection 必须是 `<content_root>/<stable_id>.collection`；工具不跨平台强杀进程，目标运行中或状态未知就拒绝。
7. Editor build/bundle hooks 调用同一资产校验并能中止无效构建；Bob 不执行 hook，因此 Python 3.11-compatible 离线 CLI 独立检查 data-only Lua、Story 图、本地化、资源与生成数据库新鲜度。
8. Editor HTTP API 官方标注 experimental；每次 Defold 升级都必须重新读取当前实例 `/openapi.json` 并重跑 route/build 测试。不得把 Editor 端口暴露到不可信网络。

验收证据：真实 Editor reload 后输出 bridge URL 与新 token；`GET /gamekit/status` 返回 bridge/GameKit 版本、target、写 token 要求与标准化 layout；`validate_story` 对 demo 返回 valid、`check_missing_localization` 统计六个引用且零缺失、`generate_id` 返回 `chapter_01_rooftop`。Phase 5 初始固定清单的 `validate_assets` 检查 10 项并留有 `build:10:1:0` hook 证据；Phase 6 移除 demo_story 双重必需项并改成可配置 layout 后检查 9 项、1 Story、0 Character 且零问题。Story Database 以 undoable update 生成。无 token 创建为 403，正确 token 对既有资源为 422 且未覆盖。Shader 三件套镜像与生成文本逐字一致并编译通过。Run Selected Scene 新建 dmengine 进程，恢复 Engine Arguments，在正常 Bootstrap 下输出 `editor scene launch scene_a`、SceneProbe init、Scene active 且零 ERROR。离线 content/package/API/benchmark parser 共十二个 Python 单测通过；最终普通游戏 Build 为 `success: true`、`issues: []`。

### 13.8 已落地决策摘要：Library 单一命名空间、宿主 composition 与确定性 release

评审日期：2026-08-22。

Defold 官方 Library Project 契约确认：依赖项目只导出 `library.include_dirs` 指定目录；导出目录内的资源若引用目录外文件会形成 broken reference；同名 include dir 在多依赖中会发生 last-one-wins 冲突；release URL 应锁定具体版本而不是移动分支。Library 内 `.editor_script` command 会自动发现，但根级 lifecycle hook 不会自动安装，消费项目必须显式组合。独立 Bob resolve 进一步实证 Library 自身 `game.project` 的 dependency URL 不会递归安装，消费者必须显式声明 GameKit 与所选模块的直接依赖集合。

决策：

1. 只导出 `gamekit`，不用常见的 `assets`、`main`、`utils` 多根，减少冲突并使所有公共路径可识别。
2. GameKit 不拥有消费项目 Bootstrap。Host 负责输入资源、proxy registry、GUI/Sound/Camera URLs、Story/locale/media 和 service composition；Library 提供模块、通用 bridge/material/render 资源与契约。
3. 导出 Proto 资源只能引用 `/gamekit/`、`/builtins/` 或 `game.project` 已 release-lock 的 `/lang/`、`/event/`、`/druid/`、`/orthographic/`、`/tweener/` 根。package gate 拒绝 `/game/`、`/main/`、`/input/`、`/assets/`。
4. `0.6.0` 前仍允许按 changelog 的 minor break；patch 保持同 minor 兼容。1.0 后公共破坏必须 major。弃用至少保留一个 minor、记录替代/移除目标并在可行处一次性告警；save schema 单独逐版迁移。
5. Release archive 使用确定排序、1980 固定 ZIP 时间、统一 file mode 和 Deflate level，输出 SHA-256；同一工作树重复打包必须 byte-identical。
6. 独立消费证据必须来自第二 project root 经 URL resolve 的 archive，不能用原项目本地 `/gamekit/` shadow、主项目 Build 或手工拷贝冒充。该 gate 已由 Windows x86_64 headless fixture 完成；consumer 明确声明 Lang 5、Orthographic 3.6.3、Tweener 6。Druid adapter 才额外要求 Event 21 与 Druid 1.2.6。
7. 独立 core headless 通过不代表 graphical debug/release 或 native-extension custom engine 自动通过；这些路径当前在 GameKit Lua 之前遇到 engine assertion，且 no-GameKit baseline 已复现 graphical 两变体，必须作为单独环境/兼容行保留，不得降格为普通警告或错误归因给 GameKit。

---

## 14. 原始回答完整性追踪矩阵

| 原始回答主题 | 本文位置 | 状态 |
|---|---|---|
| Defold 作为轻量运行时，上层建立自有框架 | 第 1、2、4 节 | 已纳入 |
| Core：app/service/event/task/signal/config/log/debug | 6.1、Phase 0 | 已纳入 |
| 不依赖 collection 内 `init()` 顺序 | 5.3、Phase 0 | 已核对官方文档 |
| 函数调用 / Event / `msg.post()` 三类通信边界 | 5.2 | 已纳入 |
| Scene 与 Collection Proxy 生命周期 | 6.2、Phase 1 | 已纳入并补充风险 |
| `goto/push/pop/reload/preload` | 6.2、Phase 1、ADR | 已纳入 |
| State 三域与 Save 版本迁移 | 6.3、Phase 1、9.5 | 已纳入 |
| Narrative 九种基础命令 | 6.4、Phase 2 | 全部纳入 |
| Command Registry 解耦表现模块 | 6.4、Phase 2 | 已纳入 |
| UI Framework、Widgets、Screens | 6.5、Phase 3 | 全部纳入 |
| Input Logical Action 与 Context | 6.6、Phase 1 | 已纳入并修正当前配置事实 |
| Audio 分类与 crossfade | 6.7、Phase 3 | 已纳入 |
| Camera 功能 | 6.8、Phase 3 | 已纳入 |
| Sequence / 轻量 Timeline | 6.9、Phase 3 | 已纳入 |
| TA/Shader 十一项首批效果 | 6.11、Phase 4 | 全部纳入 |
| Interaction 统一热点/NPC/门/物品 | 6.10、Phase 3 | 已纳入 |
| 数据驱动、Character、Story、Localization | 5.5、9、Phase 2 | 已纳入 |
| Editor `.editor_script` 工具 | Phase 5 | 全部纳入 |
| `/openapi.json` 与自定义 HTTP routes | Phase 5、ADR 13.7 | 十二 route、token、build/test_scene 均已实现并实测 |
| GameKit 与具体 game 分离 | 4.3 | 已纳入 |
| Library Project 与 release 锁定 | Phase 6 | 已纳入并扩展发布验收 |
| 暂不做 ECS/BT/物理/大编辑器/Renderer/Native/网络 | 第 11 节 | 全部纳入 |
| 原 Phase 0–5 顺序 | 第 7 节 | 完整保留并增加 Phase 6 |
| 下一步先打通 core/bootstrap/service/event/scene | 第 15 节 | 已完成并有构建/运行证据 |

---

## 15. 已完成里程碑与下一执行目标

原回答最后提出的第一条地基链路已经完成：

```text
gamekit/core
    + bootstrap
    + service
    + event
    + scene
    → scene.go_to("xxx")
    → Collection Proxy load/proxy_loaded/init/enable
    → 可控 unload/proxy_unloaded
```

完成结果：

1. 已建立 Core 契约、模块目录、Game 门面和运行时自测。
2. 已把 `main.collection` 改造成最小 Bootstrap。
3. 已创建两个唯一 world name 的测试 collection、两个 proxy 和 Scene Registry。
4. 已实现 `scene.go_to()`、异步加载、初始化、启用、卸载和最后请求优先的排队策略。
5. 已通过 Defold Editor 构建，结果为 `success: true`、`issues: []`。
6. 已从控制台验证 Scene A 初始化、卸载、Scene B 初始化以及 App/Service 关闭。
7. 已新增 `/gamekit/README.md` 说明当前 API 与生命周期。

Phase 1 已继续完成：

8. `game.project` 已正式配置 `/input/game.input_bindingc`，键盘与鼠标统一为 Logical Action。
9. 已实现 Gameplay、Dialogue、Menu、Cutscene、Debug Context，以及严格的 token/owner 栈所有权；场景事务期间自动冻结 Gameplay 输入。
10. 已实现 `global`、`scene`、`runtime` 三域，持久快照只包含前两域，恢复时清空临时 runtime 状态。
11. 已实现 `save_version = 1`、slot、quick save/load、元数据、payload validator、逐版本 migration、未来版本拒绝和 A/B 双代损坏回退。
12. Foundation 运行时测试已覆盖 Context 顺序错误、State 域隔离、双代读取、最新代损坏回退、v1 → v2 迁移和未来版本拒绝。
13. 已进行两次独立 Editor Build：第一次运行 `Scene A → Scene B → quick save revision 1`；第二次运行从磁盘加载 revision 1 并直接恢复 Scene B，随后写入 revision 2。两次均为 `success: true`、`issues: []`。
14. 已新增独立 `title` Collection Proxy 与纯展示 GUI；GUI 只接收 `title_model` / `logical_input` 消息并回传 `new_game` / `continue` 意图，不直接依赖游戏逻辑模块。
15. 已新增 Bootstrap 常驻过渡 GUI 和 Transition Service adapter，Scene 事务现在执行 `fade out → unload → load → init/enable → fade in`，并在整个事务期间保持 Cutscene Input Context。
16. Title 启动日志已验证 `loading title → fade_in → active title → Menu Context`；包含新资源的 Editor Build 为 `success: true`、`issues: []`。

Phase 2 当前完成：

17. 已实现 Story 深拷贝 Loader、稳定 ID Validator、Command Registry、Story Context 和无类型硬编码的 Runner。
18. 九个基础命令 `Say/Choice/Set/If/Jump/Call/Wait/Signal/End` 已全部实现；`End` 在调用栈非空时作为 return，在栈空时结束章节。
19. Runner 已实现 pause/resume、Say advance、Choice 单次提交、Wait update/skip、cancel、即时命令上限、snapshot/restore 和 external wait。
20. Validator 已验证未知命令、缺失字段、重复 ID、缺失跳转目标、缺失 localization key、不可达节点警告和无 End 路径的循环风险。
21. `gamekit.tests.narrative_test` 已运行通过，日志证明恢复调用栈后 Signal 只执行一次，恶性立即循环被限制并进入 error phase。
22. 已增加 Defold Lang 5 release 依赖、刷新本地与 Editor libraries，并通过 `gamekit.localization.localization` 隔离第三方 API。
23. 已新增纯消息驱动 Dialogue GUI、demo Story、English locale 和可扩展 Scene command；Narrative 变量写入 State，存档包含 cursor/call stack/wait/Choices，外部 Scene wait 带可恢复目标。
24. 包含 Localization/Narrative/Dialogue 的 Editor Build 为 `success: true`、`issues: []`；启动日志显示 `localization → input → state → transition → scene → narrative → save` 的确定性服务顺序。

Phase 3 当前完成：

25. 已按 Asset Store-first 规则评审并锁定 Defold Event 21、Druid 1.2.6、Orthographic 3.6.3 与 Defold Tweener 6；依赖刷新和 Editor Fetch Libraries 全部成功。
26. 已实现 owner/token Screen LIFO 栈与 Druid GUI adapter；Title、Dialogue、Pause、Settings 均保持纯消息 view，Pause/Settings 使用 Druid Button，但业务逻辑只接收 `ui_intent`。
27. 已实现 Audio clip registry、master/category 音量、mute、pause、fade、crossfade、owner cleanup 和可存档 settings；演示接入 Kenney `sfx_select` 与 `sfx_magic` Sound 组件。
28. 已实现 Camera facade、base/overlay 状态栈、严格 LIFO owner、移动、缩放、跟随、震动、坐标换算和暂停；Orthographic 被隔离在 backend，跨 collection 移动通过 Camera Bridge 消息完成。
29. 已实现按 `dt` 驱动的 Sequence：serial、parallel、call、wait、tween、custom、skip、cancel、cancel_owner、pause 和 exactly-once finish/cancel；Sequence 场景卸载时按 owner 清理。
30. 已实现 Interaction kind/instance registry、范围、优先级、enabled/can_activate、activate/activate_best 和场景组件注册；同一数据模型已经实例化为 photo、NPC、door。
31. Narrative 新增 `audio/camera/sequence/interaction/fx` 扩展命令，均通过 Context Signal 调度，不修改 Runner；demo Story 已实际组合声音、震动、FX 占位、外部 Sequence wait 与 Scene command。
32. Pause 会同步冻结 Collection Proxy time step、State play time、Narrative、Sequence 和 Camera motion，同时保持 Menu/UI 输入；Settings 可以 mute 与调整 master volume，并随 quick save 恢复。
33. `gamekit.tests.presentation_test` 覆盖 Sequence 顺序/取消/跳过、Audio crossfade/settings、Camera 栈/移动、Screen LIFO 和 Interaction 候选选择，运行日志为 passed。
34. 默认关闭的 `[gamekit] integration_test` 回归已经在真实 Defold Engine 中完成 `Title → New Game → Say → Choice → Audio/Camera/FX → Scene B → Sequence → Pause/Settings → Save → Title → Continue`，最终日志为 `[GameKit][Integration] vertical slice passed`。
35. 集成测试发现并修复跨 proxy world `go.set_position()` 违规以及销毁期主 socket 先退出的边缘；连续两次最终 Editor Build 均为 `success: true`、`issues: []`，中间一次固定版本 shutdown 完整逆序且无 error。

Phase 4 当前完成的子阶段：

36. 已按 Asset Store-first 审查 Sharp Sprite 1.0.0、Dissolve FX 1.2.0、Light and Shadows v0.9 与 DefBlend；结合官方 Material/Shader/GO 常量规则，决定不为组件语义效果引入专项或全局材质依赖，形成 ADR 13.4。
37. 已实现统一 `gamekit_sprite` Shader/Material；一个 sampler 内组合 tint/fade、grayscale、palette-level quantization、outline、procedural dissolve 和 component flash，明确固定叠加顺序、参数范围及 outline atlas padding/texel-step 约束。
38. 已实现 `gamekit.fx.fx` Service 与 Collection Proxy-local `effect.script` Bridge；FX 动画复用 Sequence 的 easing、暂停、skip/cancel 与 owner cleanup，取消时恢复完整目标模型，内容层不出现 material constant 或跨 world `go.set()`。
39. 持久 Transition GUI 已增加独立 screen flash 节点；Narrative `fx` 命令已从占位事件升级为真实全屏效果，Scene B 则用 Kenney 角色 Sprite 演示 palette、outline 与 dissolve 组合。
40. `presentation_test` 新增 FX 设置/动画/取消恢复/范围错误/全屏 Flash 回归；包含 Scene B Target 注册、卸载注销、Continue 后重注册的完整自动纵向测试再次输出 `[GameKit][Integration] vertical slice passed`。
41. 临时测试开关已恢复为 `[gamekit] integration_test = 0`；恢复后的 Defold Editor Build 为 `success: true`、`issues: []`，正常启动停留 Title。

Phase 4 Render Target 后处理子阶段继续完成：

42. 已依据官方 Render manual、公开 `render` API 与官方 post-processing 示例确认完整画面采样需求；Asset Store 没有匹配的 release-locked 轻量五效果组合库，建立 ADR 13.5 并明确自定义 Render Script 的必要性、兼容面与双层回退。
43. 已实现 `/gamekit/fx/postprocess.lua`，统一管理 vignette、blur、glitch、chromatic 与 pixelate 的默认模型、参数范围、Sequence 动画、owner cancellation、取消恢复、pause-aware time、clear/shutdown 和 `low/medium/high` 质量档位。
44. 已实现 `/gamekit/render/gamekit.render_script`、Render resource、post shader/material/model 与主集合 full-screen GO；活跃时单 Render Target 捕获完整场景并以一个 sampler/一个 composite draw 组合五效果，停用时直接绘制 backbuffer。
45. Render Target 可随窗口和质量档位重建，并在 graphics context restore 后重新创建；后处理固定顺序、采样成本、GUI 包含关系、内存估算边界和默认 Renderer 结构级回退均已写入 `/gamekit/fx/README.md`。
46. `main/bootstrap.script` 已让无组件目标的 Narrative FX 进入 post-process，并在 Scene B arrival 演示 vignette/chromatic；pause、scene unload、Continue 和 shutdown 都接入确定性清理。
47. `presentation_test` 已覆盖五效果、动画中点、owner restore、三档质量、glitch clock pause、clear/backend 与错误路径；打开集成测试后的真实 Engine 回归再次输出 `[GameKit][Integration] vertical slice passed`，Target 注销/重注册和 post model 清理均通过。
48. 集成开关再次恢复为 `0` 后，使用自定义 Render Script 的正常启动构建返回 `success: true`、`issues: []`，服务启动并稳定停留 Title；正式启动段无运行时错误。

Phase 4 无阴影 2D Lighting 子阶段继续完成：

49. 已再次执行 Asset Store-first 评审：Light and Shadows v0.9、Illumination 1.0.3 与 Defold PBR 0.1.0 都是 3D forward-lighting/material/renderer 体系，和当前平面 2D、单 composite pass、无 cast-shadow 需求不匹配；不安装依赖并形成 ADR 13.6。
50. 已新增 `/gamekit/fx/lighting.lua`，提供环境光、world/screen 径向点光注册/更新/注销、Camera 投影半径换算、priority 稳定筛选、enabled/owner、amount Sequence 动画、pause、cancel restore、clear/shutdown 与 `1/2/4` 灯质量限制。
51. Lighting uniforms 已并入现有 post shader，固定顺序更新为 `pixelate → glitch → blur → chromatic → lighting → vignette`；最多四盏径向光只增加算术，不增加 sampler、Render Target、shadow map、normal map 或独立 draw。
52. Scene B 已增加 world-space 魔法光氛围示例；scene unload 通过 owner 移除旧灯，Continue 只注册新灯。presentation test 和完整纵向回归均通过，后者再次输出 `[GameKit][Integration] vertical slice passed`。
53. 临时开关恢复为 `0` 后 Editor Build 返回 `success: true`、`issues: []`。Lighting 的无阴影能力边界、坐标/半径契约、完整 GUI 受光影响、性能档位和未来阴影需求触发条件已写入模块文档与总纲。

Phase 4 desktop 性能基准继续完成：

54. 已新增默认关闭的 `/gamekit/fx/benchmark.lua` 与 `[gamekit] fx_benchmark = 0`；开启后自动完成纵向切片，再依次运行 direct、high/full、low/full 三档，每档预热 90 帧、采样 180 帧、记录 dt/CPU/working set 并调用官方 `profiler.dump_frame()`。
55. 2026-08-22 在 Defold 1.13.1、Windows 10 19045、Ryzen 7 3700X、RTX 3060 Ti、960×640 下实测：direct 平均 0.679 ms、Defold dumped frame 0.712 ms、1 draw call；high/full 平均 0.816 ms、dump 0.634 ms、2 draw calls；low/full 平均 0.808 ms、dump 0.640 ms、2 draw calls。
56. high/full 使用 960×640 Target 与四灯，low/full 使用 480×320 Target 与一灯，均组合 vignette、九采样 blur、glitch、chromatic、pixelate 和 Lighting；工作集分别约 317.14/317.18 MB。该数据只作为本机相对回归，不外推移动 GPU 容量。
57. 基准完成后会自动清理全部 FX/Lighting；临时配置已恢复为 `fx_benchmark = 0`，默认构建路径不运行性能采样。完整原始条件、数值、可靠结论和限制已写入 `/gamekit/fx/README.md`。

Phase 4 HTML5/WASM 验收继续完成：

58. 已增加 `/gamekit/fx/html5_benchmark.settings`，只覆盖 `fx_benchmark = 1`；正常 `game.project` 继续保持 `integration_test = 0`、`fx_benchmark = 0`，不会把测试入口带入普通启动路径。
59. 已使用官方 Bob 1.13.1 打包 `wasm-web` debug bundle，经本地 HTTP 在真实 Chromium Runtime 创建 1600×847 canvas；GameKit 全部测试、纵向切片以及三 profile 自动基准完整结束，日志包含 `[GameKit][Integration] vertical slice passed` 与 `[GameKit][FXBenchmark] completed`。
60. HTML5 实测 direct 为 16.681 ms / 59.95 FPS，high/full 为 16.766 ms / 59.65 FPS，low/full 为 16.680 ms / 59.95 FPS；low 目标为 800×423 且只选一灯，high 目标为 1600×847 且选四灯。high 保留一次 33.333 ms 样本，low 最大 17.200 ms。
61. 浏览器运行受 VSync 约束，HTML5 不提供 desktop process CPU/working-set profiler 数据，因此该结果用于证明 WebGL/WASM 兼容、Shader 编译、完整生命周期与真实降级路径，不宣称低端 GPU 容量。浏览器 console 无 warning/error，唯一 `/favicon.ico` 404 与游戏 bundle 无关；详细边界已写入 FX README。
62. Phase 4 验收项全部完成：内容代码不管理材质/Render Target，Narrative/Sequence 可调用并正确取消，Windows desktop 与 HTML5 low 受限配置均有基线，自定义 Render Script 具备必要性、兼容影响与双层回退 ADR。`GameKit v0.4` 的实现范围完成；cast shadow、normal map、PBR 与实体低端设备发布结论不在当前承诺中。

Phase 5 第一批 Editor Tools 继续完成：

63. 已新增 `/gamekit/editor/tools.lua` 与 `/gamekit/editor/gamekit_tools.editor_script`；前者复用现有 Narrative 契约提供稳定 ID、Story/Locale 校验、缺失 key 收集和三种模板，后者最终注册十一个菜单命令与十二个 HTTP routes。
64. `Validate Story` 和 `Check Missing Localization` 读取 Editor 内存文本，可检查未保存修改；Story/Locale 在空 Lua environment 中以 data-only 方式执行。demo Story 实测 valid，六个引用全部命中；纯逻辑断言覆盖规范化、非法 ID、缺失 key 和模板内容。
65. 三个创建 route 只接受 stable snake_case ID 并固定写入三个白名单目录；session token 只在 Console 本地输出且 Reload Extensions 轮换。无 token 写入实测 403，正确 token 的重复目标实测 422，未创建或覆盖文件；该信任模型形成 ADR 13.7。
66. 已新增 `/gamekit/editor/README.md`，记录菜单、JSON 请求、route、资源根、undo 限制、审计行为、信任边界和当前非能力。extension reload 成功，最终普通 Editor Build 返回 `success: true`、`issues: []`。

Phase 5 制作工具继续完成：

67. `Validate Assets` 已真实检查 10 个 Editor 目标、1 个 Story、0 个 Character、Scene B Proxy 与关键 Renderer/Input/Bootstrap 资源，结果零 error/warning；`Build Story Database` 生成 `/game/generated/story_database.lua`，稳定排序并对既有文件走 `editor.tx.set()`，duplicate-ID 负例通过。
68. `Create Sprite Shader Material` 已输出固定 `/game/shaders/` 的现代 `.vp/.fp/.material` 原子三件套；`editor_template_example` 与生成文本逐字一致，Defold 编译为 `success: true`、`issues: []`，重复目标返回 422。
69. `POST /gamekit/build` 已在资产校验后返回标准 Editor Build JSON。`Run Selected Scene` 的第一版直接 bootstrap proxy world 时真实暴露 missing `main` socket 错误，已废弃并修正为 Main Bootstrap + `gamekit.editor_scene`；最终 scene_a 新进程、参数恢复、target hook、SceneProbe/Scene active 与零 ERROR 均有证据。
70. 已新增 `/hooks.editor_script`、`gamekit/editor/hooks.lua` 与 `target_state.lua`；build/bundle 前置校验可中止无效内容，target lifecycle 阻止在运行目标上伪启动。build hook 的持久证据为 `build:10:1:0`。
71. 已新增 Python 3.11-compatible `/tools/validate_gamekit.py` 与四个 unittest；离线门禁检查 11 项、1 个 Story、0 个 Character，结果 valid，测试覆盖 data-only parser、禁止 global execution、缺失 localization/未知 target 与真实项目。
72. Phase 5 第一批十项工具目标、菜单、十二 route、hook、离线 CI、文档和失败路径均完成，满足 `GameKit v0.5` 验收。显式 ID modal form 与大型节点编辑器作为后续体验增强，不改变 HTTP exact-ID 自动化契约。

Phase 6 Library 化与硬化继续推进：

73. `game.project` 已增加 `[library] include_dirs = gamekit` 与 `version = 0.6.0`；新增 `gamekit.version` 和根 `CHANGELOG.md`，建立预 1.0/1.0 后语义版本、独立 save schema 与至少一个 minor 的弃用周期。
74. `/gamekit/` 资源反向依赖已经静态清理：demo `ui_select/magic.sound` 移到 `/game/audio/`，media-backed demo character 三件套移到 `/game/fx/`。通用 Camera 对 `/orthographic/` 的引用作为明确 release-lock 依赖保留。
75. `tools/package_gamekit.py` 已构建确定排序/时间/权限/压缩的 release ZIP，并在写入前校验 Proto reference allowlist、版本/诊断/宿主 require 与公共 API baseline；当前 content/package/API/benchmark parser 共十二项 unittest 全部通过，package 单测连续生成两个 archive 并要求逐字节一致。中文文档完成后的最终本地 `gamekit-0.6.0.zip` 含 77 entries、136,478 bytes，连续两次生成的 SHA-256 均为 `a38b7e50d3f99814608960da0ee834233691877595f35cca3d125e0b66a92a1b`；`dist/` 为忽略的生成输出，正式发布时以同一脚本从最终 tag 重建并记录 immutable asset hash。
76. 已新增第二项目，当前路径为仓库外并列工作区 `E:\EmptyProJTest`；它只含自身 `game.project`、Collection/GO/Script/中文说明，通过 URL dependency require `gamekit.version`、`gamekit.core.event` 和 Foundation 测试，成功 marker 后向 `@system:` 发官方 exit message。`tools/verify_library_consumer.py` 可自动复制它、替换临时 URL、serve、resolve、bundle、运行和核对 marker，并支持 standalone Bob JAR 或 Editor classpath JAR 两种官方入口；CI 通过 `--generate-consumer` 使用等价临时 fixture。
77. 已定位 Editor 内含 `com.dynamo.bob.Bob` 的 Defold 1.13.1 application JAR，不再受 standalone Bob 下载失败阻塞。第二项目经本地 HTTP URL 真正 resolve release ZIP 与 Lang/Orthographic/Tweener 三项显式 core 依赖，完成 Windows x86_64 headless build/bundle/fresh runtime，输出 `[GameKit][LibraryConsumer] runtime smoke passed version=0.6.0`。
78. Editor layout 已改为 project-scoped preference；`GET status` 实测 `/game → /content → /game` 派生路径正确，恢复后 `validate_assets checked=9, story_count=1, character_count=0` 且零问题。最新 Defold Editor Build 仍为 `success: true, issues: []`，正常运行四组测试并进入 Title。
79. 已形成根 README、Library/Quick Start/API/Compatibility/Benchmarks/Migration/Troubleshooting 文档组；Windows Editor/headless 与 HTML5 runtime 有 Pass 证据，Linux/macOS 双架构 build-only 为 Pass/runtime unverified，Android/iOS 按实际 bundler 环境错误标记 environment-blocked/runtime unverified；Renderer 非能力与 host composition 责任均已写入。
80. 已新增隔离的 `gamekit/tests/library_benchmark.collection/.go/.script` 与 `tools/verify_library_benchmark.py`。它组合 13 项公共服务并在每个 fresh process 输出 CPU/Lua heap/process memory marker；正式 10 样本全部通过，中位数分别为 2.000 ms、466.551 KB、845,824 B，完整范围/条件写入 `gamekit/BENCHMARKS.md`。默认 `library_benchmark = 0` 保持不变。
81. 已新增 `gamekit/tests/fixtures/save_envelopes.lua` 与 Foundation 断言：v1 fixture 两步迁移到 v3、metadata 记录 source/loaded version、损坏 newest 回退 revision 1、future v99 拒绝，并验证 fixture 未被迁移器原地改写。该测试已在第二消费者的全新进程真实输出 `[GameKit][Test] foundation passed`，运行 gate 完成。
82. 已新增 `gamekit/THIRD_PARTY_NOTICES.md`：五个 release-locked Library 依赖登记为 MIT，Tweener 的 Robert Penner easing 另保留 BSD 3-Clause notice；同时明确 GameKit 根许可证尚未由所有者选择。发布校验现强制三处版本元数据同步、三项诊断均为 0，并拒绝 `gamekit` 代码 require `/game`、`/main`、`/input`、`/assets` 宿主命名空间。
83. 独立 resolve 证明 Defold 不递归安装 Library 自身 `game.project` 中的 dependency URL。安装契约已修正为消费者显式声明 GameKit + Lang 5 + Orthographic 3.6.3 + Tweener 6；只有使用 `gamekit.ui.druid_adapter` 时再声明 Event 21 + Druid 1.2.6。根 reference game 因覆盖 optional adapter 继续保留五项。
84. graphical `debug` 与 `release` consumer bundle 均能生成，但 engine 在首个 Lua marker 之前于 `script_crash.cpp` 触发 `dmCrash::IsInitialized()` assertion；`verify_library_size --variant debug/release` 的 no-GameKit A side 均复现同一错误，排除 GameKit Lua 作为触发源。加入 Event/Druid native extension 的 custom headless engine 也发生相同启动 assertion。这些均保持独立环境/兼容 gate，不以 core headless pass 推断。
85. `tools/verify_library_consumer.run_command()` 已增加默认兼容的 quiet 模式，正式 benchmark 只输出每个解析样本和汇总；新增 marker 唯一性/数字契约单测，避免把重复或歧义日志误收为基线。
86. 已新增 `gamekit/API_BASELINE.json` 与 `tools/validate_public_api.py`，锁定 `0.6.x` 的 33 个公共/SPI 模块、259 个导出符号；packager 在写 ZIP 前拒绝任何静默删除/改名，两个正负单测证明当前表面通过且 missing export 会失败。新增符号允许，删除仍须按 changelog/minor/至少一 minor 弃用流程处理。
87. 已新增 `tools/verify_library_size.py` 并完成 Windows x86_64 headless 最小 consumer A/B：相同 320×180 空白项目、built-in Bootstrap/input 与三项 core dependency 下，B 仅加载 `gamekit.version + gamekit.core.event` 并执行一次事件。两边均独立 resolve/build/bundle/run marker；resource archive 从 45,387 B 增至 49,208 B（+3,821 B），完整 bundle tree 从 8,859,634 B 增至 8,863,609 B（+3,975 B）。该结果不外推到 13-service、Renderer 或 optional native extension。
88. 最终普通 Editor Build 返回 `success: true, issues: []`；离线 validator 为 `checked_resources=11, story_count=1, character_count=0` 且零 error/warning；API baseline 为 33 modules/259 exports；中文文档完成后的最终归档连续两次输出相同的 77 entries、136,478 bytes 与 SHA-256 `a38b7e50d3f99814608960da0ee834233691877595f35cca3d125e0b66a92a1b`。独立 headless consumer 对该最终发布树再次通过 Foundation、Save fixture 与 runtime marker。
89. `verify_library_consumer.py` 已增加 `--platform/--build-only`，真实 release URL 消费者在 Bob 1.13.1 完成 Linux x86_64/arm64、macOS x86_64/arm64 与 `wasm-web` release bundle。Android arm64 已到 AAB/APK 生成但 bundletool 读取临时 JAR 被 Windows access denied；iOS 已到 unsigned `.app` 组装但 Windows 缺少 Bob 调用的 `cp`。Build 与 Runtime 矩阵保持分离，不把交叉编译冒充目标运行。
90. 面向游戏设计师、制作人与 Library 使用者的 13 份英文 Markdown 已完整翻译为中文；原本即为中文的本主总纲已同步审校。翻译保留 API、配置键、资源路径、菜单原名、命令、代码块和法律要求保留的许可证英文原文，并新增中文术语速查。15 份项目 Markdown 的代码围栏与本地链接审计通过；内容校验、公共 API 门禁、十二项 Python 测试、Editor Build 和最终 release ZIP 独立 headless 消费均再次通过。
91. `game.project` 与 `gamekit.version` 已升级到 `1.0.0`，API baseline 从预发布 `0.6.x` line 切换为完整 `1.x` major line；版本组件、字符串、项目版本、CHANGELOG 和 baseline major 的一致性均成为打包硬门禁。
92. 根 `LICENSE.md` 已确认采用 MIT；发布器现在要求且只允许一个非空根许可证，并把它加入归档。新增许可证缺失、许可证归档和 API line 漂移测试后，离线测试总数为十四项。
93. 同一 1.0 发布树的 Windows x86_64 headless 独立消费者已输出 `version=1.0.0` runtime marker；10 进程 benchmark 的 CPU/Lua heap/process memory 中位数更新为 2.000 ms、465.076 KB、839,680 B，最小 A/B 增量更新为 3,817 B 与 3,972 B。
94. 独立消费者已完成 Linux x86_64/arm64、macOS x86_64/arm64、`wasm-web`、Android arm64 AAB 与 iOS x86_64/arm64 unsigned IPA 的 release build-only；所有 Build 与 Runtime 状态继续严格分列。
95. `tools/verify_library_consumer.py` 新增 `--bundle-format`、`--include-optional-ui` 与 `--windows-ios-compat`。后者从仓库 C# 源码在临时目录构建受限 `cp.exe`/`zip.exe`，仅作用于当前 Bob 子进程并覆盖 Bob 1.13.1 的两个固定 iOS 主机命令，不伪装 Apple 签名或目标 runtime。
96. `.github/workflows/verify.yml` 已建立 push/PR 的离线、独立 Runtime、可选 UI、包体与八目标矩阵；`.github/workflows/release.yml` 已建立 tag/source 版本匹配、完整门禁、SHA-256 记录与动态资产名发布流程。当前尚未推送 tag，因此只属于可审查的发布自动化，不属于已完成远端发布。
97. Defold Editor 1.13.1 已在 `1.0.0` 元数据下重新执行完整自动纵向切片；Core、Foundation、Narrative 的 loop error 场景、Presentation 与 Title→Scene A→Scene B→Pause/Settings→Save→Title→Continue 全部通过。随后恢复三项诊断为 `0`，普通 Editor Build 为 `success: true, issues: []`。
98. 1.0 最终本地候选归档连续两次生成相同的 78 entries、140,123 bytes 和 SHA-256 `4da8e3b444efdd1149a057660eaac36a294b1d19c31c5998bf27f75020c1a54b`；ZIP 完整性通过并包含根 `LICENSE.md`。
99. 独立消费 fixture 已从仓库根 `tests/library_consumer/` 迁移为可直接打开的并列工作区 `E:\EmptyProJTest`；源项目填写规范 Release URL，本机自动验证器只在临时副本中替换成本地归档 URL，CI 临时生成等价消费者。仓库根生成目录 `build/` 与旧根 `tests/` 已清理，`/gamekit/tests/` 作为 Library 自测模块继续保留。新增迁移契约测试，防止工具回退到旧路径或污染源消费项目。
100. 用户已把 `gamekit-1.0.0.zip` 上传到无 `v` 标签的 GitHub Release。公开资产经重新下载核对为 140,123 bytes、SHA-256 `4da8e3b444efdd1149a057660eaac36a294b1d19c31c5998bf27f75020c1a54b`，与最终本地归档完全一致；`E:\EmptyProJTest` 又从该公开 URL 完成 Bob build/bundle 和 Windows x86_64 headless fresh-process Runtime，Foundation 与 marker 均通过。

当前已完成 Phase 0—Phase 5，并把 Phase 6 推进到 **`GameKit 1.0.0 已公开发布且公开 URL 独立消费通过`**：Library 边界、1.x API 契约、MIT 许可、确定性归档、公开 Release、独立 core Runtime、optional UI build、跨版本 Save、13-service benchmark、最小 consumer A/B、编辑器纵向切片和八目标交叉构建均有证据。下一执行目标仍属于 Phase 6 的跨平台运行闭环：在真实 Linux/macOS/mobile 目标补 Runtime/签名/设备能力证据；在可复现该环境的条件下解决或上游确认 graphical/custom-engine assertion。上述剩余证据未完成前，不把 Phase 6 标记为“完全完成”。

---

## 16. 工作记录模板

每次开始一个阶段目标时，在任务说明或对应模块文档中记录：

```markdown
## 目标

## 用户可见结果

## 当前事实与依赖

## 公共 API

## 内部状态机/数据流

## 不在本次范围

## 风险与失败恢复

## 验收步骤

## 构建结果

## 后续决策
```

完成后更新本文的阶段状态、实际文件位置、API 变化和 ADR 链接。不要仅以“代码已写”为完成标准；可运行闭环和验收证据才代表完成。

---

## 17. 官方技术依据与长期参考

- [Defold Collection Proxy manual](https://defold.com/manuals/collection-proxy/)
- [Defold Application lifecycle manual](https://defold.com/manuals/application-lifecycle/)
- [Defold Libraries manual](https://defold.com/manuals/libraries/)
- [Defold Editor scripts manual](https://defold.com/manuals/editor-scripts/)
- [Defold Editor overview / Editor Server](https://defold.com/manuals/editor/)
- [Defold Modules manual](https://defold.com/manuals/modules/)
- [Defold Render manual](https://defold.com/manuals/render/)
- [Defold Material manual](https://defold.com/manuals/material/)
- [Defold Shader manual](https://defold.com/manuals/shader/)
- [Defold Native Extensions manual](https://defold.com/manuals/extensions/)
- [原始 ChatGPT 共享对话](https://chatgpt.com/share/6a8922a5-da44-83ea-8401-a06bea5b1ed2)

引用这些资料不代表未来 API 永远不变。每次真正实现 Defold API、资源格式或 Editor API 时，必须重新获取当前官方文档并构建验证。

---

## 18. 主目标确认

从本文建立之日起，本项目的主要长期目标确认为：

> 由我作为首席游戏开发工程师、游戏程序架构师、图形与着色器程序架构师及 TA，基于 Defold 构建一整套服务于个人独立游戏团队的易用、稳定、可复用、数据驱动、可验证、可版本化的游戏开发模块工具库；优先支持快速制作具有创新性的 2D 叙事游戏，并逐步形成 GameKit Runtime、Narrative Toolchain、TA/Shader Framework、Editor Tools 和 AI-assisted Development Workflow 的完整体系。

所有后续实现都应回答三个问题：

1. 它是否让游戏设计、美术或内容制作更简单？
2. 它是否保持稳定边界，使具体游戏不依赖 Defold 底层细节？
3. 它是否通过真实游戏闭环、官方 API 核对和 Defold 构建得到了验证？

若答案不是三个“是”，该实现就尚未达到 GameKit 的完成标准。
