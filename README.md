# ThreeBody

> 一个在 **Godot 4.6**（双精度构建 + Voxel Tools 模块）里开发的三体系统生存 / 演化原型。
> 玩家降落在一颗体素行星上，在三颗恒星的混沌引力下求生：看轨道、等纪元、挖矿、建造、观测。

**[English summary](#english-summary)** · [设计文档](docs/设计纲要.md) · [项目现状](docs/项目现状.md) · [渲染与性能改造](docs/渲染与性能改造_2026-12-23.md) · [天空与全局光照](docs/天空与全局光照_2026-12-23.md) · [地形与轨道 LOD](docs/地形分辨率与轨道LOD_2026-12-23.md) · [性能与微体素近景](docs/性能与微体素LOD_2026-12-24.md) · [立方体地形原型](docs/立方微体素原型_2026-12-24.md) · [体素植被系统](docs/植被系统_2026-12-23.md) · [更新日志](CHANGELOG.md)

当前版本：**`261224.2`**（2026-12-24）

![0.25m 近景微体素地形与球壳大气](docs/render_compare/terrain_micro_ground.png)

> 当前是开发中原型，不是完整成品：没有主菜单、存档、完整科技树和终局飞船流程；水面尚未加入。默认地形档是 **0.25m 近景 micro**（约 128m 视距）；0.5m/512m 的原档改为可选 `quality`，另有 `balanced` 和 `legacy`。启动有加载遮罩，落地/稳定后进入游戏。轨道星球 LOD、加载遮罩和纯测试用飞行工具已存在；主游戏正常流程仍没有飞行/科技解锁。`.2` 新增了实验性**真立方体地形**开关 `--terrain-blocky`（可与 `--terrain-profile=ultra` 组合成 0.125m 方块近景）；它技术上可用，但观感仍偏 Minecraft，默认不启用。默认 0.25m 地形仍是平滑 Transvoxel；球壳大气仍是 sky-only 近似；和 John Lin 的差距见 [性能与微体素近景](docs/性能与微体素LOD_2026-12-24.md) 与 [立方体地形原型](docs/立方微体素原型_2026-12-24.md)。

## 当前有什么

- **三体系统**：从预先筛选的候选池随机抽一组恒星 + 行星初始条件，统一积分器固定步长推进；支持碰撞 / 洛希极限、三颗飞星、冷死等死亡条件。
- **纪元系统**：按三颗恒星对行星的辐射强度判定“长夜 / 恒纪元 / 烈日”，并显示轨道剧变预警、距最近恒星距离。
- **体素行星**：
  - 半径约 3500 的球形星球，默认 **micro 档：近景 0.25m 基础体素**的 Transvoxel 平滑地形，约 128m 视距，LOD0 约 8m；世界形状与 1m 版本一致；
  - 档位可切换：`micro`（0.25m/128m）、`balanced`（0.5m/256m）、`quality`（0.5m/512m）、`legacy`（1m/768m）；命令行 `--terrain-profile=...`，切换需重启；
  - 自动 LOD、地形碰撞、挖 / 放；micro 档首次落地约 4.5s、稳定约 8.6s，加载遮罩约 9.4–10.4s 淡出（详见性能说明）；
  - 实验性真立方体地形：`--terrain-blocky` 用 `VoxelMesherBlocky` 替换 Transvoxel；`--terrain-blocky --terrain-profile=ultra` 得到 0.125m 近景方块（128m 视距）。默认仍是不启用，详见 [立方体地形原型](docs/立方微体素原型_2026-12-24.md)；
  - 草地 / 岩石 / 沙地 / 雪地四套三平面材质，按海拔与坡度混合；
  - 重力方向跟随球心，玩家可在球面任意方向行走；
  - 高空/轨道视角由独立的**低面数全球 LOD** 代替局部体素地形（见下）。
- **体素植被（Blender 管线）**：5 种体素树、2 种灌木、2 种岩石、草丛和可染色的花；用 Blender 脚本生成 GLB，Godot 侧用 MultiMesh 分块流送，带顶点色、风摆、地面空地和树影。树/灌木/岩石的体素网格为 **0.25m**；草改为细 3D 方柱草叶（截面约 2–6cm）。约 1000 棵树、1.7 万丛草、500 朵花（随种子和落点变化），详见 [体素植被系统](docs/植被系统_2026-12-23.md)。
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
  - 默认 `FSR2 60%` 性能模式；植被与地形分批流送。`.6` 把默认地形改为 0.25m 近景 micro 档，并把 0.5m 原档留作可选 `quality`；启动时有加载遮罩，直到玩家落地且帧率稳定才淡出（详见 [性能与微体素近景](docs/性能与微体素LOD_2026-12-24.md)）。
- **轨道 LOD / 飞行测试**：
  - 有效切换高度 = min(4050m, 行星半径 + 当前档位世界视距)：micro 约 3628m、balanced 约 3756m、quality 约 4012m、legacy 4050m；超过后隐藏局部体素地形/植被，用同一 SDF 生成的 256×128 低面数全球网格代替；
  - `tools/flight_probe.tscn` 提供可操作的飞行测试工具（不是正式玩法）：鼠标视角、WASD、Space/Ctrl 径向升降、Shift 加速；`--auto-flight` 可自动升到 4350m 验收；
  - 测试入口：[地形与轨道 LOD](docs/地形分辨率与轨道LOD_2026-12-23.md) 与 [性能与微体素近景](docs/性能与微体素LOD_2026-12-24.md)。
- **地图相机**：按 `M` 切换角色 / 星系地图视角；地图视角会看到轨道 globe。

## 截图

两张图都来自 seed=7，输出 1920×1080，使用项目默认 FSR2 60%。左图是默认 micro 档；右图由飞行测试工具的自动上升路径在约 4350m 处截取，展示 globe、两颗太阳、星空和大气边缘；主游戏正常流程仍不能飞出去。

| 地面 · 0.25m 近景 micro 档 + 球壳大气 | 轨道 · globe + 星空 + 大气边缘 |
|---|---|
| ![0.25m 近景 micro 档](docs/render_compare/terrain_micro_ground.png) | ![轨道 globe 与大气边缘](docs/render_compare/orbital_flight.png) |

启动加载遮罩（micro 档）：

![加载遮罩](docs/render_compare/loading_screen.png)

实验性真立方体地形（默认关闭；近景方块更细，但整体观感偏 Minecraft）：

| 0.25m 方块（blocky micro） | 0.125m 方块（blocky ultra） |
|---|---|
| ![0.25m 方块地形](docs/render_compare/voxel_blocky_micro.png) | ![0.125m 方块地形](docs/render_compare/voxel_blocky_ultra.png) |

`.5` 的 0.5m/512m 地面图仍保留为 `terrain_05m_ground.png`；`.4` 阶段截图保留为 `atmo_ground_hd.png` / `atmo_orbit.png`。`.3` 阶段截图在 [植被系统](docs/植被系统_2026-12-23.md) 中，地形阶段截图在 [渲染与性能改造](docs/渲染与性能改造_2026-12-23.md)。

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
- **261224.2** 实验性 blocky：0.25m 方块约 4.4s 落地、约 9s 遮罩结束、稳定约 215–282 FPS；0.125m ultra 方块约 6.6s 落地、约 12s 遮罩结束、稳定约 248–287 FPS、数据块约 4,908。性能可接受，但观感仍偏 Minecraft；默认不启用。默认平滑 micro 的性能没有因为可选 TYPE 通道而退化（默认不写 TYPE）。
- 轨道 globe（256×128，约 3.3 万顶点）首次生成约 0.36–1.5 秒；高空相机下约 490–620 FPS，但那里本地地形块很少，不是正式轨道性能基准。
- 相机远裁剪面必须控制在约 200000 以内才能稳定使用 SDFGI；原来的 1e8/1e10 会在双精度构建 + SDFGI 下掉设备（[Godot #114677](https://github.com/godotengine/godot/issues/114677)）。
- .2 时首次启动约 6 秒落地、植被约 8–10 秒就绪；.3 的 0.25m 植被和 SDFGI、.5 的 0.5m 地形让首次加载/流送逐级变重；.6 通过 micro 档和加载遮罩把默认体验拉回约 10s 内进入游戏，但生成成本本身没有消失。流送期间仍会出现明显帧时间尖峰。
- 植被规模（seed=7 落点，**0.25m 体素**）：约 1013 棵树、88 个灌木、21 块岩石、1.77 万丛草、536 朵花。草密度 0.92，草格 0.90m；树块 64m、草块 16m。
- 主光阴影改为 4096 贴图、2 splits、400m 距离、soft filter 2；草和花不投影。三颗太阳仍只让最强的一颗投阴影。
- 原生 1080p 画质模式（`--scale=1.0`）在密集植被 + 全阴影下明显更重，建议游玩用默认 FSR2 60%，截图时再开原生。
- LOD 远处原本全空；现在 LOD 5 级全部正常生成，细层在所有 LOD 采样，接缝已修。默认 micro 使用本地 `lod_distance=32`（世界 8m）、`view_distance=512`（世界 128m）；`quality` 仍是 0.5m/512m。
- 地形贴图必须使用 **Lossless** 导入：被重新导入成 VRAM Compressed（s3tc）后，本构建里会采样成黑色地形。10 张地形贴图的 `.import` 已固定为 `compress/mode=0`。

主要可调项：

| 想调整 | 位置 |
|---|---|
| 渲染分辨率 / 上采样 | `project.godot` → `rendering/scaling_3d/*` |
| 地形档位 / 分辨率 / 视距 / LOD / mesh block | `scene/planet/planetvoxel.tscn` 与 `scene/planet/terrain.gd`；命令行 `--terrain-profile=micro|balanced|quality|legacy` |
| 加载遮罩 | `scene/main_scene.tscn` 的 `CanvasLayer/LoadingOverlay`、`script/loading_overlay.gd` |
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
| 植被模型（树/草/花） | `tools/blender/generate_voxel_plants.py`，然后重新导入 GLB |
| 植被风摆 | `scene/vegetation/*_material.tres`、`*.gdshader` |
| 地形贴图配色 | `tools/generate_terrain_textures.py` |

性能模式目前是 **FSR2 60%**。想要原生 1080p，把 `project.godot` 里的 `scaling_3d/scale` 改成 `1.0`，或把 `scaling_3d/mode` 设为 `0` 关闭上采样（帧率会明显下降）。

## 开发工具

```powershell
# 运行期探针：加载真实主场景，打印地形/碰撞/FPS（默认 micro 档）
& "<godot-4.6-voxel-double.exe>" --path . res://tools/runtime_probe.tscn -- --seconds=18 --terrain-seed=7

# 对照档位（quality 较慢，建议 --seconds=35）
& "<godot-4.6-voxel-double.exe>" --path . res://tools/runtime_probe.tscn -- --seconds=18 --terrain-seed=7 --terrain-profile=balanced
& "<godot-4.6-voxel-double.exe>" --path . res://tools/runtime_probe.tscn -- --seconds=35 --terrain-seed=7 --terrain-profile=quality
& "<godot-4.6-voxel-double.exe>" --path . res://tools/runtime_probe.tscn -- --seconds=18 --terrain-seed=7 --terrain-profile=legacy

# 实验性真立方体地形（默认不启用）
& "<godot-4.6-voxel-double.exe>" --path . res://tools/runtime_probe.tscn -- --seconds=14 --terrain-seed=7 --terrain-blocky
& "<godot-4.6-voxel-double.exe>" --path . res://tools/runtime_probe.tscn -- --seconds=22 --terrain-seed=7 --terrain-blocky --terrain-profile=ultra
& "<godot-4.6-voxel-double.exe>" --path . res://tools/visual_capture.tscn -- --wait=18 --timeout=90 --surface-radius=3511 --showcase --terrain-seed=7 --terrain-blocky --terrain-profile=ultra --out=res://docs/render_compare/voxel_blocky_ultra.png

# 固定机位截图（--scale=1.0 为原生画质；不加则用项目默认 FSR2 60%）
& "<godot-4.6-voxel-double.exe>" --path . res://tools/visual_capture.tscn -- --wait=18 --timeout=80 --surface-radius=3511 --showcase --terrain-seed=7 --out=res://docs/render_compare/terrain_micro_ground.png

# 飞行测试：手动上升 / 自动上升到轨道并截图
& "<godot-4.6-voxel-double.exe>" --path . res://tools/flight_probe.tscn
& "<godot-4.6-voxel-double.exe>" --path . res://tools/flight_probe.tscn -- --auto-flight --auto-shot=res://docs/render_compare/orbital_flight.png --terrain-seed=7

# 重新生成地形贴图（需要 Python + numpy + Pillow）
python tools/generate_terrain_textures.py

# 重新生成植被 GLB（需要 Blender 5.x；仓库里已有生成结果）
& "<blender.exe>" --background --factory-startup --python tools/blender/generate_voxel_plants.py -- --out assets/vegetation
& "<godot-4.6-voxel-double.exe>" --headless --path . --import
```

`--terrain-seed` 可以固定地形种子；`--terrain-profile` 切换地形档位；不传时默认 micro / 每次随机种子。`--low-sun` 会把相机放到晨昏线附近，`--face-sun` 会把镜头转向地平线上方的恒星。

## 已知限制 / 下一步

当前版本已经把地形、LOD、光照和第一版体素植被打通；离参考图（图四、图五）那种观感还差的主要是：

1. **树/灌木/岩石没有碰撞**：玩家可以从树干和岩石里穿过去；资源点、观测站的射线也还没按物理层过滤，所以本轮没有直接给植被加碰撞。
2. **植被 LOD / 远景**：树只在 128m、草只在 64m 内存在，没有低模树或 impostor 过渡；森林边缘可能突然消失。
3. **水面**：反射 / SSR、浅深水色、岸线泡沫与波动。
4. **微体素地面 / 真正路径追踪**：默认 micro 已到 0.25m 近景，但仍是 Transvoxel 平滑表面，不是立方微体素地面；高细节范围只有约 8m，视距约 128m。实验性 `--terrain-blocky` 可以换成真立方体（0.25m，或配合 `ultra` 到 0.125m），性能可接受，但观感仍偏 Minecraft，不是 John Lin 的微体素密度；而且方块是全局替换，没有做独立的近场层。0.5m/512m 的 `quality` 仍然很重（约 23 秒稳定）。SDFGI 只是路径追踪的近似，Godot 4.6 没有原生实时路径追踪；John Lin 的定制光线追踪/路径追踪体素引擎是另一条路线，详见 [性能与微体素近景](docs/性能与微体素LOD_2026-12-24.md) 与 [立方体地形原型](docs/立方微体素原型_2026-12-24.md)。
5. **一树块一物种**：64m 树块内是同一种树，森林会有明显的“同种成片”感；可以增加块内多物种或 LOD 分组。
6. **地图视图**：高空会切到轨道 globe，地图视角不再受近景视距限制；但地球/植被/云仍只在 globe 的近似范围内，植被也只在玩家附近 128m 内。
7. **完整玩法**：主菜单、存档、完整科技树、飞船终局、多周目局外成长。
8. **流送平滑性**：首次进入或跨大块时仍有帧时间尖峰；加载遮罩盖住了启动过程，但生成成本仍在。把植被分块生成搬到后台线程、降低生成线程竞争是下一步性能工作。
9. **性能细节**：三颗太阳全开阴影仍然很贵；本轮只做了单投影 + 4096/2 splits/400m 的折中。
10. **飞行与轨道星球 LOD**：目前只有 `tools/flight_probe.tscn` 测试工具（自由相机 + 自动上升）；主游戏正常流程没有飞行解锁、飞船控制、碰撞、再入或轨道力学。globe 是低面数近似（256×128，无微体素/云/圆盘前大气），切换是按当前地形视距自动收紧的硬切。未来需要把高度的 LOD/大气逻辑接到正式飞船和科技树上。
11. **天空是 sky-only 近似**：行星圆盘前没有独立的大气壳层/深度后处理薄雾；云、折射、多次散射和体积光也没有。当前只在行星轮廓外和大气内部产生散射。
12. **和 John Lin 的差距**：他的 Crystal Islands 是围绕动态体素格式/光线追踪管线和路径追踪 GI 的定制引擎演示；我们是 Godot + Voxel Tools 的 SDF/Transvoxel + SDFGI 路线。这需要专用渲染器/资产管线，不是继续加全局分辨率能补的；目前能做的近景微体素、GI/材质和流送优化会继续推进。
13. **blocky 实验的未完成项**：真立方体地形的树/草落点仍按 SDF 采样，没有吸附到方块顶面（约 1m 高度差）；blocky 材质没有平滑地形的法线贴图/精确坡向，远 LOD 方块明显；玩家挖/放虽然切到了 TYPE 通道，但未做完整回归。默认继续用平滑 micro，避免影响正常玩法。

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

Gameplay: land on a 3500 m radius voxel planet, survive changing stellar eras, orbit/era forecasts at the observatory, collect and build resources while a unified KDK integrator evolves the three-body system. Version `261224.1` made the default terrain profile **micro: 0.25 m near-field Transvoxel within about 128 m**, reducing the first load to about 4.5 s to land / 8.6 s to stabilize, with a loading overlay that covers the remaining streaming and hides around 10 s. Version `261224.2` adds an **experimental true-cube terrain mode** (`--terrain-blocky`, optionally with `--terrain-profile=ultra` for 0.125 m cubes): `VoxelMesherBlocky` works with VoxelLodTerrain and the current performance budget, but the cube look at 0.25 m / 0.125 m still reads as Minecraft-like rather than John Lin's microvoxels, so it is **not the default**; the smooth micro profile remains the default. Terrain profiles are selectable with `--terrain-profile=micro|ultra|balanced|quality|legacy` (0.25 m/128 m, 0.125 m/128 m, 0.5 m/256 m, 0.5 m/512 m, 1 m/768 m); `ultra` is mainly for the blocky experiment. The tradeoff is clear: the default view is short and the terrain is still a smooth Transvoxel surface rather than voxel cubes. The **orbital-planet globe LOD** (generated from the same SDF) takes over at the effective switch height `min(4050 m, planet radius + current view distance)`; a **controllable flight test tool** (`tools/flight_probe.tscn`, not normal gameplay) can ascend through the spherical atmosphere into space. The **spherical, altitude-aware atmosphere** remains sky-only (no in-front-of-planet haze shell, clouds, or full KSP flight/reentry), and the globe is low-poly. SDFGI approximates GI; on this double-precision build camera far must stay within roughly 200,000 (see Godot issue #114677), and the orthographic map view disables SDFGI. Trees/bushes/rocks are 0.25 m voxels and grass is thin closed 3D voxels. FSR2 at 60% remains the default. John Lin's Crystal Islands look comes from a bespoke ray-traced/path-traced voxel engine; the architectural gap is documented in the performance and blocky prototype write-ups. See [the sky/atmosphere write-up](docs/天空与全局光照_2026-12-23.md), [the terrain/orbital/flight write-up](docs/地形分辨率与轨道LOD_2026-12-23.md), [the performance/microvoxel write-up](docs/性能与微体素LOD_2026-12-24.md), [the cube prototype write-up](docs/立方微体素原型_2026-12-24.md), [the rendering/performance write-up](docs/渲染与性能改造_2026-12-23.md), and [the vegetation write-up](docs/植被系统_2026-12-23.md).

Current version: `261224.2` (2026-12-24). Release notes are in [CHANGELOG.md](CHANGELOG.md).

The project is Chinese-first: code comments and design docs are mostly in Chinese. Issues and pull requests are welcome.
