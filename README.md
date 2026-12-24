# ThreeBody

> 一个在 **Godot 4.6**（双精度构建 + Voxel Tools 模块）里开发的三体系统生存 / 演化原型。
> 玩家降落在一颗体素行星上，在三颗恒星的混沌引力下求生：看轨道、等纪元、挖矿、建造、观测。

**[English summary](#english-summary)** · [设计文档](docs/设计纲要.md) · [项目现状](docs/项目现状.md) · [渲染与性能改造](docs/渲染与性能改造_2026-12-23.md) · [天空与全局光照](docs/天空与全局光照_2026-12-23.md) · [地形与轨道 LOD](docs/地形分辨率与轨道LOD_2026-12-23.md) · [性能与微体素近景](docs/性能与微体素LOD_2026-12-24.md) · [立方体地形原型](docs/立方微体素原型_2026-12-24.md) · [平滑地表与 NMS 植被 261224.11](docs/平滑地表与NMS植被_2026-12-24.md) · [NMS 视觉第二轮 261224.12](docs/NMS视觉第二轮_2026-12-24.md) · [流送修复与植被重做 261224.13](docs/流送修复与植被重做_2026-12-24.md) · [远近景混合 LOD（旧方块实验）](docs/远近景LOD_2026-12-24.md) · [种子与地形缓存](docs/种子与地形缓存_2026-12-24.md) · [渲染与光影 261224.5](docs/渲染与光影_2026-12-24.md) · [植被系统（旧体素）](docs/植被系统_2026-12-23.md) · [更新日志](CHANGELOG.md)

当前版本：**`261224.13`**（2026-12-24）

![平滑地表与 NMS 方向植被](docs/render_compare/terrain_smooth_default.png)

> 当前是开发中原型，不是完整成品：没有主菜单、存档、完整科技树和终局飞船流程；水面尚未加入。**当前方向已转为平滑地表 + No Man's Sky 方向植被**：默认 0.25m 平滑 micro（近景约 128m），远景 2m 平滑到约 512m；树、草、花、灌木、岩石改为低面数平滑有机模型，不再用 0.25m 方块生成。`.12` 又统一了翡翠/青蓝/琥珀地形色板，给树皮/叶团/岩石加了三平面细节和法线，并把树覆盖扩到 256m、160m 外切远树 LOD。`.13` 修复了移动卡顿（植被采样独立噪声实例 + 行走时一帧最多一个块），并把树重做为伞形/扇形/棕榈/分层树冠，草改为细长弯曲的 14 片叶簇。`--terrain-blocky` 保留为旧实验，不再是默认。世界种子默认保存（seed=7），默认世界缓存随包预热，默认加载约 4.0s。详见 [流送修复与植被重做](docs/流送修复与植被重做_2026-12-24.md)、[NMS 视觉第二轮](docs/NMS视觉第二轮_2026-12-24.md) 与 [种子与地形缓存](docs/种子与地形缓存_2026-12-24.md)。

## 当前有什么

- **三体系统**：从预先筛选的候选池随机抽一组恒星 + 行星初始条件，统一积分器固定步长推进；支持碰撞 / 洛希极限、三颗飞星、冷死等死亡条件。
- **纪元系统**：按三颗恒星对行星的辐射强度判定“长夜 / 恒纪元 / 烈日”，并显示轨道剧变预警、距最近恒星距离。
- **体素行星**：
  - 半径约 3500 的球形星球，默认 **平滑双层地形**：近景 0.25m smooth micro（约 128m 视距），远景 2m 平滑 Transvoxel（约 512m 视距）；不再默认使用方块 LOD；
  - 旧方块实验仍可用：`--terrain-blocky`（`--terrain-profile=ultra|...`）；平滑命令 `--terrain-smooth` 保留；档位可用 `--terrain-profile=micro|ultra|balanced|quality|legacy` 覆盖；
  - 自动 LOD、地形碰撞、挖 / 放；默认加载遮罩约 **4.0s** 淡出，稳定约 330 FPS（详见性能说明）；近景落点约 3509.9m；
  - 世界种子与体素缓存：默认种子保存在 `user://world_terrain.cfg`，近景/远景数据存 `user://terrain_cache/*.sqlite`；默认 seed=7 随包预热，`--terrain-new-seed` 开始新世界；缓存版本 v12；
  - 近景使用 `VoxelMesherBlocky` + `VoxelBlockyLibrary`：ID0 空气，ID1–4 分别是按海拔选的草/岩/沙/雪方块，各有独立贴图材质；远景使用 `VoxelMesherTransvoxel`；远景层不输出 TYPE，近景 blocky 生成器只输出 TYPE；
  - blocky 贴图按世界径向投影采样（详见 [渲染与光影](docs/渲染与光影_2026-12-24.md)）；侧面坡向/接触阴影仍未解决；
  - 重力方向跟随球心，玩家可在球面任意方向行走；
  - 高空/轨道视角由独立的**低面数全球 LOD** 代替局部体素地形（见下）。
- **平滑植被（NMS 方向，Blender 管线）**：5 种低面数平滑树（翠绿伞树、金色扇伞、青绿三层高伞、蓝色棕榈/蕨冠树、紫色分层塔树）、2 种灌木、2 种岩石、细长弯曲草叶簇和星形花；用 `tools/blender/generate_smooth_plants.py` 生成近景与远景树 GLB，Godot 侧用 MultiMesh 分块流送，带顶点色、风摆、地面空地和树影。树覆盖 256m，160m 外切简化树冠 LOD（约 114–157 面）；树皮/叶团/岩石使用三平面细节+法线贴图。约 2,700 棵树、1.7 万丛草、500 朵花（随种子和落点变化），详见 [流送修复与植被重做](docs/流送修复与植被重做_2026-12-24.md)。
- **观测站**：自动选点生成；靠近后按 `F` 可推演未来 120 现实秒的纪元变化（不是“预言机”）。
- **资源与建造**：资源点随机生成、拾取、30 秒原地重生；资源可兑换成 4m 方块建造出来。
- **视觉与性能**（2026-12-23 改造）：
  - 球壳大气（不是天空盒）：星野才用全景贴图；sky shader 对每条视线在 3500m 行星、4200m 大气顶之间做 16 步 Rayleigh/Mie 积分，太阳遮挡/透射、三太阳白昼/夕阳/光晕、随高度从地面过渡到太空，并在大气顶外产生蓝色边缘光。地图视角只显示星空。
  - SDFGI（2 cascades / 0.5m / 96m）近似间接光；Godot 4.6 没有原生路径追踪，这是近似方案。
  - 双精度构建 + SDFGI 需要把相机 `far` 控制在约 200000 以内（详见 [天空与全局光照](docs/天空与全局光照_2026-12-23.md)）；地图正交视角临时关闭 SDFGI。
  - 0.25m 体素树/灌木/岩石、细 3D 草叶和更密的草地；仍无水面、无嵌套 LOD 树。
  - 三颗太阳不同色光照、ACES 色调映射、SSAO、Glow；
  - 远处 LOD 空白修复、LOD 接缝修复、启动等待碰撞、加载与运行性能优化；
  - 主光阴影改为 4096 贴图 / 2 splits / 400m，只让最强的一颗太阳投影；
  - 默认 `FSR2 60%` 性能模式；植被与地形分批流送。`.3` 把默认地形切到 **0.125m blocky ultra**；`.4` 把方块材质改成按海拔分型的草/岩/沙/雪四种 TYPE 和独立贴图材质；`.5` 启用顶点 AO 0.2、把阴影底色提高到 0.12；`.6` 增加 2m 平滑远景层；`.7` 把近景 blocky 完整绘制范围拉回 96m，并让加载遮罩等待近景/远景数据稳定；启动时有加载遮罩，直到地形块稳定且帧率合格才淡出（详见 [远近景混合 LOD](docs/远近景LOD_2026-12-24.md)）。
- **轨道 LOD / 飞行测试**：
  - 有效切换高度 = min(4050m, 行星半径 + 当前档位世界视距)：默认 smooth micro 约 3628m、旧 blocky ultra 约 3596m、balanced 约 3756m、quality 约 4012m、legacy 4050m；超过后隐藏局部体素地形/远景层/植被，用同一 SDF 生成的 256×128 低面数全球网格代替；
  - `tools/flight_probe.tscn` 提供可操作的飞行测试工具（不是正式玩法）：鼠标视角、WASD、Space/Ctrl 径向升降、Shift 加速；`--auto-flight` 可自动升到 4350m 验收；
  - 测试入口：[地形与轨道 LOD](docs/地形分辨率与轨道LOD_2026-12-23.md) 与 [性能与微体素近景](docs/性能与微体素LOD_2026-12-24.md)。
- **地图相机**：按 `M` 切换角色 / 星系地图视角；地图视角会看到轨道 globe。

## 截图

两张图都来自 seed=7，输出 1920×1080，使用项目默认 FSR2 60%。左图是默认平滑地表 + NMS 方向植被；右图由飞行测试工具的自动上升路径在约 4350m 处截取，展示 globe、两颗太阳、星空和大气边缘；主游戏正常流程仍不能飞出去。

| 地面 · 平滑 0.25m + NMS 方向植被 + 2m 远景 | 轨道 · globe + 星空 + 大气边缘 |
|---|---|
| ![默认平滑地表](docs/render_compare/terrain_smooth_default.png) | ![轨道 globe 与大气边缘](docs/render_compare/orbital_flight.png) |

启动加载遮罩：

![加载遮罩](docs/render_compare/loading_screen.png)

旧方块实验（`--terrain-blocky`）仍保留截图；默认不再是方块：

| 默认平滑 + NMS 植被 | 旧 blocky 实验（可选） |
|---|---|
| ![默认平滑地表](docs/render_compare/terrain_smooth_default.png) | ![旧 blocky 实验](docs/render_compare/terrain_blocky_default.png) |

`.5` 的 0.5m/512m 地面图仍保留为 `terrain_05m_ground.png`；`.4` 阶段截图保留为 `atmo_ground_hd.png` / `atmo_orbit.png`。261223.3 阶段截图在 [植被系统](docs/植被系统_2026-12-23.md) 中，地形阶段截图在 [渲染与性能改造](docs/渲染与性能改造_2026-12-23.md)。

## 运行环境

| 项目 | 要求 |
|---|---|
| 引擎 | **Godot 4.6 双精度 + Voxel Tools 模块的自定义构建** |
| 渲染 | Forward+ / D3D12（Windows），显卡支持 Vulkan / D3D12 |
| 平台 | Windows 10/11（当前主要在 Windows 上开发） |
| 素材工具 | Blender 5.x（**只有重新生成植被 GLB 时才需要**；仓库已包含生成结果） |

> 标准版 Godot 4.6 **没有** `VoxelLodTerrain`、`VoxelBuffer` 等类；必须使用带 [Zylann/godot_voxel](https://github.com/Zylann/godot_voxel) 模块且开启双精度（Double Precision）的 4.6 构建。仓库本身不包含引擎二进制。

## 快速开始

### 1. 克隆并打开

```powershell
git clone git@github.com:xunzhuXY/ThreeBodyGame.git
cd ThreeBodyGame
```

用刚才的 Godot 4.6 自定义构建打开 `project.godot`，主场景是 `scene/main_scene.tscn`。

### 2. 准备开局数据（第一次运行必须看）

游戏启动时会按顺序寻找：

1. `user://candidates.bin`：筛好的“合格候选池”（推荐，带 `switches` 字段）；
2. `user://body.bin`：旧版兜底数据。

在 Windows 上，`user://` 对应：

```text
%APPDATA%\Godot\app_userdata\ThreeBody\
```

**方式 A：使用已有候选池**

把你本地已有的 `candidates.bin` 放进上面的目录即可。候选池属于本地运行数据，不随仓库提交。

**方式 B：从仓库里的旧数据兜底（最快）**

```powershell
New-Item -ItemType Directory -Force "$env:APPDATA\Godot\app_userdata\ThreeBody" | Out-Null
Copy-Item .\body.bin "$env:APPDATA\Godot\app_userdata\ThreeBody\body.bin"
```

这样能直接开始，但不会经过“恒纪元 + 白天 + 纪元切换次数”的开局筛选，体验会差一些。

**方式 C：重新生成（耗时较长）**

```powershell
& "<godot-4.6-voxel-double.exe>" --headless --path . --script res://tools/gen_candidates.gd -- --target 40
& "<godot-4.6-voxel-double.exe>" --headless --path . --script res://tools/annotate_pool.gd
```

生成器会把候选写入 `user://candidates.bin`；标注脚本会补上 `switches`（存活期间纪元切换次数），游戏侧用它过滤“至少经历 2 次纪元切换”的局。

### 3. 启动

在编辑器里按 `F6` / `F5`，或：

```powershell
& "<godot-4.6-voxel-double.exe>" --path .
```

启动后玩家会在约 3500m 半径的体素行星上空悬停，等待附近碰撞生成后自动落地；草、树、花会在之后约 8–10 秒内分帧流送出来。

## 操作

| 输入 | 作用 |
|---|---|
| `W A S D` | 移动 |
| 鼠标 | 视角 |
| `Space` | 跳跃 |
| 鼠标左键 | 挖掘体素（`dig`） |
| 鼠标右键 | 放置体素（`place`） |
| `E` | 拾取资源 / 开关头灯 |
| `B` | 消耗 1 个资源建造 4m 方块 |
| `F` | 靠近观测站时预报未来 120 现实秒的纪元变化 |
| `M` | 切换角色视角 / 星系地图视角 |
| `P` | 暂停 / 继续 |
| `Esc` | 释放 / 重新捕获鼠标 |

> 鼠标被捕获时才能环视；按 `Esc` 释放。地图视角下可以右键拖动旋转、滚轮缩放。

## 目录

```text
scene/
  main_scene.tscn        主场景：模型层 + 可见层 + HUD + 暂停
  real_world.tscn        可见世界：行星、三太阳、玩家、环境、相机
  planet/                体素行星、生成器、地形材质、贴图配置
  suns/                  三颗恒星
  model.tscn             不可见的物理天体模型
  vegetation/            植被流送、着色器、风摆材质
  charachter/player.tscn 玩家
script/
  universe.gd            统一 KDK 积分器
  body.gd                天体初始条件、候选池、死亡判定
  orbit_math.gd          轨道推演 / 筛选用纯数学
  era.gd                 纪元判定
  observatory.gd         观测站与分帧预报
  resource_manager.gd    资源点生成 / 重生
  player.gd              移动、挖放、拾取、建造
  ...
assets/terrain/          程序化地形贴图
assets/vegetation/       Blender 生成的体素树/灌木/岩石/草/花 GLB
tools/                   候选生成、地形贴图、Blender 植被生成、截图 / 性能探针
docs/                    设计、现状、变更、渲染性能、植被说明与截图
```

## 渲染、植被与性能（2026-12-24）

地形/光影/LOD 的改造见 [渲染与性能改造_2026-12-23.md](docs/渲染与性能改造_2026-12-23.md)，天空与 SDFGI 的细节见 [天空与全局光照_2026-12-23.md](docs/天空与全局光照_2026-12-23.md)，0.5m 地形、轨道 globe 与飞行测试见 [地形与轨道 LOD](docs/地形分辨率与轨道LOD_2026-12-23.md)，新的 0.25m 近景/档位/加载遮罩见 [性能与微体素近景](docs/性能与微体素LOD_2026-12-24.md)，真立方体地形实验见 [立方体地形原型](docs/立方微体素原型_2026-12-24.md)，植被管线的细节见 [植被系统_2026-12-23.md](docs/植被系统_2026-12-23.md)。

本机（i9-14900HX + RTX 5070 Laptop，DEBUG 运行，1080p）的参考数据：

- 开启 Environment 全局雾时约 6–9 FPS；关闭后恢复 60+ 区间，现用 shader 内距离雾替代。
- **261223.3** 默认性能模式（FSR2 60%）下，冻结机位截图实测约 180–220 FPS（地表天空 + SDFGI + 0.25m 植被）；数值会随恒星候选、窗口焦点和流送变化，不是严格基准。
- **261223.4** 把天空换成 16 步球壳大气积分后，地面冻结机位约 185–240 FPS；4300m 高空测试约 490–555 FPS，但那里加载的近景地形块很少，不是完整行星轨道的性能基准。
- **261223.5** 地形基分辨率 1m → 0.5m：稳定后 `runtime_probe` 约 218 FPS（0.5m 地形 + 0.25m 植被 + SDFGI），但首次加载明显变重：约 17 秒落地、约 23 秒稳定；加载期间 FPS 会掉到个位数，`process_ms` 达数百毫秒。0.5m/512m 现在保留为 `--terrain-profile=quality`。
- **261224.1** 默认地形改为 micro（0.25m/128m）：`runtime_probe` 约 4.5s 落地、8.6s 稳定，加载遮罩约 10.4s 结束，稳定约 263 FPS；数据块从约 18,532 降到约 4,200。代价是视距从 512m 缩到 128m，LOD0 从 32m 缩到 8m。
- 档位实测：balanced（0.5m/256m）约 5.4s 落地、约 9.6s 遮罩结束、稳定约 273 FPS；legacy（1m/768m）约 6.4s 内落地、约 8.1s 遮罩结束、稳定约 262 FPS。`quality` 仍是最慢的一档。
- **261224.2** blocky：0.25m 方块约 4.4s 落地、约 9s 遮罩结束、稳定约 215–282 FPS；0.125m ultra 方块约 6.6s 落地、约 12s 遮罩结束、稳定约 248–287 FPS、数据块约 4,908。当时默认仍未启用。
- **261224.3** 默认切到 blocky ultra（0.125m）：加载遮罩约 11.7s、稳定约 198–223 FPS。第一轮光照调整（环境光 0.65、天空光 0.40、SDFGI 反弹 0.60、曝光 1.20、方块距离雾、阴影底色）已经进入默认场景；顶点 AO 和 SSIL 评估后未启用。
- **261224.4** 方块材质按海拔分成草/岩/沙/雪四种 TYPE，各自独立贴图和材质；默认加载遮罩约 11.0s、稳定约 245 FPS、数据/网格块约 4,944/99。4 个材质带来的绘制调用增加没有明显拖慢帧率；`--terrain-smooth` 仍约 9.4s / 240 FPS。
- **261224.5** 在方块材质上启用顶点 AO 0.2，并把阴影底色从 0.035 提高到 0.12；默认加载遮罩约 10.3s、稳定约 225–228 FPS、数据/网格块约 4,800/99。黑色台阶明显减轻，但侧面/阴影仍有暗部；真正的逐面法线尚未实现。
- **261224.6** 加入 2m 平滑远景层（512m 视距，含碰撞），默认近景 blocky 缩到 64m/仅绘制 32m；加载约 5.0s、稳定约 288 FPS、近景数据/网格块约 888/20。`--terrain-smooth` 回退约 8.7s / 236 FPS。
- **261224.7** 把近景 blocky 完整绘制范围拉回 **96m**（LOD0 半径仍 3m，最后一级 4m 方块），远景仍为 96m 外的 2m 平滑层；加载遮罩现在要求近景/远景数据块/网格块稳定后再消失。加载约 **4.9s**、稳定约 **258 FPS**、近景 888/20、远景 816/20；`--terrain-smooth` 约 10.2s / 240 FPS。近景落点约 3509.7m。
- **261224.8** 默认世界种子固定为 7 并持久化，近景/远景体素数据写入 SQLite 缓存；默认 seed=7 随包预热，首次运行直接复制缓存。加载约 **3.9s**、稳定约 **226 FPS**、近景 4,032/87、远景 816/20；新 seed 第一次约 10.5s，之后再次启动约 3.9s；`--terrain-smooth` 约 10.1s。近景 LOD0 半径 3m→4m，LOD 过渡 0.2s→0.5s，`threads/main/time_budget_ms` 3→8。
- **261224.9** 按用户要求回到 **0.25m 基准**：LOD0 半径提高到 **12m**（此前是 0.125m/4m），12m 内保持 0.25m；缓存升到 v9 并重新预热。默认加载约 **4.7s**、稳定约 **220 FPS**、近景 5,304/64、远景 816/20；新 seed 第一次约 14.0s；`--terrain-smooth` 约 9.7s。
- **261224.10** 用户反馈“近的精细、能看到的地方粗糙”，再把 LOD0 半径从 12m 提高到 **16m**，16m 内保持 0.25m，16–32m 是 0.5m、32–64m 是 1m、64–96m 是 2m；缓存升到 v10 并重新预热 seed=7。默认加载约 **8.3s**、稳定约 **180 FPS**、近景 13,664/160、远景 816/20；新 seed 第一次约 22.0s，之后约 8.3s。
- **261224.11** 放弃继续追 John Lin/体素 LOD，默认回到 **0.25m 平滑 micro + 2m 远景**；树、草、花、灌木、岩石全部换成 NMS 方向的低面数平滑生物模型；缓存升到 v12 并预热平滑 seed=7。默认加载约 **4.0s**、稳定约 **330 FPS**、近景 4,168/80、远景 816/20。`--terrain-blocky` 保留为旧实验。
- **261224.12** NMS 视觉第二轮：地形改为翡翠/青蓝/琥珀三色系；为树皮/叶团/岩石生成 detail+normal 贴图并通过世界空间三平面投影采样；树覆盖 128m→**256m**，160m 外换 3 叶团远树 LOD（约 100 面、不开树影）。树的统计约 2,715 棵，稳定约 **300–320 FPS**，加载约 **4.0s**；缓存仍 v12。
- **261224.13** 修复移动卡顿：`sample_surface_radius()` 改用植被专用噪声实例，不再和地形 worker 抢 `noise_instances`；行走时一帧最多构建一个植被块。自动前进（10m/s）从 **8–121 FPS / 342–568ms process** 恢复到 **280–332 FPS / 13–18ms**；同时重做植被：伞形/扇形/棕榈/分层树冠、细长渐尖草叶、双叶结构灌木/星形花；缓存仍 v12。
- 轨道 globe（256×128，约 3.3 万顶点）首次生成约 0.36–1.5 秒；高空相机下约 490–620 FPS，但那里本地地形块很少，不是正式轨道性能基准。
- 相机远裁剪面必须控制在约 200000 以内才能稳定使用 SDFGI；原来的 1e8/1e10 会在双精度构建 + SDFGI 下掉设备（[Godot #114677](https://github.com/godotengine/godot/issues/114677)）。
- .2 时首次启动约 6 秒落地、植被约 8–10 秒就绪；.3 的 0.25m 植被和 SDFGI、.5 的 0.5m 地形让首次加载/流送逐级变重；261223.6 用 micro 档和加载遮罩把默认体验拉回约 10s 内；261224.3 默认 blocky ultra 约 12s 进入游戏；261224.6 混合 LOD 把默认加载降到约 5s。生成成本本身没有消失，流送期间仍会出现明显帧时间尖峰。
- 植被规模（seed=7 落点，**0.25m 体素**）：约 1013 棵树、88 个灌木、21 块岩石、1.77 万丛草、536 朵花。草密度 0.92，草格 0.90m；树块 64m、草块 16m。
- 主光阴影改为 4096 贴图、2 splits、400m 距离、soft filter 2；草和花不投影。三颗太阳仍只让最强的一颗投阴影。
- 原生 1080p 画质模式（`--scale=1.0`）在密集植被 + 全阴影下明显更重，建议游玩用默认 FSR2 60%，截图时再开原生。
- 现在默认是平滑近景 0.25m micro（`lod_distance=32`、`view_distance=512`，世界约 128m）+ 远景 `VoxelLodTerrainFar`（2m、`view_distance=256`、约 512m）。`--terrain-blocky` 旧实验使用 blocky ultra（0.25m / LOD0 16m / 96m）。`quality` 仍是 0.5m/512m。
- 地形贴图必须使用 **Lossless** 导入：被重新导入成 VRAM Compressed（s3tc）后，本构建里会采样成黑色地形。10 张地形贴图的 `.import` 已固定为 `compress/mode=0`。

主要可调项：

| 想调整 | 位置 |
|---|---|
| 渲染分辨率 / 上采样 | `project.godot` → `rendering/scaling_3d/*` |
| 地形档位 / 风格 / 分辨率 / 视距 / LOD | `scene/planet/planetvoxel.tscn` 与 `scene/planet/terrain.gd`；默认平滑 micro，`--terrain-blocky` 切回旧方块实验；`--terrain-profile=micro|ultra|balanced|quality|legacy` |
| 加载遮罩 | `scene/main_scene.tscn` 的 `CanvasLayer/LoadingOverlay`、`script/loading_overlay.gd` |
| 近景 blocky / 远景平滑层的分辨率、视距、LOD、碰撞 | `scene/planet/planetvoxel.tscn` 的 `VoxelLodTerrain2` / `VoxelLodTerrainFar`、`scene/planet/terrain.gd`、`scene/planet/far_terrain.gd` |
| 远程远景种子同步 / 轨道隐藏 | `scene/planet/far_terrain.gd`（从近景复制 seed）、`scene/planet/orbital_planet.gd` |
| 世界种子 / 体素缓存 / 预热缓存 | `scene/planet/terrain.gd` 的 `_resolve_world_seed()` / `_setup_near_cache()`、`scene/planet/far_terrain.gd`、`assets/terrain_cache/`；`CACHE_VERSION` 变更时旧缓存失效 |
| Blocky 材质 / TYPE 贴图 / AO / 雾 / 阴影底色 | `scene/planet/blocky_terrain.gdshader`、`scene/planet/terrain.gd` 的 `_enable_blocky()` |
| 环境光 / 天空光 / SDFGI 反弹 / 曝光 | `scene/real_world.tscn` 的 Environment |
| 轨道 LOD 切换高度 / 分辨率 / 材质 | `scene/real_world.tscn` 的 `OrbitalPlanet`；`switch_altitude` 是上限，实际值由视距自动收紧 |
| 地形颜色、雪线、岩坡、纹理密度 | `scene/planet/terrain_material.tres` / `shader2.gdshader` |
| 球壳大气高度、密度、散射、曝光 | `scene/planet/planet_sky.gdshader`；`scene/real_world.tscn` 的 SkyMaterial（`atmosphere_top` / `scale_height` / `atmosphere_exposure`） |
| SDFGI 半径 / 精度 / bounce | `scene/real_world.tscn` 的 Environment → `sdfgi_*` |
| SDFGI 相机远平面上限 | `scene/charachter/player.tscn`、`scene/real_world.tscn` 的 `far`（当前 200000） |
| 地图视角的 SDFGI / 星空切换 | `script/cameraswitch.gd` |
| 太阳亮度缩放 | `script/light.gd` → `energy_scale` |
| 只让一颗太阳投阴影 | `script/real_world.gd` → `single_sun_shadow_caster` |
| 主光阴影分辨率 / splits / 距离 | `project.godot` 的 directional shadow 设置；`scene/real_world.tscn` 的三盏灯 |
| 植被密度 / 半径 / 树种 / 空地 | `scene/vegetation/vegetation_manager.gd` 的导出参数 |
| 植被模型（树/草/花） | `tools/blender/generate_smooth_plants.py`，然后重新导入 GLB |
| 植被风摆 | `scene/vegetation/*_material.tres`、`*.gdshader` |
| 地形贴图配色 | `tools/generate_terrain_textures.py` |

性能模式目前是 **FSR2 60%**。想要原生 1080p，把 `project.godot` 里的 `scaling_3d/scale` 改成 `1.0`，或把 `scaling_3d/mode` 设为 `0` 关闭上采样（帧率会明显下降）。

## 开发工具

```powershell
# 运行期探针：加载真实主场景，打印地形/碰撞/FPS（默认平滑 micro 0.25m / 远景 2m）
& "<godot-4.6-voxel-double.exe>" --path . res://tools/runtime_probe.tscn -- --seconds=16 --terrain-seed=7

# 新世界（生成并保存新种子；第一次要重新生成缓存）
& "<godot-4.6-voxel-double.exe>" --path . -- --terrain-new-seed

# 平滑回退（0.25m smooth micro）
& "<godot-4.6-voxel-double.exe>" --path . res://tools/runtime_probe.tscn -- --seconds=14 --terrain-seed=7 --terrain-smooth
& "<godot-4.6-voxel-double.exe>" --path . res://tools/visual_capture.tscn -- --wait=18 --timeout=80 --surface-radius=3511 --showcase --terrain-seed=7 --terrain-smooth --out=res://docs/render_compare/terrain_micro_ground.png

# 对照档位（quality 较慢，建议 --seconds=35）
& "<godot-4.6-voxel-double.exe>" --path . res://tools/runtime_probe.tscn -- --seconds=18 --terrain-seed=7 --terrain-profile=balanced
& "<godot-4.6-voxel-double.exe>" --path . res://tools/runtime_probe.tscn -- --seconds=35 --terrain-seed=7 --terrain-profile=quality
& "<godot-4.6-voxel-double.exe>" --path . res://tools/runtime_probe.tscn -- --seconds=18 --terrain-seed=7 --terrain-profile=legacy

# 默认平滑 + NMS 植被截图
& "<godot-4.6-voxel-double.exe>" --path . res://tools/visual_capture.tscn -- --wait=12 --timeout=80 --surface-radius=3511 --showcase --terrain-seed=7 --out=res://docs/render_compare/terrain_smooth_default.png

# 只看 2m 平滑远景（隐藏近景 blocky）
& "<godot-4.6-voxel-double.exe>" --path . res://tools/visual_capture.tscn -- --wait=12 --timeout=80 --surface-radius=3511 --showcase --terrain-seed=7 --far-only --out=res://docs/render_compare/terrain_far_smooth.png

# 只看 96m 近景 blocky（隐藏远景）
& "<godot-4.6-voxel-double.exe>" --path . res://tools/visual_capture.tscn -- --wait=10 --timeout=80 --surface-radius=3511 --showcase --terrain-seed=7 --near-only --out=res://docs/render_compare/terrain_near_blocky.png



# 飞行测试：手动上升 / 自动上升到轨道并截图
& "<godot-4.6-voxel-double.exe>" --path . res://tools/flight_probe.tscn
& "<godot-4.6-voxel-double.exe>" --path . res://tools/flight_probe.tscn -- --auto-flight --auto-shot=res://docs/render_compare/orbital_flight.png --terrain-seed=7

# 重新生成地形贴图（需要 Python + numpy + Pillow）
python tools/generate_terrain_textures.py

# 重新生成平滑植被 GLB（需要 Blender 5.x；仓库里已有生成结果）
& "D:\software0\steam\steamapps\common\Blender\blender.exe" --background --factory-startup --python tools/blender/generate_smooth_plants.py -- --out assets/vegetation
& "<godot-4.6-voxel-double.exe>" --headless --path . --import
```

`--terrain-seed` 可以固定地形种子（不覆盖默认世界种子）；`--terrain-new-seed` 生成并保存新世界种子；`--terrain-profile` 切换地形档位；默认是平滑 micro + 2m 远景，`--terrain-blocky` 切回旧方块实验，`--terrain-smooth` 保留为兼容切换。默认 seed=7 的缓存随包预热；删除 `user://world_terrain.cfg` 或 `user://terrain_cache/` 可重置/重建。`--far-only` / `--near-only` 只用于截图检查两层。`--low-sun` 会把相机放到晨昏线附近，`--face-sun` 会把镜头转向地平线上方的恒星。

## 已知限制 / 下一步

当前版本已经把平滑地表、LOD、光照和 NMS 方向的第二轮植被/色板/远树 LOD 打通；离完整 NMS 观感还差的主要是：

1. **树/灌木/岩石没有碰撞**：玩家可以从树干和岩石里穿过去；资源点、观测站的射线也还没按物理层过滤，所以本轮没有直接给植被加碰撞。
2. **植被 LOD / 远景**：树覆盖到 256m，160m 外切换为 114–157 面的简化伞形/分层树冠；草/花/灌木/岩石仍只在近处，草只在 64m 内，没有单树 billboard 或 LOD 淡变；跨 64m 树块阈值时可能整块切换。
3. **水面**：反射 / SSR、浅深水色、岸线泡沫与波动。
4. **地形 / 渲染路线**：默认是平滑 0.25m micro（近景约 128m）+ 2m 平滑远景（约 512m）；`--terrain-blocky` 保留旧方块实验。当前不再追 John Lin/体素 LOD。地形贴图仍是旧的写实色板，和鲜艳的 NMS 植被还没有统一；SDFGI 只是路径追踪近似，Godot 4.6 没有原生实时路径追踪，详见 [平滑地表与 NMS 植被](docs/平滑地表与NMS植被_2026-12-24.md)。
5. **一树块一物种**：64m 树块内是同一种树，森林会有明显的“同种成片”感；可以增加块内多物种或 LOD 分组。
6. **地图视图**：高空会切到轨道 globe，地图视角不再受近景视距限制；但地球/植被/云仍只在 globe 的近似范围内，植被也只在玩家附近 128m 内。
7. **完整玩法**：主菜单、存档、完整科技树、飞船终局、多周目局外成长。
8. **流送平滑性**：默认 seed=7 预热缓存下启动约 4.0s；首次无缓存约 10.2s。加载期间仍会掉帧；缓存存的是体素数据，网格/LOD 和植被仍会重建。缓存未自动清理，旧的 seed/profile 数据库会累积。
9. **性能细节**：三颗太阳全开阴影仍然很贵；本轮只做了单投影 + 4096/2 splits/400m 的折中。
10. **飞行与轨道星球 LOD**：目前只有 `tools/flight_probe.tscn` 测试工具（自由相机 + 自动上升）；主游戏正常流程没有飞行解锁、飞船控制、碰撞、再入或轨道力学。globe 是低面数近似（256×128，无微体素/云/圆盘前大气），切换是按当前地形视距自动收紧的硬切。未来需要把高度的 LOD/大气逻辑接到正式飞船和科技树上。
11. **天空是 sky-only 近似**：行星圆盘前没有独立的大气壳层/深度后处理薄雾；云、折射、多次散射和体积光也没有。当前只在行星轮廓外和大气内部产生散射。
12. **目标已调整为 NMS 方向**：当前不再追 John Lin 的体素/路径追踪，也不再以方块 LOD 为默认；目标是平滑地形 + 鲜艳、低面数、有机的植被。`--terrain-blocky` 仅是旧实验保留。
13. **旧 blocky 实验的未完成项**：`--terrain-blocky` 仍会走方块 LOD，存在侧面/接触阴影、方块材质和 LOD0 割裂问题；不再作为默认方向维护。
14. **NMS 植被第三版**：树冠已经是放射状叶盘/伞盖/棕榈叶段/分层叶盘，草是 12 细叶 + 2 宽叶的渐尖簇；但仍是程序化低面数模型，没有正式 UV 烘焙、叶簇卡片或高模贴图；草/花没有远景 LOD，地形仍是近似色板。
15. **导航/碰撞**：植被仍没有碰撞；树/草/花仍只在玩家附近流送；远树 LOD 是低面数近似，不是完整植被系统。

## 版本与更新记录

- 版本格式：**`yymmdd.n`**，例如 `261223.1` = 2026-12-23 当天的第 1 个对外版本。
- 当前版本写在 `project.godot` 的 `application/config/version`，并同步到 README 和 Git tag。
- 每次对外更新都在 [CHANGELOG.md](CHANGELOG.md) 追加一个版本条目，写清新增、修复、性能和兼容性变化。
- 2026-09 的早期开发流水仍保留在 [docs/变更日志.md](docs/变更日志.md)。

## 许可证与第三方

- 仓库现有 `LICENSE` 为 MIT 许可文本（版权归其原作者 Rémi）；如果你希望以其他许可证发布游戏本体，请在合并前确认。
- [Godot Engine](https://godotengine.org)（MIT）
- [Zylann/godot_voxel](https://github.com/Zylann/godot_voxel)（Voxel Tools 模块）
- 仓库 `addons/naejimer_3d_planet_generator` 为行星 / 恒星着色器与噪声的资源包，版权归其作者所有。

## English summary

ThreeBody is a work-in-progress Godot 4.6 voxel survival prototype set in a chaotic three-star system. It requires a **custom Godot 4.6 build with double precision and the Voxel Tools module**; stock Godot does not include the voxel classes.

Gameplay: land on a 3500 m radius voxel planet, survive changing stellar eras, orbit/era forecasts at the observatory, collect and build resources while a unified KDK integrator evolves the three-body system. Version `261224.3` made the **0.125 m true-block terrain (`blocky ultra`) the default**, matching the accepted Teardown-like direction: `VoxelMesherBlocky`, six LOD levels, about 128 m view, and a loading overlay; `--terrain-smooth` falls back to 0.25 m smooth micro. Version `261224.4` upgrades the blocky material to four altitude-selected geometry types (grass/rock/sand/snow) with separate textures and materials, while keeping radial world projection; a first lighting pass adds ambient/sky energy, SDFGI bounce, exposure, distance haze and a small shadow fill. Version `261224.5` enables subtle vertex AO (0.2) and raises the shadow fill to 0.12, reducing the pure-black step sides. Version `261224.6` adds a **2 m smooth Transvoxel far terrain layer** (about 512 m view, with collision) beneath a 0.125 m blocky near field; version `261224.7` expands the fully drawn blocky near field to **96 m** and makes the loading overlay wait until both near and far terrain block counts stabilize. Version `261224.8` persists the world seed (default 7), caches near/far voxel data in SQLite under `user://terrain_cache/`, ships a prewarmed cache for seed 7. Version `261224.9` returned to a **0.25 m base** and raised LOD0 to 12 m; `261224.10` raised it to 16 m. Version `261224.11` abandons the voxel/LOD direction: the default is now a **smooth 0.25 m terrain** with a 2 m far layer, and trees/grass/flowers/bushes/rocks are rebuilt as rounded low-poly NMS-style vegetation with vivid teal/gold/violet palettes. The old blocky mode remains available behind `--terrain-blocky`. Default cached startup is about 4.0 s, about 330 FPS, and the seed-7 prewarmed cache is v12. Version `261224.12` unifies the terrain palette, adds triplanar detail/normal maps to tree bark/leaves/rocks, and extends trees to 256 m with a simplified far LOD beyond 160 m. Version `261224.13` fixes moving hitches by giving vegetation its own surface-noise instances (no contention with terrain workers) and building at most one vegetation chunk per frame after the initial fill; auto-walk now holds about 280–332 FPS at 10 m/s. It also rebuilds the vegetation as umbrella/fan/palm/tiered silhouettes with slender tapered curved grass blades. The default blocky material is still prototype-level: no true per-face normals/slope shading, dark side faces, and around 1 m offsets between SDF-based vegetation and the quantized cube surface. SSIL was evaluated but left off (no clear gain for the cost). The spherical atmosphere remains sky-only; the globe is low-poly; the flight test tool is not gameplay. SDFGI approximates GI; camera far stays around 200,000 on this double-precision build (Godot issue #114677), and the map view disables SDFGI. Trees/bushes/rocks are 0.25 m voxels; FSR2 at 60% remains the default. The John Lin path-traced path is no longer the current target; this phase is rendering/lighting for the accepted blocky world. See [the rendering/lighting write-up](docs/渲染与光影_2026-12-24.md), [the cube prototype write-up](docs/立方微体素原型_2026-12-24.md), [the sky/atmosphere write-up](docs/天空与全局光照_2026-12-23.md), [the terrain/orbital/flight write-up](docs/地形分辨率与轨道LOD_2026-12-23.md), [the performance/microvoxel write-up](docs/性能与微体素LOD_2026-12-24.md), [the rendering/performance write-up](docs/渲染与性能改造_2026-12-23.md), and [the vegetation write-up](docs/植被系统_2026-12-23.md).

Current version: `261224.13` (2026-12-24). Release notes are in [CHANGELOG.md](CHANGELOG.md).

The project is Chinese-first: code comments and design docs are mostly in Chinese. Issues and pull requests are welcome.
