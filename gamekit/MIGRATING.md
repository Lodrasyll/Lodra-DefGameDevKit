# GameKit 升级迁移指南

本文必须与根 [`CHANGELOG.md`](../CHANGELOG.md) 一起阅读。Package 升级和 Save 数据迁移是两个独立责任。

## 通用升级流程

1. 阅读从当前安装版本到目标版本之间的每一条 changelog。
2. 把依赖替换为不可变的目标 release URL；绝不移动 tag，也不能让同一个 archive 文件名对应不同字节。
3. Fetch Libraries，并在运行时确认 `require("gamekit.version").STRING`。
4. 打开旧存档前，先完成宿主资源和 API migration。
5. 运行离线内容验证和 unit test。
6. 在仍要声明兼容的每个平台构建并运行纵向切片。
7. 加载每个受支持 schema version 的代表性存档，验证迁移后不变量。
8. 把 dependency URL、变更的宿主文件和更新后的 save fixture 一起提交。

## 从 0.5.x 升级到 0.6.0

### Library 导出

`game.project` 现在声明：

```ini
[library]
include_dirs = gamekit
```

只导出 `/gamekit/`。消费者游戏必须拥有自己的 `/main/`、`/game/`、`/input/`、`/assets/` 资源。

### Demo 资源分离

参考游戏中依赖 media 的 definition 已移出导出命名空间：

| 旧宿主引用 | 新引用 |
|---|---|
| `/gamekit/audio/ui_select.sound` | `/game/audio/ui_select.sound` |
| `/gamekit/audio/magic.sound` | `/game/audio/magic.sound` |
| `/gamekit/fx/demo_character.go` | `/game/fx/demo_character.go` |
| `/gamekit/fx/demo_character.sprite` | `/game/fx/demo_character.sprite` |
| `/gamekit/fx/demo_character.atlas` | `/game/fx/demo_character.atlas` |

这些都是 demo asset，从未作为公共 API。Framework 拥有的 `/gamekit/fx/gamekit_sprite.*`、`/gamekit/fx/effect.script`、`/gamekit/render/*` 路径保持稳定。

### Version API

使用 `require("gamekit.version")` 检查 package 兼容性。`game.project [project] version` 是宿主游戏版本，在消费者项目中可以有意与 GameKit 不同。

### Editor 布局 preference

Editor 的创建/验证不再依赖本仓库的精确 demo 文件。默认值保留旧 `/game` 约定；project-scoped preference 可以改变 content root、Bootstrap/input 路径、默认 Story/locale ID 和 selected-scene config key。详见 `editor/README.md`。

`GET /gamekit/status` payload 使用以下字段替换含义不清晰的数字 `version`：

- `bridge_version = 1`
- `gamekit_version = "0.6.0"`
- 规范化 layout 字段

读取 `status.version` 的 client 必须迁移到 `bridge_version`。

### Save 数据

GameKit Save schema 仍为 `1`；本 package release 没有引入 payload migration。Demo 现在把 `project.version` 记录为 metadata，不再使用过时的硬编码 `0.1.0`。Metadata 只供参考，不能替代 `schema_version` validation。

## 弃用契约

`1.0.0` 前，minor release 可以引入已记录的破坏性变更。`1.0.0` 起，公共 API 删除或不兼容语义变更必须提升 major version。两个时期都必须遵守：

- Deprecated API 至少保留一个 minor 发布线；
- Changelog 写明替代方案和目标移除版本；
- 在不会产生逐帧垃圾日志时，尽可能输出 runtime warning；
- Save field 绝不静默改作其他含义；
- 移除 Story command 行为时必须提供 validation 和 migration 指南。

## Save migration 示例

GameKit 要求每个 schema step 都有一个显式函数：

```lua
local save_state = save.new({
	application_id = "my_game",
	current_version = 3,
	migrations = {
		[1] = function(payload)
			payload.settings = payload.settings or { master_volume = 1 }
			return payload
		end,
		[2] = function(payload)
			payload.current_scene = payload.current_scene or "title"
			return payload
		end,
	},
	validate_payload = validate_payload,
})
```

绝不跳过版本，不在验证前修改最新健康 generation，也不接受 future schema。Binary/serialized fixture 应保存在 Library package 外，并同时测试健康数据和“最新 generation 损坏”两种情况。
