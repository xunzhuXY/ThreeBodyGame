# 更新日志

> 本项目从 2026-12-23 起使用 **`yymmdd.n`** 版本号：
> `yymmdd` 是发布日（年/月/日各两位），`n` 是当天的第几个对外版本（从 1 开始；同一天第二次更新用 `.2`，第二天重置为 `.1`）。
>
> 当前版本写在 `project.godot` 的 `application/config/version`，并同步到 README 和 Git tag。
> 每次对外更新都在这里**最上方**追加一个版本条目；更早的 2026-09 开发流水见 [docs/变更日志.md](docs/变更日志.md)，渲染细节见 [docs/渲染与性能改造_2026-12-23.md](docs/渲染与性能改造_2026-12-23.md)，天空/SDFGI 细节见 [docs/天空与全局光照_2026-12-23.md](docs/天空与全局光照_2026-12-23.md)，地形/轨道/飞行测试见 [docs/地形分辨率与轨道LOD_2026-12-23.md](docs/地形分辨率与轨道LOD_2026-12-23.md)，性能/微体素近景见 [docs/性能与微体素LOD_2026-12-24.md](docs/性能与微体素LOD_2026-12-24.md)，真立方体地形实验见 [docs/立方微体素原型_2026-12-24.md](docs/立方微体素原型_2026-12-24.md)，远近景混合 LOD 见 [docs/远近景LOD_2026-12-24.md](docs/远近景LOD_2026-12-24.md)，渲染/光影阶段见 [docs/渲染与光影_2026-12-24.md](docs/渲染与光影_2026-12-24.md)，植被细节见 [docs/植被系统_2026-12-23.md](docs/植被系统_2026-12-23.md)。

---

## [261224.13] - 2026-12-24

修复移动时的植被流送卡顿，并重做树/草/花/灌木建模。

### 流送性能

- 根因：`SphereGenerator.sample_surface_radius()`（植被放置）与地形 worker 共用 `noise_instances`；移动时地形开始新 LOD 生成，主线程的草块构建从约 10ms 被拖到 136–455ms。
- 修复：`sphere_generator.gd` 新增 `surface_noise_instances`，植被专用；地形继续用 `noise_instances`。
- `vegetation_manager.gd`：初始铺满后，`_load_some()` 每帧最多构建一个树块或草块，避免树+草叠在同一帧。
- `runtime_probe.gd` 新增 `--auto-move`（3s 后按住前进）和 `--no-vegetation`（关闭植被对照）。
- 自动前进约 10m/s：修复前 **8–121 FPS / process 342–568ms**（草构建最高约 455ms）；修复后 **280–332 FPS / process 13–18ms**，无 >50ms 慢构建记录。
- 不加载植被对照：约 407–475 FPS / 5–14ms；证明卡顿来自植被流送。
- 初始铺满仍按原 budget 多块/帧，启动遮罩约 4s 不变；缓存仍 v12。

### 植被 NMS v2 建模（Blender）

- 树：从几个大椭球改成**放射状叶盘/伞形/扇形/棕榈叶段/分层树冠**，加弯曲树干、根部、分叉、叶肋：
  - `tree_oak_a` 翠绿伞形，847 面；
  - `tree_oak_b` 金色层叠扇/伞，794 面；
  - `tree_oak_tall_a` 青绿三层高伞，979 面；
  - `tree_pine_a` 蓝色棕榈/蕨冠，988 面；
  - `tree_pine_b` 紫色分层塔，1,128 面；
  - `*_far.glb` 保留轮廓、去掉枝杈/叶肋，114–157 面（旧约 100 面）。
- 草：`grass_tuft` 改为 12 片细长弯叶 + 2 片宽底层叶，真正单顶点收尖；宽约 0.024–0.048m、高 0.22–0.58m，约 140 三角形/丛（旧 56）。
- 花：7 外层 + 5 内层星形花瓣 + 花心 dome + 5 花蕊 + 茎叶。
- 灌木：7 小叶团 + 5 底层放射叶；岩石保持低面数。
- 仍无正式 UV 烘焙/高模贴图/草花远景 LOD。

---

## [261224.12] - 2026-12-24

NMS 视觉第二轮：统一 NMS 色板、给植被加 detail+normal 贴图、做远景树 LOD。

### 改动

- 地形色板（`tools/generate_terrain_textures.py`）：草改为翡翠/青绿，岩石改为板岩蓝，沙改为暖琥珀，雪改为浅青白；
- `shader2.gdshader`：草地 `SPECULAR` 0.35→0.16、`grass_roughness` 0.82→0.90，雾色偏青蓝；减轻低太阳角度草地发白；
- 新增 `tools/generate_vegetation_textures.py`，生成 `bark/leaf/rock` 的 detail+normal 贴图；
- `tree.gdshader` 改用世界空间三平面投影采样 + 手写三平面法线重建；`tree_material.tres` 和新的 `rock_material.tres` 分别用于树/灌木与岩石；`vegetation_manager.gd` 给岩石换用 `ROCK_MATERIAL`；
- 草叶：`GRASS_PALETTE` 稍压暗、草材质亮度 0.78–1.12→0.70–1.00、法线向上混合 0.55→0.78、镜面/背光降低；
- 远树 LOD：
  - `tree_radius` 128m→**256m**，`tree_far_distance=160m`；
  - 5 个 `_far.glb`（3 个低边叶团、无枝杈，约 97–103 面；近树 421–651 面）；
  - 远处树块换远树网格并关闭树影；
- 缓存版本仍 **v12**（地形数据未变，无需重建）。

### 实测

- seed=7，预热 v12：加载约 **4.0s**，稳定约 **300–320 FPS**，近景数据/网格块约 4,279/80，远景 816/20；
- 树 2,715、灌木 304、岩石 62、草 17,695、花 536；
- 树块约 188；远树资源加载数 5；
- 新的默认截图 `terrain_smooth_default.png` 显示新色板/贴图/远树。

### 取舍/未完成

- 远树 LOD 按 64m 树块阈值切换，无淡变/billboard，可能整块 pop；
- 草/花/灌木/岩石没有单独远景 LOD；草/花无贴图；
- 法线是三平面近似重建而非正式 UV/切线烘焙；
- 低太阳角度下草地仍可能偏亮；
- 没有任何地形缓存格式变化；旧的 `.11` 缓存仍可用。

---

## [261224.11] - 2026-12-24

方向切换：放弃继续追 John Lin/体素 LOD，默认回到平滑地表，并整体换成 No Man's Sky 方向的平滑植被。

### 改动

- `terrain.gd`：默认 `blocky=false`，默认 profile `micro`（0.25m / 128m）；`--terrain-blocky` 保留旧方块实验；`--terrain-smooth` 兼容；
- `sphere_generator.gd`：默认只输出 SDF（TYPE 仅在 `--terrain-blocky` 时输出）；
- `far_terrain.gd`：平滑地表也叠加 2m 远景层（默认不再在 `--terrain-smooth` 下关闭）；
- 缓存版本 v10 → **v12**；默认 seed=7 的近景平滑缓存（约 20MB）和远景缓存（约 2MB）随包预热；
- **植被**：新增 `tools/blender/generate_smooth_plants.py`，替换 `assets/vegetation/*.glb`：
  - 5 种平滑树：绿橡树、金橡树、青绿高树、蓝针叶、紫针叶；
  - 树干是弯曲管状网格，树冠是平滑椭球叶团；
  - 草改为 7 片双面弯曲草叶；花改为花茎 + 6 片星形花瓣 + 花心；
  - 灌木/岩石换成低面数平滑椭球；
- `tree.gdshader` / `grass.gdshader` / `flower.gdshader`：草双面渲染、树叶/花少量自发光、叶背光增强；NMS 方向的青/金/紫/品红配色；
- 默认截图更新为 `terrain_smooth_default.png`；旧 blocky 截图保留在 `terrain_blocky_default.png`。

### 实测

- 默认平滑 + NMS 植被（seed=7 预热缓存）：加载遮罩约 **4.0s**，稳定约 **330 FPS**，近景 4,168/80，远景 816/20；
- 首次无缓存约 **10.2s**；
- 缓冲区代码/远景仍为 2m 平滑；默认玩家落点约 3509.9m；
- 植被约 1,013 棵树、88 个灌木、21 块岩石、1.77 万丛草、536 朵花。

### 取舍/未完成

- NMS 植被是低面数程序化第一版（椭球叶团/管状树干/简单花瓣），没有贴图、法线、真正的叶簇和植被 LOD；
- 地形贴图仍是旧的写实草地/岩石色板，和鲜艳植被的色温未完全统一；
- 平滑地形仍有 8m LOD0 台阶/远层 2m 切换，只是不再使用方块；
- 默认缓存体积约 22MB（旧 blocky 约 11MB）；
- 植被仍无碰撞；草/花数量多，远景无单独 LOD。

---

## [261224.10] - 2026-12-24

用户反馈：截图里近处很精细，但能看到的中近景仍是粗 LOD。再把 LOD0 半径从 12m 提高到 **16m**；0.25m 基准保持不变，缓存升到 v10 并重新预热。

### 改动

- 默认近景 0.25m，LOD0 半径 12m → **16m**（`lod_distance=64`、`view_distance=384`、4 级 LOD）：
  - 0–16m：0.25m
  - 16–32m：0.5m
  - 32–64m：1m
  - 64–96m：2m
  - 96m 外：2m 平滑远景
- 缓存版本 v9 → **v10**，seed=7 的 0.25m/R16 预热缓存随包更新；
- 默认缓存：近景 13,664 块/160 网格块，远景 816/20；
- 保持 `threads/main/time_budget_ms=12`、LOD 过渡 0.5s；
- R16 验证：远层缓存预热后可用（FPS 约 180）；R24 尚未验证，数据量继续增长。

### 实测

- 默认 seed=7（预热缓存）：加载遮罩约 **8.3s**，稳定约 **180 FPS**，近景 13,664/160，远景 816/20；
- 新 seed 第一次（R16 首次生成）：约 **22.0s**；同一 seed 再次启动约 8.3s；
- `--terrain-smooth`（seed=7 首次）：约 9.7s / 185 FPS；
- 玩家落点约 3510.0m；
- 新图：0.25m/R16 默认与 near-only 截图。

### 取舍/未完成

- 16m 内 0.25m；16m 外仍是 LOD 方块，64–96m 是 2m 方块；
- 96m 外仍为 2m 平滑远景；
- 默认加载从 R12 的 4.7s 涨到 8.3s，FPS 从约 220 降到约 180；这是扩大 LOD0 的直接代价；
- 新 seed 首次约 22s；默认 seed=7 预热缓存才是 8.3s；
- 缓存仍只存体素，网格/LOD 会重建；未做容量清理。

---

## [261224.9] - 2026-12-24

按用户要求回到 0.25m 基准，并把 LOD0 半径从 4m 提升到 12m：12m 内保持 0.25m 方块，范围外才进入 LOD 方块；同时保留种子/体素缓存并重新预热。

### 改动

- 默认近景：0.125m → **0.25m**；
- 近景 LOD0 半径：4m → **12m**（`lod_distance=48`、`view_distance=384`、4 级 LOD）：
  - 0–12m：0.25m
  - 12–24m：0.5m
  - 24–48m：1m
  - 48–96m：2m
  - 96m 外：2m 平滑远景
- `lod_fade_duration` 保持 0.5s；
- 缓存版本 v8 → **v9**（体素基准改变），默认 seed=7 的预热缓存重新生成；
- 默认缓存：近景 5,304 块/64 网格块、远景 816/20；
- `threads/main/time_budget_ms` 8 → 12；
- 0.25m/R16 试验：近景数据约 1.2 万块、远景数据被饿到几十块、FPS 掉到个位数，未采用；12m 是当前可用上限。

### 实测

- 默认 seed=7（预热缓存）：加载遮罩约 **4.7s**，稳定约 **220 FPS**，近景 5,304/64，远景 816/20；
- 新 seed 第一次（R12 首次生成）：约 **14.0s**；同一 seed 再次启动约 4.7s；
- `--terrain-smooth`（seed=7 首次）：约 9.7s / 185 FPS；
- 玩家落点约 3510.0m；
- 新图：0.25m/R12 默认与 near-only 截图。

### 取舍/未完成

- 12m 内 0.25m，12m 外是 LOD；走超过 12m 后旧地面仍会降级；
- 96m 外仍为 2m 平滑远景，不是方块；
- 新 seed 首次约 14s；默认 seed=7 预热缓存才是 4.7s；
- 缓存仍只存体素，网格/LOD 会重建；未做容量清理；
- R16 已验证不可用；要更大无 LOD 范围需要换更激进的 LOD/网格方案。

---

## [261224.8] - 2026-12-24

回应“每次重新绘制 / 走两步就变粗 / 每次重算高度 / 加载慢”：加入世界种子持久化、SQLite 体素缓存与默认世界预热缓存；近景 LOD0 半径 3m→4m，并提高体素主线程预算。

### 改动

- `terrain.gd`：
  - 世界种子保存到 `user://world_terrain.cfg`（`world_format=1`）；默认固定在 seed=7；`--terrain-new-seed` 生成新世界；`--terrain-seed` 指定临时种子；
  - 近景使用 `VoxelStreamSQLite`（`save_generator_output=true`、`cache_generated_blocks=true`），文件 `user://terrain_cache/near_v8_<seed>_<profile>_<mode>.sqlite`；
  - 首次运行会从 `res://assets/terrain_cache/` 复制默认 seed=7 的预热缓存；
  - 编辑器 @tool 不再创建/改写种子存档或缓存。
- `far_terrain.gd`：远景也使用独立的 SQLite 缓存（`far_v8_<seed>_<scale>.sqlite`），同样复制预热缓存；
- 缓存版本常量 `CACHE_VERSION="v8"`；更改生成器/图层时需递增，否则旧缓存仍会被读到；
- 近景 LOD0 半径 3m→4m（`lod_distance=32`），`lod_fade_duration` 0.2→0.5；
- `project.godot`：`threads/main/time_budget_ms` 3→8，首次生成/网格化更快；
- 随包预热文件：`assets/terrain_cache/near_v8_7_ultra_blocky.sqlite`（约 0.7MB）、`far_v8_7_2.00m.sqlite`（约 1.9MB）；
- 文档新增 [种子与地形缓存](docs/种子与地形缓存_2026-12-24.md)。

### 实测

- 默认 seed=7（预热缓存）：加载遮罩约 **3.9s**，稳定约 **226 FPS**，近景 4,032/87，远景 816/20；
- 新 seed 第一次（`--terrain-seed=888111`）：约 10.5s；同一 seed 第二次：约 3.9s；
- `--terrain-smooth`（seed=7 首次）：约 10.1s；
- 近景 LOD0 0.125m 半径 4m；96m 完整绘制；96m 外仍为 2m 平滑远景。

### 取舍/未完成

- 缓存只缓存体素数据，不缓存网格；网格/LOD 仍按相机重建；
- 新 seed 第一次仍需生成；“默认 seed=7 预热”只是默认世界的快路径；
- 走几步后旧地面仍会在 LOD0 半径外切换成粗 LOD；这是 LOD 机制，缓存只减少重算，不阻止降级；
- 挖/放后的持久化走同一 stream，但没有单独跑完整回归；
- 缓存未自动清理容量；旧 seed/profile 的数据库会累积。

---

## [261224.7] - 2026-12-24

回应用户反馈“远处/中景没完全加载、加载遮罩消失得太早”：把近景 blocky 完整绘制范围从 32m 拉回 **96m**，并让加载遮罩等待两层地形的数据/网格块稳定后再消失。

### 改动

- `terrain.gd` / `planetvoxel.tscn`：ultra 近景 `view_distance` 64m → **96m**，画面完整绘制 96m（LOD0 半径 3m、6 级 LOD；48–96m 为 4m 方块）；
- `blocky_terrain.gdshader`：`max_draw_distance` 32 → **96**；
- `loading_overlay.gd`：在“玩家落地 + FPS 稳定”之外，增加近景/远景数据块、网格块数量稳定检查；遮罩不再在流送中途消失；`--terrain-smooth` 下自动跳过远景检查；
- `tools/runtime_probe.gd`：日志增加 `far_mesh` / `far_data`，便于确认远景加载；
- `tools/visual_capture.gd`：新增 `--near-only`，用于单独检查近景 blocky；
- 默认无远景碰撞变化：远景 2m 碰撞负责初始落地，近景 blocky 约 48m 内碰撞；远景仍在轨道切换时隐藏。

### 实测

- 默认混合：加载遮罩约 **4.9s**（等待数据稳定后），稳定约 **258 FPS**；近景数据/网格块 888/20，远景 816/20；
- 近景 blocky 已完整绘制到 96m；96m 外仍是 2m 平滑远景；
- `--terrain-smooth` 约 **10.2s / 240 FPS**（无远景，遮罩也等待近景稳定）；
- 玩家落点约 3509.72m；
- 新图：`terrain_blocky_default.png`（默认混合）、`terrain_near_blocky.png`（只看近景 96m blocky）、`terrain_far_smooth.png`（只看远景）。

### 取舍/未完成

- 0.125m 最高细节半径仍是 3m；96m 外平滑，不是方块；近景最后一级是 4m 方块。
- 初始落地仍由远景 2m 碰撞接住，和近景方块顶面有约 0.1–0.3m 差；近景 blocky 碰撞约 48m。
- 96m 处的近景/远景是绘制距离切换，不是几何缝合。
- 加载 4.9s 仍是 CPU 生成；尚未做磁盘缓存/真正两阶段加载。

---

## [261224.6] - 2026-12-24

远近景混合 LOD：近景保留 0.125m 方块，32m 外用 2m Transvoxel 平滑远景填到约 512m；同时把启动加载从约 10.3s 降到约 5s。

### 改动

- `planetvoxel.tscn` 新增 `VoxelLodTerrainFar`：2m 基准、5 级 LOD、512m 视距、开启碰撞；
- 近景 `VoxelLodTerrain2`：LOD0 半径 4m → 3m，保留 6 级 LOD 和 64m 视距；画面只绘制 32m 内（`max_draw_distance`），碰撞保留 5 级（约 48m），更远由远景接住；
- `blocky_terrain.gdshader` 增加 `max_draw_distance=32`，32m 外丢弃近景方块片元，露出远景平滑层；
- `sphere_generator.gd`：
  - blocky 模式只写 TYPE，不再写 SDF（默认近景生成更快、内存更小）；
  - 新增 `smooth_only`，远景生成器强制输出 SDF；
- 新增 `far_terrain.gd`：设置 2m voxel_size、从近景复制 seed、记录 far 日志；`--terrain-smooth` 时禁用；
- 新增 `GeneratorScriptFar.tres`（远景 SDF 生成器）；
- `orbital_planet.gd` 在轨道切换时一并隐藏远景层；
- `visual_capture.gd` 新增 `--far-only`，用于单独检查远景。

### 实测

i9-14900HX + RTX 5070 Laptop、DEBUG、1080p、FSR2 60%、seed=7：

| 模式 | 加载遮罩 | 稳定 FPS | 近景数据/网格块 |
|---|---:|---:|---:|
| `.5` 纯 blocky（近 128m） | ~10.3s | ~225–228 | 4,800 / 99 |
| `.6` 混合（R3 + 2m 远景） | **~5.0s** | **~288** | 888 / 20 |
| `.6` `--terrain-smooth` | ~8.7s | ~236 | 4,200 / 80 |

- 默认玩家落点约 3509.72m（远景 2m 碰撞接住）；近景 blocky 在约 48m 内有碰撞。
- 轨道测试：`threshold=3564`，到 3568m 时切 globe，远景隐藏。
- 新图：默认 `docs/render_compare/terrain_blocky_default.png`、远景 `terrain_far_smooth.png`；新文档 `docs/远近景LOD_2026-12-24.md`。

### 取舍/未完成

- 32m 外是 2m 平滑地形，不是方块；0.125m 真方块的最高细节半径是 3m，画面绘制到 32m。
- 初始落地由远景 2m 碰撞接住，和近景量化方块高度可能差约 0.1–0.3m。
- 32m 处是绘制距离丢弃，不是几何接缝；后续可做真正的 LOD 缝合。
- 仍未做逐面法线/AO、GI/大气体积；加载仍约 5s，未做磁盘缓存。

---

## [261224.5] - 2026-12-24

渲染/光影第二轮：在 0.125m blocky 的四型材质上启用轻量顶点 AO，并提高阴影底色，减轻方块台阶/侧面的纯黑区域。

### 改动

- `blocky_terrain.gdshader`：
  - `vertex_ao_strength` 0 → **0.2**（使用 VoxelMesherBlocky 写进 COLOR 的方块边缘 AO）；
  - `ambient_fill` 0.035 → **0.12**（阴影底色补光）。
- 其余材质仍是 261224.4 的草/岩/沙/雪四型独立贴图和径向世界投影；环境光/SDFGI/曝光沿用 261224.3 值。
- 顶点 AO 评估：1.0 / 0.35 都过黑；0.2 配合 0.12 填充是当前折中。
- SSIL 仍关闭（无明确收益、约 165–170 FPS）。
- 默认截图更新为 `docs/render_compare/terrain_blocky_default.png`。

### 实测

- 默认 blocky ultra：加载遮罩约 10.3s，稳定约 225–228 FPS，数据/网格块约 4,800/99；
- `--terrain-smooth` 仍约 9.4s / 240 FPS；
- 方块侧面仍偏暗，但纯黑台阶减少；未实现真正的逐面法线/坡向。
- 未改玩法、飞行、科技树。

### 仍待解决

- 方块表面的真正逐面法线/AO 接触层次；
- GI/反射/大气体积/云；
- 树/草落点与方块顶面约 1m 高度差。

---

## [261224.4] - 2026-12-24

继续渲染/光影阶段：把 blocky 材质从“单一绿色三平面材质”升级为按海拔分型的草/岩/沙/雪四种 TYPE 和四套材质；默认仍是 0.125m blocky ultra。

### 改动

- `sphere_generator.gd`：blocky 时按世界海拔写 TYPE：
  - 1 草（≤20m）、2 岩石（20–28m）、3 沙（<-28m）、4 雪（>28m）；0 仍为空气。
- `terrain.gd`：`VoxelBlockyLibrary` 现在是 ID0 空气 + ID1–4 四个方块模型，每个模型 `material_override` 使用同一 `blocky_terrain.gdshader` 和各自贴图（grass/rock/sand/snow）；地形节点不再用单一 material 覆盖。
- `blocky_terrain.gdshader`：改成单贴图按世界径向投影采样，保留 `macro_noise` 色调、距离雾、阴影底色和可选顶点 AO；不覆盖 NORMAL，光照用引擎网格法线。
- 撤回 2x2 atlas + 单一材质的尝试（tile 边缘有 mipmap 网格伪影）；删除 `blocky_atlas.png`、`blocky_terrain.tres` 和 atlas 生成脚本。
- 默认截图更新为四材质版本（`docs/render_compare/terrain_blocky_default.png`）。

### 实测

- 默认 blocky ultra：加载遮罩约 11.0s，稳定约 245 FPS，数据/网格块约 4,944/99；
- `--terrain-smooth` 仍约 9.4s / 240 FPS；
- 侧面仍偏黑、真正的逐面法线/坡向/顶点 AO 尚未解决；只是贴图和 TYPE 语义更正确。
- 未改玩法、飞行、科技树。

### 仍待解决

- 真正的逐面法线/AO/接触阴影；
- SDFGI/SSIL/反射的进一步评估与大气/体积效果；
- blocky 表面与 SDF 植被落点约 1m 高度差。

---

## [261224.3] - 2026-12-24

渲染/光影阶段开始：按用户确认的 0.125m 真方块 / Teardown 方向，把 `blocky ultra` 设为默认地形，并做第一轮方块材质 + 光照调整。目标不再是 John Lin 的路径追踪微体素。

### 默认与回退

- 默认：`blocky ultra`（0.125m 方块、6 级 LOD、view_distance=1024 约 128m、LOD0 约 4m）；
- 生成器默认输出 TYPE 通道；默认 `VoxelMesherBlocky`；
- 平滑回退：`--terrain-smooth`（不带 profile 时回到 0.25m smooth micro）；
- `--terrain-blocky` 保留以兼容旧命令；`--terrain-profile=ultra` 成为默认档。

### 光照/材质（第一轮）

- Environment：ambient_light_energy 0.50 → 0.65；ambient_light_sky_contribution 0.30 → 0.40；sdfgi_bounce_feedback 0.50 → 0.60；tonemap_exposure 1.15 → 1.20。
- `blocky_terrain.gdshader`：新增距离雾（haze_distance=320、haze_strength=0.45）和极轻的阴影底色（ambient_fill=0.035）；保留径向三平面投影。
- 顶点 AO：新增 `vertex_ao_strength`，默认 0；实测强度 1.0 / 0.35 会让台阶和侧面过黑，暂不启用。
- SSIL：开启测试约 165–170 FPS，画面无明显改善；未保留。
- 环境调整对 smooth 回退同样生效。

### 实测

- 默认 blocky ultra：加载遮罩约 11.7s，稳定约 198–223 FPS，数据/网格块约 4,800/99。
- `--terrain-smooth`：加载遮罩约 9.4s，稳定约 240 FPS。
- 默认落点约 3510m 方块顶面；平滑回退约 3509.9m；植被仍按 SDF 落点，约 1m 差距未吸附。
- 新截图：`docs/render_compare/terrain_blocky_default.png`；新文档：`docs/渲染与光影_2026-12-24.md`。

### 仍待解决

- 方块材质的逐面贴图/正确坡向/接触阴影仍然没有做好；径向投影只是妥协，侧面仍然偏黑。
- 顶点 AO 的 COLOR 编码和可用的强度映射还需确认。
- GI/SSIL/反射/大气体积/云还没有完成；球壳大气仍是 sky-only。
- 本次没有改玩法、飞行、科技树。

---

## [261224.2] - 2026-12-24

真立方体地形实验。默认平滑 micro 保持不变；新增可选的 `--terrain-blocky`（`VoxelMesherBlocky`）和 `ultra` 档（0.125m 近景 / 6 级 LOD），用于回答“能不能用 Godot 自带方块网格做出 John Lin 那种地表”。

### 改动

- `sphere_generator.gd`：新增 `blocky_output`；只有 `--terrain-blocky` 时才输出 `CHANNEL_TYPE`（0=空气，1=实心方块），平滑默认不写这个通道，性能不退化。
- `terrain.gd`：
  - `--terrain-blocky` 时创建单方块 `VoxelBlockyLibrary`（ID0 空气、ID1 方块 + 1m 碰撞 AABB）并切换 `VoxelMesherBlocky`；
  - 使用独立材质 `blocky_terrain.tres` / `blocky_terrain.gdshader`；
  - 新增 `ultra` 档：0.125m、6 级 LOD、view_distance=1024（约 128m）、collision_lods=5。
- `blocky_terrain.gdshader`：用径向方向做三平面/海拔配色，光照沿用引擎网格法线，避免自定义三平面让方块侧面发黑。
- `player.gd`：blocky 模式下 VoxelTool 通道切到 TYPE；平滑模式仍为 SDF。
- 新截图：`docs/render_compare/voxel_blocky_micro.png`（0.25m）、`voxel_blocky_ultra.png`（0.125m）。
- 新文档：`docs/立方微体素原型_2026-12-24.md`。

### 实测

- blocky micro（0.25m）：约 4.4s 落地、约 9s 遮罩结束，稳定约 215–282 FPS，数据/网格块约 4,200/80。
- blocky ultra（0.125m）：约 6.6s 落地、约 12s 遮罩结束，稳定约 248–287 FPS，数据/网格块约 4,908/99。
- 默认 smooth micro 不加 blocky 时不输出 TYPE，保持之前约 9–10s 加载、225–263 FPS。
- 玩家在 blocky 模式下落在方块顶面（约 3510–3511m），比 smooth 的约 3509.9m 高约 1m；植被仍按 SDF 落点。

### 结论 / 限制

- `VoxelMesherBlocky` 可以和 `VoxelLodTerrain` 一起用，性能能接受；但 0.25m/0.125m 方块仍偏 Minecraft，不是 John Lin 的微体素 + 路径追踪观感。
- 这是全局替换，不是独立的近场层；远 LOD 方块明显，树/草落点未吸附到方块顶面，blocky 材质缺少法线贴图和精确坡向。
- 默认仍是 smooth micro；blocky 是实验开关。
- 下一步若要继续：做只围绕玩家的近场立方体层（0.0625m/0.125m），或直接上自定义微体素渲染器/GDExtension；不要继续全局降分辨率。

---

## [261224.1] - 2026-12-24

性能优先的微体素近景版：解决 261223.5 的 0.5m 全视距地形“很卡”的问题，同时把默认近景分辨率进一步降到 0.25m，并加入加载遮罩和可选地形档位。

### 改动

- 地形档位（`scene/planet/terrain.gd` + `--terrain-profile=...`）：
  - **micro（默认）**：0.25m 近景，view_distance=512（约 128m 世界），lod_distance=32（约 8m LOD0），collision_lod_count=4，mesh_block_size=64；
  - **balanced**：0.5m/256m，LOD0 16m，collision_lods=3，mesh_block=32；
  - **quality**：0.5m/512m，LOD0 32m，collision_lods=1，mesh_block=32（即 261223.5 原档）；
  - **legacy**：1m/768m，LOD0 48m，collision_lods=1，mesh_block=32（261223.4 旧画质）；
  - 生成器 `voxel_size` 仍由节点 scale 同步，世界形状/植被落点/轨道半径不变；切换档位需要重启场景。
- 加载遮罩（`script/loading_overlay.gd` + `main_scene.tscn`）：
  - 启动时盖住流送过程；
  - 等玩家落地且 FPS 连续超过 24 约 0.6s 后淡出，最多 35s 强制释放；
  - 工具在截图/探针时会隐藏 CanvasLayer，不受遮罩影响。
- 轨道 LOD 切换高度改为 `min(switch_altitude, 行星半径 + 当前档位世界视距)`；micro 约 3628m、balanced 约 3756m、quality 约 4012m、legacy 4050m。`flight_probe` 用同一公式停止请求近景地形块。
- 新截图：`docs/render_compare/terrain_micro_ground.png`（默认 micro 档）、`loading_screen.png`；轨道 globe 图仍使用 `orbital_flight.png`。
- 新文档：[性能与微体素LOD_2026-12-24.md](docs/性能与微体素LOD_2026-12-24.md)，包含实测、档位表、为什么还不能达到 John Lin 的引擎/渲染/资产原因。

### 实测（DEBUG + 编辑器占用，1080p，FSR2 60%）

- 默认 micro：落地约 **4.5s**，稳定约 **8.6s**，加载遮罩约 **10.4s** 结束；稳定约 **263 FPS**；数据块约 4,200（原来 18,532）。
- balanced：落地约 5.4s，遮罩约 9.6s，稳定约 273 FPS。
- legacy：约 6.4s 内落地，遮罩约 8.1s，稳定约 262 FPS，数据块约 5,800。
- quality 仍是旧的重档（约 23s 稳定）；`--terrain-profile=quality` 才启用。
- micro 的代价：视距约 128m、LOD0 约 8m；它更快、更近，但更“局部”。0.25m 仍是平滑 Transvoxel，不是立方微体素；高精度范围只有约 8m。

### 已知限制

- 启动仍需约 10s（遮罩后）；生成成本没消失。
- 默认 micro 视距很短；想看更远用 balanced/legacy，但近景会变粗。
- John Lin 的 Crystal Islands 是自定义体素光线追踪/路径追踪引擎；我们仍是 Godot + Voxel Tools + SDFGI，差距来自渲染架构和资产管线，不是单次调参。详见新文档。
- 飞行测试工具仍不是正式玩法；轨道 globe 低面数/硬切。

---

## [261223.5] - 2026-12-23

第五版：把地形基础分辨率从 **1m 提到 0.5m**，增加**轨道高度切换的低面数全球 LOD**，并加入一个可操作的**飞行测试工具**，用来实际验证地面→大气→太空的球壳大气/轨道切换。0.5m 地形仍是平滑 Transvoxel，不是真正的微体素立方地面。

### 新增 / 改动

- 0.5m 基础地形：
  - `VoxelLodTerrain2.scale = 0.5`；
  - `sphere_generator.gd` 新增 `voxel_size`，噪声/半径/min-max 继续使用世界坐标，SDF 写入前除以 `voxel_size`；`terrain.gd` 同步节点 scale；
  - `view_distance = 1024`（约 512m 世界）、`lod_distance/secondary = 64`（约 32m 世界 LOD0）、`lod_count = 5`、`mesh_block_size = 32`、`voxel_bounds` 扩到 `±8192`。
  - 碰撞/落点在 seed=7 下验证：最终落地半径约 3509.9m，`on_floor=true`。
- 轨道星球 LOD：
  - 新增 `scene/planet/orbital_planet.gd`、`orbital_planet.gdshader`、`orbital_planet.tres`；
  - 相机高度 > 4050m 时隐藏局部 `VoxelLodTerrain2`/`Vegetation`，显示由同一 SDF 生成的 256×128 低面数 globe；
  - globe 使用草地/岩石/沙地/雪地贴图 + 宏观噪声，不带 Transvoxel CUSTOM0；无云/无法线贴图/无微体素细节；
  - 生成一次约 0.36–1.5 秒；4050m 处是硬切。
- 飞行测试：
  - 新增 `tools/flight_probe.tscn` / `.gd`；鼠标视角、WASD、Space/Ctrl 径向升降、Shift 加速、Esc 退出；
  - `--auto-flight` 自动沿径向升到约 4350m，并可 `--auto-shot` 保存截图；
  - 主游戏正常流程没有飞行解锁、飞船控制、碰撞或再入。
- 截图/文档：`docs/render_compare/terrain_05m_ground.png`、`orbital_flight.png`；新文档 `docs/地形分辨率与轨道LOD_2026-12-23.md`。

### 实测 / 性能

- 0.5m 地形稳定后约 **218 FPS**（DEBUG + 编辑器占用，默认 FSR2 60%，0.5m 地形 + 0.25m 植被 + SDFGI）。
- 首次加载明显退步：约 **17 秒**落地、约 **23 秒**稳定；加载期间 FPS 个位数、`process_ms` 数百毫秒。
- 轨道相机下约 490–620 FPS，但局部地形块很少，不能当正式轨道性能基准。
- `runtime_probe` 数据约 18,340 data blocks / 228 mesh blocks（0.4 约 5,600 / 80）。
- 回退基线：`261223.4` 的 1m 地形。

### 已知限制

- 0.5m 仍是平滑 Transvoxel；真正的微体素立方地面/0.25m 未做。
- 0.5m 首次加载比 1m 重很多，视距约 512m。
- 轨道 globe 是低面数近似；4050m 处硬切；无微体素、云层或行星圆盘前的大气薄雾。
- 飞行仅是开发测试工具，不是科技树/正式玩法；没有飞船碰撞/再入/轨道力学。
- 植被 LOD/碰撞、水面、云/体积光仍未做；SDFGI 仍需相机 far ≤ 约 200000。

---

## [261223.4] - 2026-12-23

第四版：把上一版“只按地面径向方向绘制”的程序化天空，升级成**随相机高度变化的球壳大气**。星野仍使用全景贴图，但可见的蓝天、地平线、太阳透射和 4300m 高空的大气边缘不是天空盒，而是 sky shader 在球壳内做 16 步 Rayleigh/Mie 积分算出来的。

> 这不是完整的 KSP 大气/飞行系统：当前是 sky-only 大气，没有行星圆盘前的大气壳层/深度后处理、体积云或飞行控制；从太空看完整行星还需要独立的轨道星球 LOD。

### 新增 / 改动

- `scene/planet/planet_sky.gdshader` 重写为球壳大气：
  - 行星半径 3500m、大气顶 4200m、标高 110m；
  - 每条视线 16 步积分，Rayleigh + Mie 散射；
  - 三颗太阳分别计算行星遮挡与近似太阳透射；低太阳时透射偏暖；
  - 在行星内部/大气内/大气外使用同一套模型；从大气顶外看行星轮廓时产生蓝色大气边缘光；
  - 星空使用 `SKY_COORDS` 采样原 `space_background.png`；大气内部白昼压暗星空；
  - 使用 sky shader 的 `POSITION` 作为相机世界坐标，旧 `local_up`/`camera_position` uniform 与 `real_world.gd` 的天空更新逻辑已移除。
- 地图视角（正交相机）继续关闭 SDFGI，并设置 `space_mode = true` 只显示星空。
- `atmosphere_exposure` 默认材质值调到 6.0；SDFGI 仍为 2 cascades / 0.5m / 96m。
- `visual_capture` 在 `--showcase` 时每帧再隐藏一次 HUD，避免截图偶发重新出现资源/纪元 UI。
- 新增测试机位：`--surface-radius=4300 --pitch=-0.75` 可把相机放到大气顶外向下看。

### 实测

- 地面 3511m 冻结机位：约 185–240 FPS（随太阳高度/候选变化）。
- 4300m 高空测试：约 490–555 FPS；那里加载的近景地形块很少，不能当轨道行星渲染的性能数据。
- 地面截图：[atmo_ground_hd.png](docs/render_compare/atmo_ground_hd.png)；高空截图：[atmo_orbit.png](docs/render_compare/atmo_orbit.png)。

### 已知限制

- 大气是 sky-only 模型；视线正对行星时，行星圆盘前没有额外的大气薄雾层。
- 4300m 测试中的行星表面仍是现有近景地形 LOD，不是专用轨道星球/全球地形；飞行控制和真正飞出/再入大气尚未实现。
- 地形仍是 1m 平滑 Transvoxel；0.25m 微体素地面仍是下一步。
- 植被 LOD、树碰撞、水面、云/体积光仍未做。
- SDFGI 要求相机 `far` ≤ 约 200000（[Godot #114677](https://github.com/godotengine/godot/issues/114677)）。

---

## [261223.3] - 2026-12-23

第三版：加入**程序化行星天空、三太阳光晕、SDFGI 间接光**，并将植被细分到 0.25m；重做草叶，使其从平面片/粗方柱变为细 3D 体素草。地形本身仍是 1m 平滑 Transvoxel；0.25m 近景微体素地面原型因拼缝、SDFGI 发黑和约 1 秒同步重建卡顿，未放入正式场景，下一步改为从地形分辨率/LOD 层重做。

### 新增

- 程序化天空 `scene/planet/planet_sky.gdshader`：
  - 以玩家径向为“上”，三太阳白昼/夕阳/光晕、星野、地平线；
  - 使用原 `space_background.png` 星野，白昼时压暗；
  - `ProcessMode=INCREMENTAL`，`real_world.gd` 仅在径向方向变化时更新 `local_up`，并降低 sky radiance 到 256。
- SDFGI（2 cascades / 0.5m 最小 cell / 96m 最大距离 / occlusion / bounce 0.5），用于近似间接光。
- 0.25m 体素树、灌木、岩石资产；重新生成的 11 个 GLB。
- 草生成器重写：10 根封闭细 3D 方柱（2 根带台阶），截面约 2–6cm；`grass.gdshader` 改为 `cull_back` + 法线上倾混合。
- 草密度 0.78 → 0.92，草格 0.95m → 0.90m，草地阈值 -0.45 → -0.40。
- 文档 `docs/天空与全局光照_2026-12-23.md`；新截图 `forest_sky_sun.png`、`forest_grass_hd.png`。

### 修复 / 引擎限制

- **双精度 Godot + SDFGI + 巨大相机 far 会掉设备**（[godotengine/godot#114677](https://github.com/godotengine/godot/issues/114677)）。玩家相机 far 从 1e8、Mapcamera 从 1e10 统一降到 **200000**，三颗恒星仍可见。
- 地图正交相机切换时临时关闭 SDFGI，回角色视角恢复；避免 SDFGI + 正交相机的光带/伪影。
- 修正 `flower.gdshader` 的 UTF-8 注释损坏（功能不受影响）。
- `tools/visual_capture.gd` 增加 `--no-stars`、`--no-vegetation`、`--no-terrain`、`--far=N` 调试参数，用于隔离本轮问题。

### 性能 / 兼容性

- 当前机位截图（默认 FSR2 60%，1920×1080）：约 180–220 FPS（0.25m 植被 + SDFGI + 天空）。
- 0.25m 树的面数约为 0.5m 的 4 倍；草每丛 10 根方柱、60 四边面/120 三角面。
- 仍是默认 FSR2 60%；原生 1080p 模式会更重。.3 首次加载/流送比 .2 更重，尚未单独计时；截图验收默认等待 18 秒。
- 植被 LOD、树碰撞、水面和云/体积光仍未做。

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
