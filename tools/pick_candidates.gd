extends SceneTree

# ============================================================================
# 候选筛选器（第一步：只测量，不筛选）—— 2026-09-21 雨汐写
# ============================================================================
# 干什么：把 body.bin 里的每一组初始条件，用**纯数学**（OrbitMath）跑到死，
#        打印一张表：组号 / 存活 t / 现实分钟 / 死因 / 耗时 ms
#        最后给一份分布统计，方便决定"合格窗口"和"要不要粗筛"。
#
# 为什么用 SceneTree + --script：
#   不建场景、不渲染、不开窗口，几百组能在几秒~几分钟跑完。
#
# 跑法（在项目根目录，Godot 命令行里）：
#   godot --headless --script res://tools/pick_candidates.gd
#   可选参数（放在 -- 之后）：
#     --max-t 1000     跑到 t=1000 还没死就算"未死"
#     --limit 20       只跑前 20 组（先试手感用）
#
# ⚠ 关键：这里的物理**必须**用 OrbitMath（和游戏里同一份），否则预测白做。
# ============================================================================

const MAX_T_DEFAULT: float = 1000.0
const TIME_SCALE: float = 0.0625   # 和 universe.gd 保持一致（用来把 t 换算成现实分钟）

# 合格窗口（★ 用"现实分钟"定义，别硬编码 t）
const MIN_REAL_MIN: float = 20.0
const MAX_REAL_MIN: float = 40.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var max_t := MAX_T_DEFAULT
	var limit := -1
	if "--max-t" in args:
		max_t = float(args[args.find("--max-t") + 1])
	if "--limit" in args:
		limit = int(args[args.find("--limit") + 1])

	var path := "user://body.bin"
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		print("打不开 ", path, "（路径不对？或者游戏还没生成过它）")
		quit()
		return
	var data = f.get_var()
	f.close()
	if not (data is Array):
		print("body.bin 里不是数组，读出来的是: ", typeof(data))
		quit()
		return

	var total: int = data.size()   # data 是 Variant，这里必须显式标类型
	if limit > 0:
		total = mini(limit, total)
	print("候选组数: %d（本次跑 %d 组，max_t = %.1f）" % [data.size(), total, max_t])
	print("合格窗口: 现实 %.0f~%.0f 分钟 → t ∈ [%.1f, %.1f]"
		% [MIN_REAL_MIN, MAX_REAL_MIN,
		   MIN_REAL_MIN * 60.0 * TIME_SCALE, MAX_REAL_MIN * 60.0 * TIME_SCALE])
	print("---------------------------------------------------------------------------")
	print("%-6s %-10s %-12s %-14s %-8s" % ["组", "存活 t", "现实分钟", "死因", "耗时ms"])

	var lo := MIN_REAL_MIN * 60.0 * TIME_SCALE
	var hi := MAX_REAL_MIN * 60.0 * TIME_SCALE
	var n_short := 0     # 太短（< 20 分钟）
	var n_ok := 0        # 合格（20~40 分钟）
	var n_long := 0      # 太长（> 40 分钟但死了）
	var n_alive := 0     # 到上限还活着
	var t0 := Time.get_ticks_msec()

	for i in total:
		if not (data[i] is Dictionary):
			continue
		var bodies := OrbitMath.from_group(data[i])
		if bodies.size() < 4:
			continue
		var reason_box: Array = [""]
		var t_start := Time.get_ticks_msec()
		var t := OrbitMath.run_until_dead(bodies, max_t, reason_box)
		var cost := Time.get_ticks_msec() - t_start
		var real_min := t / TIME_SCALE / 60.0
		var reason: String = reason_box[0]
		if reason == "":
			reason = "未死"
			n_alive += 1
		elif t < lo:
			n_short += 1
		elif t <= hi:
			n_ok += 1
		else:
			n_long += 1
		print("%-6d %-10.3f %-12.3f %-14s %-8d" % [i, t, real_min, reason, cost])

	print("---------------------------------------------------------------------------")
	print("总计 %d 组，用时 %.1f 秒" % [total, (Time.get_ticks_msec() - t0) / 1000.0])
	print("太短(<%.0f分): %d    合格(%.0f~%.0f分): %d    太长(>%.0f分): %d    未死: %d"
		% [MIN_REAL_MIN, n_short, MIN_REAL_MIN, MAX_REAL_MIN, n_ok, MAX_REAL_MIN, n_long, n_alive])
	if total > 0:
		print("合格率: %.1f%%" % (100.0 * n_ok / total))
	quit()
