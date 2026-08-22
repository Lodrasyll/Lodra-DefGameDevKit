# GameKit 基准与预算

基准是绑定到精确组合、目标和构建的证据，不承诺每个游戏、GPU 或场景都会得到相同数字。

## 测量规则

每条已记录结果必须注明：

- GameKit 与 Defold 版本/commit；
- 平台、架构、build variant，以及已知时的 Renderer backend；
- 相关的 OS、CPU、GPU/driver 和物理设备；
- window/canvas 和 Render Target 分辨率；
- 活动 scene/内容负载与 quality profile；
- sample duration/count，以及结果是否受 VSync 限制；
- 精确的 config override，并在测量后恢复正常默认值。

Engine、shader、资源布局或代表性场景发生变化后，受影响的 baseline 在重新测量前视为失效。

## 发布包 baseline——1.0.0

确定性 Defold dependency archive 由 `python tools/package_gamekit.py` 生成。它只包含 `game.project`、changelog、MIT `LICENSE.md` 和导出的 `/gamekit/` tree，不包含宿主 demo 内容和源资产。

当前 `1.0.0` 源码规模：

- `/gamekit/` 下 75 个文件；
- 49 个 Lua/runtime/editor script，约 290 KB；
- 8 个 Render/Shader/Material/Model 文件，约 24 KB；
- release ZIP 共 78 个 entry；精确压缩字节数与 SHA-256 由打包命令输出，并记录在归档外的主总纲和正式发布记录中。

打包命令会输出精确 byte count 和 byte-level SHA-256。重现性测试分别构建两个 archive，并要求逐字节相同；不允许 timestamp、文件系统排序或 permission 漂移。Archive 有意不嵌入自身 hash，否则会形成自引用。正式发布必须在外部 release record 和仓库级主证据中记录最终 tag tree 的 hash，而不是写进 archive 本身。

这是 source/dependency archive 大小，不是最终游戏 archive 开销。Defold 只构建消费者 build root 可达的资源，因此应用成本取决于宿主实际引用哪些 GameKit component 和 module。

## 最小编译消费者 A/B——Windows headless

记录日期 2026-08-23；Defold/Bob 1.13.1（`574678c`）、`x86_64-win32` headless。`tools/verify_library_size.py` 创建同一个 320×180 空白消费者的两个副本，两者使用相同 built-in Bootstrap/input 和三个 core dependency URL，分别执行 resolve、build、bundle 和 runtime marker：

- A 不 require 任何 GameKit 模块，只安排进程退出；
- B 加载 `gamekit.version` 与 `gamekit.core.event`，创建/发出一次 event，验证版本 `1.0.0` 后退出。

| 产物范围 | Baseline A | 最小 GameKit B | 增量 |
|---|---:|---:|---:|
| Defold resource archive（`.arcd + .arci + .dmanifest`） | 45,387 B | 49,204 B | **3,817 B** |
| 完整 bundle file tree | 8,859,634 B | 8,863,606 B | **3,972 B** |

这组数据隔离了指定目标上最小、已证实的 package/runtime 入口成本。它不测量全部 13 项 service、可选 Druid/Event native-extension engine code、Renderer 资源或生产游戏的可达资源图。Engine、compiler、dependency、public core 或 archive layout 变化后必须重跑 A/B。

`--variant debug` 和 `--variant release` 诊断构建均成功，但 no-GameKit A 侧在第一个 Lua marker 前就于 Defold `script_crash.cpp` assertion。这把当前 graphical 启动失败隔离到本地 Engine/环境路径；不能从 headless 数字推导 graphical size/runtime 结论。

## Runtime 服务组合基准

隔离的 `gamekit/library_benchmark.settings` 会把基准构建的 Bootstrap 替换为 `gamekit/tests/library_benchmark.collection`，使用 Defold built-in render/input 资源，并在输出一个 sample 后退出。正常 `game.project` 不会改变。Fixture 在没有宿主 demo GUI、media 或 Collection Proxy 的情况下构造并启动 13 项公共 GameKit service，然后记录：

- 从 service-state 构造到 `game.start()` 的 CPU 时间，使用 `os.clock()`；
- Lua heap 前后差，使用 `collectgarbage("count")`；
- Process working-set/resident memory 前后差，使用官方 `profiler.get_memory_usage()`。

输出契约：

```text
[GameKit][LibraryBenchmark] version=... services=13 init_cpu_ms=... lua_before_kb=... lua_after_kb=... lua_delta_kb=... memory_before_bytes=... memory_after_bytes=... memory_delta_bytes=...
```

锁定 Windows baseline 于 2026-08-23 使用 `1.0.0` 发布候选重测：Defold/Bob 1.13.1（`574678c`）、x86_64 headless variant、Windows 10 19045、Ryzen 7 3700X。验证器从 release ZIP 创建一个独立消费者，并将 executable 作为 10 个全新进程启动。10/10 均输出恰好一个有效 marker 并成功退出：

| 指标 | 中位数 | 最小值 | 最大值 |
|---|---:|---:|---:|
| 13-service 初始化 CPU | 2.000 ms | 1.000 ms | 2.000 ms |
| Lua heap 增量 | 465.076 KB | 434.236 KB | 470.186 KB |
| Process memory 增量 | 839,680 B | 806,912 B | 892,928 B |

精确命令：`python tools/verify_library_benchmark.py --bob-classpath <Defold-1.13.1-editor-jar> --java <Defold-Java> --samples 10`。正常配置保持 `library_benchmark = 0`；该证据由专用 fixture 拥有，不属于宿主 Bootstrap。

Sample 测量完整参考 service composition，不是单纯 `require()` 成本。OS working-set 增量噪声较大，因此锁定的中位数/范围只作为回归信号，不是跨机器承诺。Service composition、dependency 或 Engine 变化后，应重跑至少 10 个全新进程。

## Renderer baseline——Windows

记录于 2026-08-22：Defold Engine 1.13.1、Windows 10 19045、Ryzen 7 3700X、RTX 3060 Ti、960×640：

| Profile | Render 路径 | 平均采样帧 | Defold dump frame | Draw call |
|---|---|---:|---:|---:|
| direct | backbuffer，无 post/lighting | 0.679 ms | 0.712 ms | 1 |
| high | 全分辨率 composite | 0.816 ms | 0.634 ms | 2 |
| low | 宽高各一半的 composite | 0.808 ms | 0.640 ms | 2 |

这些轻场景数值证明指定 desktop GPU 上的路径切换和低开销，不建立移动预算或重场景上限。精确工具细节和 shader 限制见 [`fx/README.md`](./fx/README.md)。

## Renderer baseline——HTML5

官方 Bob 1.13.1 构建 debug `wasm-web` bundle。真实 Chromium runtime 创建 1600×847 canvas，并完成全部 GameKit 测试、纵向切片和 direct/high/low profile。High 使用完整 canvas target；low 使用 800×423，并选择一盏 light。Browser console 没有 Engine/shader warning/error。

Browser 受 VSync 限制在约 60 FPS。这证明 WebGL 兼容和 quality switching，不代表通用 Web 性能。`profiler.get_memory_usage()` 在 HTML5 上的语义也不同（runtime 报告 allocated bytes），不能与 Windows working set 直接比较。

## 1.0 验收的暂定预算

以下是需要测量的门禁，不是已自动实现的结果：

| 预算 | 建议初始门禁 | 必需证据 |
|---|---:|---|
| 确定性 release archive | 重复构建逐字节一致 | Package unit test + 已发布 SHA-256 |
| Core/完整参考初始化 CPU | 相对锁定 baseline 不得有无法解释的 >20% 回归 | 至少 10 个 fresh-process sample、中位数与范围 |
| 完整 service 启动后的 Lua heap 增量 | 不得有无法解释的 >15% 回归 | 前后强制 GC sample |
| Direct Renderer 开销 | 不活动时不能增加 Render Target/draw call | Profiler frame + Render Script 状态 |
| High composite | 一个 target + 一次 composite draw | Profiler/resource 证据 |
| Low composite | High profile 的 25% 像素数 | 已记录 target 尺寸 |
| Mobile FX | 目标专用帧时间与热预算 | 代表性低端 Android/iOS 硬件 |
| 编译消费者开销 | 锁定最小 A/B；调查无法解释的增长 | 隔离 build/runtime marker 与 archive/bundle delta |

只有具备代表性内容后才能收紧预算。Desktop 通过不能免除 mobile 门禁。
