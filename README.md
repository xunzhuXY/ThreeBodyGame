# ThreeBody

> 一个在 **Godot 4.6**（双精度构建 + Voxel Tools 模块）里开发的三体系统生存 / 演化原型。
> 玩家降落在一颗体素行星上，在三颗恒星的混沌引力下求生：看轨道、等纪元、挖矿、建造、观测。

**[English summary](#english-summary)** · [设计文档](docs/设计纲要.md) · [项目现状](docs/项目现状.md) · [渲染与性能改造](docs/渲染与性能改造_2026-12-23.md) · [更新日志](CHANGELOG.md)

当前版本：**`261223.1`**（2026-12-23）

![ThreeBody 性能模式截图](docs/render_compare/performance_fsr2_60.png)

> 当前是开发中原型，不是完整成品：没有主菜单、存档、完整科技树和终局飞船流程；植被、水面、行星大气尚未加入。

## 当前有什么

- **三体系统**：从预先筛选的候选池随机抽一组恒星 + 行星初始条件，统一积分器固定步长推进；支持碰撞 / 洛希极限、三颗飞星、冷死等死亡条件。
- **纪元系统**：按三颗恒星对行星的辐射强度判定“长夜 / 恒纪元 / 烈日”，并显示轨道剧变预警、距最近恒星距离。
- **体素行星**：
  - 半径约 3500 的球形星球，Transvoxel 平滑地形；
  - 自动 LOD、地形碰撞、挖 / 放；
  - 草地 / 岩石 / 沙地 / 雪地四套三平面材质，按海拔与坡度混合；
  - 重力方向跟随球心，玩家可在球面任意方向行走。
- **观测站**：自动选点生成；靠近后按 `F` 可推演未来 120 现实秒的纪元变化（不是“预言机”）。
- **资源与建造**：资源点随机生成、拾取、30 秒原地重生；资源可兑换成 4m 方块建造出来。
- **视觉与性能**（2026-12-23 改造）：
  - 三颗太阳不同色光照、ACES 色调映射、SSAO、Glow；
  - 远处 LOD 空白修复、LOD 接缝修复、启动等待碰撞、加载与运行性能优化；
  - 默认 `FSR2 60%` 性能模式，启动后约 6 秒完成附近碰撞加载。
- **地图相机**：按 `M` 切换角色 / 星系地图视角。

## 截图

两张图来自不同的随机三体候选，所以太阳数量和光照不同。

| 原生 1080p · 低太阳 / 雪地视角 | 默认性能模式 · FSR2 60% · 三太阳 |
|---|---|
| ![原生 1080p](docs/render_compare/quality_native_1080p.png) | ![FSR2 60%](docs/render_compare/performance_fsr2_60.png) |

## 运行环境

| 项目 | 要求 |
|---|---|
| 引擎 | **Godot 4.6 双精度 + Voxel Tools 模块的自定义构建** |
| 渲染 | Forward+ / D3D12（Windows），显卡支持 Vulkan / D3D12 |
| 平台 | Windows 10/11（当前主要在 Windows 上开发） |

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

启动后玩家会在约 3500m 半径的体素行星上空悬停，等待附近碰撞生成后自动落地。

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
tools/                   候选生成、地形贴图生成、截图 / 性能探针
docs/                    设计、现状、变更、渲染性能说明与截图
```

## 渲染与性能（2026-12-23）

这一轮做了 LOD、材质、光影和加载性能改造，完整记录在 [渲染与性能改造_2026-12-23.md](docs/渲染与性能改造_2026-12-23.md)。

本机（i9-14900HX + RTX 5070 Laptop，DEBUG 运行，1080p）的参考数据：

- 开启 Environment 全局雾时约 6–9 FPS；关闭后恢复 60+ 区间，现用 shader 内距离雾替代。
- 默认性能模式（内部 60% + FSR2）落地后约 67–76 FPS。
- 原生 1080p 落地视角约 30–43 FPS（低太阳 / 雪地视角约 22 FPS）。
- 落地前等待碰撞约 6 秒；之前会掉进行星内部。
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
| 地形贴图配色 | `tools/generate_terrain_textures.py` |

性能模式目前是 **FSR2 60%**。想要原生 1080p，把 `project.godot` 里的 `scaling_3d/scale` 改成 `1.0`，或把 `scaling_3d/mode` 设为 `0` 关闭上采样（帧率会明显下降）。

## 开发工具

```powershell
# 运行期探针：加载真实主场景，打印地形/碰撞/FPS（seed 固定）
& "<godot-4.6-voxel-double.exe>" --path . res://tools/runtime_probe.tscn -- --seconds=18 --terrain-seed=7

# 固定机位截图（--scale=1.0 为原生画质）
& "<godot-4.6-voxel-double.exe>" --path . res://tools/visual_capture.tscn -- --wait=11 --surface-radius=3511 --pitch=0 --showcase --terrain-seed=7 --scale=1.0 --out=res://docs/render_compare/quality_native_1080p.png

# 重新生成地形贴图（需要 Python + numpy + Pillow）
python tools/generate_terrain_textures.py
```

`--terrain-seed` 可以固定地形种子；不传时每次随机。`--low-sun` 会把相机放到晨昏线附近，`--face-sun` 会把镜头转向地平线上方的恒星。

## 已知限制 / 下一步

当前版本已经把地形、LOD、光照和加载底座打通；离参考图（图四、图五）那种观感还差的主要是：

1. **体素植被**：草、花、灌木、树和透光叶片，按距离 LOD；这是画面密度最大的缺口。
2. **水面**：反射 / SSR、浅深水色、岸线泡沫与波动。
3. **行星天空与大气**：本地上方向天空 shader、云、体积光；不要再用全局 Environment fog。
4. **地图视图**：目前没有独立 VoxelViewer，地图相机看到的地形范围受玩家 768m 视距限制。
5. **完整玩法**：主菜单、存档、完整科技树、飞船终局、多周目局外成长。
6. **性能细节**：三颗太阳全开阴影很贵；远处植被和水面需要单独预算。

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

Gameplay: land on a 3500 m radius voxel planet, survive changing stellar eras, orbit/era forecasts at the observatory, collect and build resources while a unified KDK integrator evolves the three-body system. Recent work (2026-12-23) focused on terrain materials, three-sun lighting, LOD correctness, seam removal, and load/runtime performance. FSR2 upscaling at 60% is enabled by default; see [the rendering/performance write-up](docs/渲染与性能改造_2026-12-23.md) for details.

Current version: `261223.1` (2026-12-23). Release notes are in [CHANGELOG.md](CHANGELOG.md).

The project is Chinese-first: code comments and design docs are mostly in Chinese. Issues and pull requests are welcome.
