# ThreeBody

> 一个在 **Godot 4.6**（双精度构建 + Voxel Tools 模块）里开发的三体系统生存 / 演化原型。
> 玩家降落在一颗体素行星上，在三颗恒星的混沌引力下求生：看轨道、等纪元、挖矿、建造、观测。

**[English summary](#english-summary)** · [设计文档](docs/设计纲要.md) · [项目现状](docs/项目现状.md) · [渲染与性能改造](docs/渲染与性能改造_2026-12-23.md) · [体素植被系统](docs/植被系统_2026-12-23.md) · [更新日志](CHANGELOG.md)

当前版本：**`261223.2`**（2026-12-23）

![ThreeBody 体素森林](docs/render_compare/forest_quality.png)

> 当前是开发中原型，不是完整成品：没有主菜单、存档、完整科技树和终局飞船流程；水面和行星大气尚未加入，体素植被已有第一版。

## 当前有什么

- **三体系统**：从预先筛选的候选池随机抽一组恒星 + 行星初始条件，统一积分器固定步长推进；支持碰撞 / 洛希极限、三颗飞星、冷死等死亡条件。
- **纪元系统**：按三颗恒星对行星的辐射强度判定“长夜 / 恒纪元 / 烈日”，并显示轨道剧变预警、距最近恒星距离。
- **体素行星**：
  - 半径约 3500 的球形星球，Transvoxel 平滑地形；
  - 自动 LOD、地形碰撞、挖 / 放；
  - 草地 / 岩石 / 沙地 / 雪地四套三平面材质，按海拔与坡度混合；
  - 重力方向跟随球心，玩家可在球面任意方向行走。
- **体素植被（Blender 管线）**：5 种体素树、2 种灌木、2 种岩石、草丛和可染色的花；用 Blender 脚本生成 GLB，Godot 侧用 MultiMesh 分块流送，带顶点色、风摆、地面空地和树影。约 800–1000 棵树、1.3 万丛草、400 朵花（随种子和落点变化），详见 [体素植被系统](docs/植被系统_2026-12-23.md)。
- **观测站**：自动选点生成；靠近后按 `F` 可推演未来 120 现实秒的纪元变化（不是“预言机”）。
- **资源与建造**：资源点随机生成、拾取、30 秒原地重生；资源可兑换成 4m 方块建造出来。
- **视觉与性能**（2026-12-23 改造）：
  - 三颗太阳不同色光照、ACES 色调映射、SSAO、Glow；
  - 远处 LOD 空白修复、LOD 接缝修复、启动等待碰撞、加载与运行性能优化；
  - 主光阴影改为 4096 贴图 / 2 splits / 400m，只让最强的一颗太阳投影；
  - 默认 `FSR2 60%` 性能模式；植被与地形分批流送，落地后约 8–10 秒全部植被就绪。
- **地图相机**：按 `M` 切换角色 / 星系地图视角。

## 截图

两张图来自不同的随机三体候选和不同角度，所以太阳数量与光照不同。

| 原生 1080p · 两颗太阳 / 林间空地 | 原生 1080p · 橙色太阳 / 林冠 |
|---|---|
| ![两太阳下的体素森林](docs/render_compare/forest_quality.png) | ![林冠后的橙色太阳](docs/render_compare/forest_face_sun.png) |

地形阶段的截图（不含植被）仍保留在 [渲染与性能改造](docs/渲染与性能改造_2026-12-23.md) 中。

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

## 渲染、植被与性能（2026-12-23）

地形/光影/LOD 的改造见 [渲染与性能改造_2026-12-23.md](docs/渲染与性能改造_2026-12-23.md)，植被管线的细节见 [植被系统_2026-12-23.md](docs/植被系统_2026-12-23.md)。

本机（i9-14900HX + RTX 5070 Laptop，DEBUG 运行，1080p）的参考数据：

- 开启 Environment 全局雾时约 6–9 FPS；关闭后恢复 60+ 区间，现用 shader 内距离雾替代。
- 加入植被并降低阴影开销后，默认性能模式（内部 60% + FSR2）在植被流送完成后的稳定段超过 60 FPS 目标。一次冻结玩家、窗口聚焦的测试读数约 490 FPS（draw_calls≈213）；这个数会随恒星候选、窗口焦点和玩家移动大幅变化，不能当作基准。
- 首次启动约 6 秒落地；植被约 8–10 秒分批就绪。地形/植被流送期间仍会出现 100–400ms 的帧时间尖峰。
- 植被规模（seed=7 落点）：约 800–1000 棵树、60–90 个灌木、十余块岩石、1.3 万丛草、约 400 朵花；树块从 32m 增到 64m 后 draw_calls 从 700+ 降到约 213–275。
- 主光阴影改为 4096 贴图、2 splits、400m 距离、soft filter 2；草和花不投影。三颗太阳仍只让最强的一颗投阴影。
- 原生 1080p 画质模式（`--scale=1.0`）在密集植被 + 全阴影下明显更重，建议游玩用默认 FSR2 60%，截图时再开原生。
- LOD 远处原本全空；现在 LOD 5 级（`lod_distance=48`、`view_distance=768`）正常生成，细层在所有 LOD 采样，接缝已修。
- 地形贴图必须使用 **Lossless** 导入：被重新导入成 VRAM Compressed（s3tc）后，本构建里会采样成黑色地形。10 张地形贴图的 `.import` 已固定为 `compress/mode=0`。

主要可调项：

| 想调整 | 位置 |
|---|---|
| 渲染分辨率 / 上采样 | `project.godot` → `rendering/scaling_3d/*` |
| 视距 / LOD / mesh block | `scene/planet/planetvoxel.tscn`、`scene/charachter/player.tscn` |
| 地形颜色、雪线、岩坡、纹理密度 | `scene/planet/terrain_material.tres` / `shader2.gdshader` |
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
# 运行期探针：加载真实主场景，打印地形/碰撞/FPS（seed 固定）
& "<godot-4.6-voxel-double.exe>" --path . res://tools/runtime_probe.tscn -- --seconds=18 --terrain-seed=7

# 固定机位截图（--scale=1.0 为原生画质；--face-sun 转向地平线上方最近的太阳）
& "<godot-4.6-voxel-double.exe>" --path . res://tools/visual_capture.tscn -- --wait=17 --surface-radius=3511 --pitch=0.04 --face-sun --showcase --terrain-seed=7 --scale=1.0 --out=res://docs/render_compare/forest_quality.png

# 重新生成地形贴图（需要 Python + numpy + Pillow）
python tools/generate_terrain_textures.py

# 重新生成植被 GLB（需要 Blender 5.x；仓库里已有生成结果）
& "<blender.exe>" --background --factory-startup --python tools/blender/generate_voxel_plants.py -- --out assets/vegetation
& "<godot-4.6-voxel-double.exe>" --headless --path . --import
```

`--terrain-seed` 可以固定地形种子；不传时每次随机。`--low-sun` 会把相机放到晨昏线附近，`--face-sun` 会把镜头转向地平线上方的恒星。

## 已知限制 / 下一步

当前版本已经把地形、LOD、光照和第一版体素植被打通；离参考图（图四、图五）那种观感还差的主要是：

1. **树/灌木/岩石没有碰撞**：玩家可以从树干和岩石里穿过去；资源点、观测站的射线也还没按物理层过滤，所以本轮没有直接给植被加碰撞。
2. **植被 LOD / 远景**：树只在 128m、草只在 64m 内存在，没有低模树或 impostor 过渡；森林边缘可能突然消失。
3. **水面**：反射 / SSR、浅深水色、岸线泡沫与波动。
4. **行星天空与大气**：本地上方向天空 shader、云、体积光；当前黑色星空让背光森林偏暗，下一轮需要环境填充光。
5. **一树块一物种**：64m 树块内是同一种树，森林会有明显的“同种成片”感；可以增加块内多物种或 LOD 分组。
6. **地图视图**：目前没有独立 VoxelViewer，地图相机看到的地形范围受玩家 768m 视距限制；植被也只在玩家附近 128m 内。
7. **完整玩法**：主菜单、存档、完整科技树、飞船终局、多周目局外成长。
8. **流送平滑性**：首次进入或跨大块时仍有帧时间尖峰；把植被分块生成搬到后台线程是下一步性能工作。
9. **性能细节**：三颗太阳全开阴影仍然很贵；本轮只做了单投影 + 4096/2 splits/400m 的折中。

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

Gameplay: land on a 3500 m radius voxel planet, survive changing stellar eras, orbit/era forecasts at the observatory, collect and build resources while a unified KDK integrator evolves the three-body system. Current work (2026-12-23) added a first voxel vegetation pass: five tree variants, bushes, rocks, grass and flowers generated with a Blender script and streamed through MultiMesh chunks, with wind, tree shadows and a spawn clearing. Earlier in the day the terrain material/lighting pass fixed LOD generation, seams and load/runtime performance. FSR2 upscaling at 60% is enabled by default; see [the rendering/performance write-up](docs/渲染与性能改造_2026-12-23.md) and [the vegetation write-up](docs/植被系统_2026-12-23.md).

Current version: `261223.2` (2026-12-23). Release notes are in [CHANGELOG.md](CHANGELOG.md).

The project is Chinese-first: code comments and design docs are mostly in Chinese. Issues and pull requests are welcome.
