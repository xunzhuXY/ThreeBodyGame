extends SceneTree

# ============================================================================
# 造数据：生成"合格候选" —— 2026-09-22 雨汐写
# ============================================================================
# 和 pick_candidates.gd 的区别：
#   pick = 读现有的 body.bin，看看哪些能用（结论：541 组全废）
#   gen  = 自己**造**新的初始条件，只留存活时间落在窗口里的
#
# 目标窗口：现实 20~40 分钟
#   t ∈ [MIN_REAL_MIN × 60 × TIME_SCALE, MAX_REAL_MIN × 60 × TIME_SCALE]
#   当前 TIME_SCALE = 0.0625（和 universe.gd 一致）→ t ∈ [75, 150]
#
# 输出：user://candidates.bin（Array，每项 = {A/B/C/P 的四组数据, "time": 存活 t}）
#
# 跑法（和 picker 一样）：
#   & "<godot.exe>" --headless --path "<项目目录>" --script res://tools/gen_candidates.gd
# 可选参数（放 -- 之后）：
#   --target 40     想攒多少组（默认 40）
#   --tries 20000   最多采样多少次（默认 20000，防死循环）
#   --fast          用粗步长（0.01）先筛一遍（快 10 倍，命中后再精算）
# ============================================================================

const TIME_SCALE: float = 0.0625

# ★ 2026-09-22 加：
#   --era stable ：只造"恒纪元开局"（至少一颗太阳在玩家半球、且行星挨着它）
#   稀有死法配额：三颗飞星太罕见，硬给它留几组（不然玩家一辈子遇不上）
const FLYSTAR_QUOTA: int = 5
const MIN_REAL_MIN: float = 20.0
const MAX_REAL_MIN: float = 90.0     # 宽谱：一次造 20~90 分钟，游戏侧再按窗口筛

# ---- 采样参数（要调就调这里）----
const STAR_MASS_MIN: float = 12000
const STAR_MASS_MAX: float = 16000
const STAR_R_MIN: float = 150.0        # 恒星离原点的距离范围
const STAR_R_MAX: float = 350.0
const STAR_SPEED_MIN: float = 1.0      # 恒星初速度大小范围
const STAR_SPEED_MAX: float = 4.2

const PLANET_MASS: float = 5.0
const PLANET_GAP_MIN: float = 120.0     # ★ 行星离恒星的最小距离（这批旧数据就是死在这：只有 ~52）
const PLANET_GAP_MAX: float = 150.0

# ---- 几何合法性检查（不合格的采样直接丢，省得白跑模拟）----
const MIN_STAR_STAR_DIST: float = 120.0
const MIN_PLANET_STAR_DIST: float = 60.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var target := 40
	var max_tries := 20000
	if "--target" in args:
		target = int(args[args.find("--target") + 1])
	if "--tries" in args:
		max_tries = int(args[args.find("--tries") + 1])
	var era_stable: bool = "--era" in args and args[args.find("--era") + 1] == "stable"
	var out_name: String = "user://candidates_stable.bin" if era_stable else "user://candidates.bin"
	print("模式：%s（输出 %s）" % ["恒纪元开局" if era_stable else "普通(宽谱)", out_name])

	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var lo := MIN_REAL_MIN * 60.0 * TIME_SCALE
	var hi := MAX_REAL_MIN * 60.0 * TIME_SCALE
	print("目标窗口: t ∈ [%.1f, %.1f]（现实 %.0f~%.0f 分钟，TIME_SCALE=%.4f）"
		% [lo, hi, MIN_REAL_MIN, MAX_REAL_MIN, TIME_SCALE])
	print("目标组数 %d，最多采样 %d 次" % [target, max_tries])

	var kept: Array = []
	var tries := 0
	var killed_short := 0
	var killed_long := 0
	var killed_geom := 0
	var killed_star := 0   # 死因与行星无关（恒星互撞）
	var t0 := Time.get_ticks_msec()

	while tries < max_tries and kept.size() < target:
		tries += 1
		var group := _sample(rng, era_stable)
		if group.is_empty():
			killed_geom += 1
			continue

		var bodies := OrbitMath.from_group(group)
		var reason_box: Array = [""]
		# 上限设成 hi：到 hi 还活着就说明"活太长"，直接丢，不用继续跑
		var t := OrbitMath.run_until_dead(bodies, hi, reason_box)
		if reason_box[0] == "" and t >= hi:
			killed_long += 1
			continue
		if t < lo:
			killed_short += 1
			continue

		# ★ 2026-09-22 加：只保留"死因和行星有关"的候选。
		#   否则一局结束时玩家看到的是"两颗太阳撞上了"，跟"我的星球扛不住"不是一回事。
		var reason: String = reason_box[0]
		if not (reason.contains("planet") or reason.contains("三颗飞星") or reason.contains("冷死了")):
			killed_star += 1
			continue

		# ★ 稀有死法配额：三颗飞星只留 FLYSTAR_QUOTA 组，超了就丢
		if reason.contains("三颗飞星"):
			if _flystar_count >= FLYSTAR_QUOTA:
				killed_star += 1
				continue
			_flystar_count += 1
			print("  （稀有：三颗飞星 %d/%d）" % [_flystar_count, FLYSTAR_QUOTA])

		group["time"] = t
		kept.append(group)
		print("✓ 第 %d 次采样合格：t=%.3f（现实 %.1f 分钟）死因=%s   [%d/%d]"
			% [tries, t, t / TIME_SCALE / 60.0, reason_box[0], kept.size(), target])
		# ★ 2026-09-22 加：每攒一组就存一次 —— 中途被打断也有得用（原来跑完才写）
		_save(kept, out_name)

	var cost := (Time.get_ticks_msec() - t0) / 1000.0
	print("---------------------------------------------------------------------------")
	print("采样 %d 次 → 合格 %d 组（太短 %d / 太长 %d / 几何不合格 %d / 恒星互撞 %d），用时 %.1f 秒"
		% [tries, kept.size(), killed_short, killed_long, killed_geom, killed_star, cost])
	if kept.size() > 0:
		print("合格率: %.4f%%" % (100.0 * kept.size() / tries))
		var f := FileAccess.open(out_name, FileAccess.WRITE)
		if f:
			f.store_var(kept)
			f.close()
			print("已写入 %s（%d 组）" % [out_name, kept.size()])
		else:
			print("!! 写文件失败")
	else:
		print("一组都没合格——把 PLANET_GAP_MIN 调大，或放宽窗口，再跑")
	quit()


func _save(kept: Array, out_name: String) -> void:
	# ★ 文件名必须传进来：否则恒纪元模式会把普通池覆盖掉
	var f := FileAccess.open(out_name, FileAccess.WRITE)
	if f:
		f.store_var(kept)
		f.close()


var _flystar_count: int = 0      # 已收的"三颗飞星"组数（稀有配额）


func _sample(rng: RandomNumberGenerator, era_stable: bool = false) -> Dictionary:
	# ---- 三颗恒星 ----
	var out := {}
	var keys := ["A", "B", "C"]
	var pos: Array = []
	for i in 3:
		var r := rng.randf_range(STAR_R_MIN, STAR_R_MAX)
		pos.append(_rand_dir(rng) * r)

	# 恒星之间别太近
	for i in 3:
		for j in range(i + 1, 3):
			if (pos[i] - pos[j]).length() < MIN_STAR_STAR_DIST:
				return {}

	for i in 3:
		out[keys[i]] = {
			"mass": rng.randf_range(STAR_MASS_MIN, STAR_MASS_MAX),
			"pos": pos[i],
			"vel": _rand_dir(rng) * rng.randf_range(STAR_SPEED_MIN, STAR_SPEED_MAX),
		}

	# ---- 行星：挑一颗恒星当母星，按"圆轨道速度"给初速 ----
	var host := rng.randi_range(0, 2)
	# 恒纪元模式：让行星落在母星的 -X 侧 → 从行星看，母星在 +X 半球（玩家在 +X 方向看向行星）
	# 否则 random 半球，一半的局开局是"黑夜"
	var dir_p: Vector3
	var guard := 0
	while true:
		dir_p = _rand_dir(rng)
		guard += 1
		if not era_stable:
			break
		if dir_p.x < -0.35:      # 母星在行星的 +X 侧
			break
		if guard > 200:
			return {}
	var gap := rng.randf_range(PLANET_GAP_MIN, PLANET_GAP_MAX)
	var ppos: Vector3 = pos[host] + dir_p * gap

	# 行星离**每一颗**恒星都要够远（不然一出生就被别的星吞掉）
	for i in 3:
		if (ppos - pos[i]).length() < MIN_PLANET_STAR_DIST:
			return {}

	var m_host: float = out[keys[host]]["mass"]
	var v_mag := sqrt(OrbitMath.G * m_host / gap)      # 近似圆轨道速度
	var tangent: Vector3 = dir_p.cross(_rand_dir(rng))
	if tangent.length() < 0.05:
		tangent = dir_p.cross(Vector3.UP)
	if tangent.length() < 0.05:
		tangent = Vector3.UP
	tangent = tangent.normalized()

	out["P"] = {
		"mass": PLANET_MASS,
		"pos": ppos,
		"vel": out[keys[host]]["vel"] + tangent * v_mag,
	}
	out["orbit_T"] = 2.0 * PI * sqrt(pow(gap, 3.0) / (OrbitMath.G * m_host))
	return out


func _rand_dir(rng: RandomNumberGenerator) -> Vector3:
	while true:
		var v := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		if v.length() > 0.001:
			return v.normalized()
	return Vector3.RIGHT
