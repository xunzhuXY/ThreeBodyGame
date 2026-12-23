# 更新日志

> 本项目从 2026-12-23 起使用 **`yymmdd.n`** 版本号：
> `yymmdd` 是发布日（年/月/日各两位），`n` 是当天的第几个对外版本（从 1 开始；同一天第二次更新用 `.2`，第二天重置为 `.1`）。
>
> 当前版本写在 `project.godot` 的 `application/config/version`，并同步到 README 和 Git tag。
> 每次对外更新都在这里**最上方**追加一个版本条目；更早的 2026-09 开发流水见 [docs/变更日志.md](docs/变更日志.md)，渲染细节见 [docs/渲染与性能改造_2026-12-23.md](docs/渲染与性能改造_2026-12-23.md)，植被细节见 [docs/植被系统_2026-12-23.md](docs/植被系统_2026-12-23.md)。

---

## [261223.2] - 2026-12-23

第二版：加入第一版**体素植被**（Blender 生成的树/灌木/岩石/草/花 + MultiMesh 流送），并修复上一版遗留在 `project.godot` 里的 FSR2 配置问题。

### 新增

- Blender 5.x 植被生成脚本 `tools/blender/generate_voxel_plants.py`，输出 11 个 GLB：
  - 5 种树：橡树 A/B、高大橡树、松树 A/B；
  - 2 种灌木、2 种岩石；
  - 草（7 片草叶一丛）和可染色花（5 片花瓣 + 花心）。
- `scene/vegetation/vegetation_manager.gd`：
  - 草块 16m / 草丛半径 64m，树块 64m / 树半径 128m；
  - 解析地表采样（不依赖物理射线），64m 树块 + 16m 草块；
  - 森林噪声、坡向过滤、出生点 12m 空地、玩家周围 2.5m 清理；
  - 每帧 4ms 的分块加载预算，离开范围的块自动释放。
- `scene/vegetation/{tree,grass,flower}.gdshader` 与对应 `*_material.tres`：
  - 顶点色、MultiMesh 实例色/相位、渐进风摆、叶片背光；
  - 草叶双面法线修正，避免背面黑色三角形。
- `scene/planet/sphere_generator.gd` 新增 `sample_surface_radius()` / `sample_surface_position()` / `sample_surface_normal()`，供植被放置与流送使用。
- `docs/植被系统_2026-12-23.md`、README 植被章节、最终林间截图 `docs/render_compare/forest_quality.png` / `forest_face_sun.png`。

### 修复

- 修复 `project.godot` 中两行被当作键解析的损坏配置，以及缺失的 `scaling_3d/mode=2`：现在默认设置真正启用 FSR2 60%。
- 修复植被/模型朝向：`Basis(up, yaw)` 只会绕径向旋转、模型的 Y 轴并未对齐径向，导致树和草侧躺；现在使用 `Basis.looking_at(tangent, up) * Basis(Vector3.UP, yaw)`。
- 修复草叶双面渲染的暗面：在 fragment 中统一使用实例上方向法线，消除大片黑色三角形。

### 性能 / 调整

- 树块 32m → 64m：树影 pass draw call 从 700+ 降到约 213–275（冻结玩家测试）。
- 主光阴影从 8192 / 4 splits / 1600m / soft filter 3 降为 4096 / 2 splits / 400m / soft filter 2；仍然只让最强的太阳投影。
- 草和花不投影；树、灌木、岩石投影。
- 默认 FSR2 60% 下，地形 + 植被流送完成后，本机冻结玩家测试稳定段超过 60 FPS（一次读数约 490 FPS；不是可复现基准）。
- 首次启动约 6s 落地，植被约 8–10s 分批就绪；流送期间仍会出现 100–400ms 帧时间尖峰。
- 本轮没有给树加碰撞；资源/观测站射线尚未按物理层过滤。

---

## [261223.1] - 2026-12-23

首次引入正式版本号的版本，包含本日完成的地形 / 光影 / LOD / 加载性能改造、README 与开发工具。

### 新增

- 程序化地形贴图：草地、岩石、沙地、雪地的 albedo + normal，以及宏噪声贴图，位于 `assets/terrain/`。
- 地形贴图生成脚本 `tools/generate_terrain_textures.py`，可改色板后重新生成。
- 运行期探针 `tools/runtime_probe.tscn`：加载真实主场景，输出 FPS、draw call、地形数量、碰撞/落地状态。
- 固定机位截图工具 `tools/visual_capture.tscn`，支持 `--showcase`、`--terrain-seed`、`--low-sun`、`--face-sun`、`--scale`。
- 渲染与性能改造文档、README，以及 `docs/render_compare/` 下的质量/性能对比截图。
- 观测站、资源点、资源重生的说明与操作表进入 README。

### 修复

- 修复 `LOD > 0` 时地形区块全部为空、远处只剩近处一小块的问题；现在远处也按 LOD 生成。
- 修复 LOD 区块之间出现黑色裂缝：细节层改为在所有 LOD 采样，避免不同 LOD 的零等值面高度不一致。
- 修复噪声被额外缩小 100 倍导致地形几乎是光滑球的问题（`FastNoiseLite.frequency` 重置为 1.0）。
- 修复 LOD 场景下玩家会在碰撞就绪前掉进行星内部：现在出生会悬停等待本地地形碰撞后再落地。
- 修复 `to_the_ground()` 脚底偏移为 200m 的问题，恢复为半胶囊高度。
- 修复第一人称镜头能看到自己胶囊体的问题（`cull_mask=1`）。
- 修复地形贴图被重新导入为 VRAM Compressed（s3tc）后整片地形采样成黑色的问题：10 张地形贴图的 `.import` 固定为 Lossless（`compress/mode=0`）。

### 调整 / 性能

- 环境光照：ACES 色调映射（曝光 1.15）、SSAO、Glow、饱和度/对比度调整；三颗太阳能量统一缩放，避免叠加过曝。
- 三颗太阳只让贡献最大的一颗投阴影（每 0.35s 选一次），其余为彩色补光。
- 关闭全局 Environment 雾（在本机 1080p 下会把帧率压低到个位数），改用地表 shader 内的距离雾。
- 地形材质改为四套三平面材质的按海拔/坡度混合；小权重材质跳过采样。
- `mesh_block_size` 16 → 32，减少 draw call；`view_distance=768`、`lod_count=5`、`lod_distance=48`、`collision_lod_count=1`。
- 默认 1080p 输出 + 内部 60% 渲染 + FSR2 上采样，落地后约 67–76 FPS；原生 1080p 约 30–43 FPS。
- 出生碰撞等待从原来的 >20s 降到本机约 6s；玩家被埋检测降到 4Hz，HUD 文本更新降到 10Hz。
- 地形生成器增加 CPU 早退与线程安全噪声缓存；洞穴层仅 LOD0，细节层全 LOD。

### 文档 / 兼容性

- 明确运行要求：Godot **4.6 双精度 + Voxel Tools 模块自定义构建**；标准版 Godot 不包含体素类。
- 明确首次运行需要 `user://candidates.bin`（或旧版 `body.bin` 兜底）以及候选池生成步骤。
- 地形贴图需要保持 **Lossless** 导入；如果编辑器重新导入后地形发黑，先检查 `.import` 的 `compress/mode`。
- 此版本默认使用 FSR2 60% 性能模式；要原生 1080p，把 `project.godot` 的 `scaling_3d/scale` 改为 `1.0`。

### 已知限制

- 当前仍是地形/轨道/资源原型，没有主菜单、存档、完整科技树和飞船终局。
- 体素植被、水面、行星大气天空尚未加入；这是后续与参考图观感差距最大的部分。
- 地图相机没有独立的 VoxelViewer，地图视图范围受玩家 768m 视距限制。
- 三颗太阳全部开阴影会显著掉帧；目前只开一颗。
- 候选池属于本地生成数据，不随仓库提交。
