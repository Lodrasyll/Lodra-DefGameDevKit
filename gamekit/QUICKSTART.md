# GameKit 快速开始

本指南会明确区分“可复用 Library”和“参考游戏的组合方式”。GameKit 不会暗中替换项目的 Bootstrap、输入绑定、Renderer 或内容目录结构；宿主只选择并接入自己实际需要的模块。

## 1. 添加 Library 依赖

在消费者项目的 `game.project` 中填写不可变的 release ZIP URL，然后执行 **Project ▸ Fetch Libraries**：

```ini
[project]
dependencies#0 = https://github.com/Lodrasyll/Lodra-DefGameDevKit/releases/download/1.0.0/gamekit-1.0.0.zip
dependencies#1 = https://github.com/Insality/defold-lang/archive/refs/tags/5.zip
dependencies#2 = https://github.com/britzl/defold-orthographic/archive/refs/tags/3.6.3.zip
dependencies#3 = https://github.com/Insality/defold-tweener/archive/refs/tags/6.zip
```

示例域名只用于说明集成契约的形式；真实托管 URL 仍是 Phase 6 发布门禁。本地开发时，可以 clone/copy `/gamekit/` 目录，也可以通过 HTTP 提供 `python tools/package_gamekit.py` 生成的确定性归档。

Defold 不会递归安装 Library 的依赖 URL。因此每个消费者除了 GameKit，还必须声明上面三个核心依赖。如果项目使用 `gamekit.ui.druid_adapter`，还要按照 [`LIBRARY.md`](./LIBRARY.md) 中的精确 URL 声明 Defold Event 21 和 Druid 1.2.6。参考游戏声明全部五项；独立 core fixture 已证明三个依赖是核心最小集合。

并列工作区 `E:\EmptyProJTest` 是可以单独用 Defold Editor 打开的最小消费者。它默认填写已发布的规范 `1.0.0` Release URL；本机自动验证只在系统临时副本中把该 URL 替换成本机构建归档，不修改源项目。仓库 CI 使用 `--generate-consumer` 创建等价临时项目。

## 2. 验证版本

```lua
local version = require("gamekit.version")

assert(version.STRING == "1.0.0")
assert(version.is_compatible(1, 0))
```

`version.is_compatible(major, minimum_minor)` 检查的是 package API 发布线，不验证游戏存档 schema。持久化数据拥有独立的逐版迁移版本。

## 3. 从独立 Core 开始

最小可用集成不依赖 Game Object 初始化顺序；除了显式的 `gamekit.game` facade，不使用隐式单例模块状态：

```lua
local game = require("gamekit.game")
local state = require("gamekit.state.state")

function init(self)
	self.state_state = state.new({
		defaults = {
			global = {},
			scene = {},
			runtime = {},
		},
	})

	game.init({
		services = {
			state.service(self.state_state),
		},
	})
	game.start()
end

function update(self, dt)
	game.update(dt)
end

function final(self)
	if game.is_initialized() then
		game.shutdown()
	end
end
```

通过各模块的 `service(state)` adapter 添加服务。Service Registry 会解析已声明依赖，以确定顺序执行初始化和启动，并按反向顺序关闭。每项服务的可变实例状态必须保存在宿主 script 的 `self` 表中。

## 4. 明确选择宿主集成

| 能力 | 宿主提供 | GameKit 提供 |
|---|---|---|
| Input | Defold binding trigger | 逻辑动作与 owner/token 上下文栈 |
| Scene | Proxy component URL 与稳定场景 ID | 事务状态机、排队、暂停和清理事件 |
| Save | app ID、payload 捕获/恢复/校验与迁移 | A/B generation、验证、metadata 与损坏回退 |
| Localization | locale 数据与语言列表 | Defold Lang 的稳定 facade |
| Narrative | data-only Story 表与表现回调 | 校验、命令、runner、snapshot 与恢复 |
| Audio | Sound component URL 与 clip ID | category/master 策略、fade、crossfade 与 owner 清理 |
| Camera | Orthographic camera bridge URL | 状态栈、跟随、移动、缩放、震动与坐标转换策略 |
| Screen | GUI URL 与消息驱动 view | 与 Input Context 所有权耦合的 modal 栈 |
| Interaction | kind handler 与 component 实例 | 优先级/范围选择和生命周期安全 registry |
| FX | Sprite target、screen GUI URL 与可选 Renderer | 语义化组件/后处理/光照效果与 owner 取消 |

参考组合位于 [`main/bootstrap.script`](../main/bootstrap.script)。它是有意保留的宿主代码，不是隐藏的 Library 依赖。

## 5. 按需启用 Renderer

组件级 Sprite FX 可以独立使用 `/gamekit/fx/gamekit_sprite.material`。全屏后处理和 2D 光照同时需要：

```ini
[bootstrap]
render = /gamekit/render/gamekit.renderc
```

以及 Bootstrap collection 中一个持久存在的 `/gamekit/render/postprocess.go` 实例。当全部后处理/光照 amount 为零时，Render Script 会直接绘制到 backbuffer。修改 predicate、material tag、camera 顺序或 UI 合成前，请先阅读 [`fx/README.md`](./fx/README.md)。

## 6. Editor 与 CI 工具

Editor 会自动发现 Library 中的 `.editor_script` 命令。Build hook 则要求消费者提供根文件：

```lua
return require("gamekit.editor.hooks")
```

内置 hook 默认采用 GameKit 内容约定，也可通过 project-scoped 的 `gamekit_tools.*` preference 配置。Bob 构建不会执行 Editor hook，因此必须把 Python validator 作为独立 CI job。完整 route、token 规则和 preference 见 [`editor/README.md`](./editor/README.md)。

## 7. 首次验收顺序

在认定集成健康前，依次完成：

1. 获取精确的 GameKit release 及显式 core/optional 依赖集合，并提交全部 URL。
2. 在运行时确认 `gamekit.version.STRING`。
3. 使用与 CI 相同的 Defold 版本构建。
4. 先运行最小服务组合，再逐个增加子系统。
5. 构建前验证 Story、本地化和资产。
6. 实际退出场景并关闭应用，证明 owner 清理有效。
7. 写入真实存档，破坏最新 generation，并证明旧 generation 能回退加载。
8. 启用后处理或光照时，在实际目标硬件上重新测量。
