extends SceneTree

# tools/era_stats.gd —— 统计"辐照强度 / 变化率"的真实分布（雨汐 2026-09-22）
#
# 目的：恒纪元 / 乱纪元的阈值不能拍脑袋，必须来自物理的真实数字。
# 做法：从候选池抽 N 组，用 OrbitMath（纯数学、不建场景）跑到死，
#       每 0.2 模拟单位采一次样，算强度和变化率，最后给百分位。
#
# 跑法：
#   & "<godot.exe>" --headless --path "<项目>" --script res://tools/era_stats.gd -- 15

const TIME_SCALE: float = 0.0625
const REF_DIST: float = 140.0          # 必须和 era.gd 的 REF_DIST 一致
const SAMPLE_STEPS: int = 200          # 每 200 步采样一次 = 0.2 模拟单位 = 3.2 现实秒
const DEFAULT_GROUPS: int = 15


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var want: int = int(args[0]) if args.size() > 0 else DEFAULT_GROUPS

	var f := FileAccess.open("user://candidates.bin", FileAccess.READ)
	if f == null:
		print("打不开 user://candidates.bin"); quit(); return
	var pool = f.get_var()
	f.close()
	if not (pool is Array) or pool.is_empty():
		print("池子是空的"); quit(); return

	var n: int = pool.size()
	var stride: int = max(1, n / max(1, want))
	print("抽样：%d 组（池子共 %d 组）" % [n / stride, n])

	var all_i: Array = []
	var all_r: Array = []
	var segments: Array = []          # 每组"连续低变化率"的段长（采样点数）
	var i_idx := 0
	while i_idx < n:
		var g: Dictionary = pool[i_idx]
		var bodies := OrbitMath.from_group(g)
		var max_t: float = float(g.get("time", 150.0)) + 3.0
		var t := 0.0
		var last_i := -1.0
		var stable_run := 0
		while t < max_t:
			for k in SAMPLE_STEPS:
				OrbitMath.step(bodies, OrbitMath.STEP)
				t += OrbitMath.STEP
			var I := _intensity(bodies)
			all_i.append(I)
			if last_i >= 0.0:
				var dt_real: float = SAMPLE_STEPS * OrbitMath.STEP / TIME_SCALE   # 现实秒
				var rate: float = absf(I - last_i) / dt_real
				all_r.append(rate)
				if rate < 0.05:
					stable_run += 1
				else:
					if stable_run > 0:
						segments.append(stable_run)
					stable_run = 0
			last_i = I
			if OrbitMath.check_dead(bodies) != "":
				break
		if stable_run > 0:
			segments.append(stable_run)
		i_idx += stride

	_report(all_i, all_r, segments)
	quit()


func _intensity(bodies: Array) -> float:
	var p := Vector3.ZERO
	var stars: Array = []
	for b in bodies:
		if b["name"] == "planet":
			p = b["pos"]
		else:
			stars.append(b["pos"])
	var s := 0.0
	for sp in stars:
		var d: float = maxf(sp.distance_to(p), 1.0)
		s += (REF_DIST * REF_DIST) / (d * d)
	return s


func _pct(arr: Array, p: float) -> float:
	if arr.is_empty():
		return 0.0
	var a := arr.duplicate()
	a.sort()
	var i: int = clampi(int(a.size() * p), 0, a.size() - 1)
	return float(a[i])


func _report(all_i: Array, all_r: Array, segments: Array) -> void:
	var sec_per_sample: float = SAMPLE_STEPS * OrbitMath.STEP / TIME_SCALE
	print("\n采样点 %d 个（每点 %.1f 现实秒）\n" % [all_i.size(), sec_per_sample])

	print("【辐照强度】")
	print("  最小 %.2f ｜ P10 %.2f ｜ 中位 %.2f ｜ P90 %.2f ｜ 最大 %.2f"
		% [_pct(all_i, 0.0), _pct(all_i, 0.1), _pct(all_i, 0.5), _pct(all_i, 0.9), _pct(all_i, 1.0)])

	print("\n【变化率】（每秒强度变化量）")
	print("  中位 %.3f ｜ P90 %.3f ｜ P99 %.3f ｜ 最大 %.3f"
		% [_pct(all_r, 0.5), _pct(all_r, 0.9), _pct(all_r, 0.99), _pct(all_r, 1.0)])

	print("\n【按候选阈值分档】")
	for th in [0.01, 0.02, 0.05, 0.10, 0.20, 0.50]:
		var cnt := 0
		for r in all_r:
			if r < th:
				cnt += 1
		print("  变化率 < %.2f 的时间占比：%.0f%%" % [th, 100.0 * cnt / max(1, all_r.size())])

	if not segments.is_empty():
		var secs: Array = []
		for s in segments:
			secs.append(s * sec_per_sample)
		print("\n【稳定期长度】（变化率 < 0.05 的连续段，共 %d 段）" % secs.size())
		print("  中位 %.0f 秒 ｜ P90 %.0f 秒 ｜ 最长 %.0f 秒"
			% [_pct(secs, 0.5), _pct(secs, 0.9), _pct(secs, 1.0)])
