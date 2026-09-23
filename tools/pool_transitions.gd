extends SceneTree

# tools/pool_transitions.gd —— 统计候选池里每个"世代"会经历几次纪元切换（雨汐 2026-09-23）
#
# 为什么：单世代太安静会让核心循环（环境剧变 → 资源重配 → 文明进化）转不起来。
#   实测稳定期中位数 27 分钟、而一世代只有 30~60 分钟 → 多数世代一次变化都碰不到。
#   解法是在【候选池筛选】上加约束（不动物理、不动游戏）：只保留"切换 ≥2 次"的组。
#   本文档先给出真实比例，再决定门槛定 ≥2 还是 ≥1。
#
# 判定口径与 era.gd 完全一致（阈值 0.5 / 3.0），不复制数字：
#   辐照强度 I = Σ (140 / d)²
#   I < TH_NIGHT → 长夜 ； I > TH_SCORCH → 烈日 ； 其余 → 恒纪元
#
# 跑法：
#   & "<godot.exe>" --headless --path "<项目>" --script res://tools/pool_transitions.gd

const TIME_SCALE: float = 0.0625
const REF_DIST: float = 140.0
const SAMPLE_STEPS: int = 500            # 每 0.5 模拟单位采一次（≈8 现实秒）
const TH_NIGHT: float = 0.5              # 与 era.gd 一致
const TH_SCORCH: float = 3.0             # 与 era.gd 一致


func _initialize() -> void:
	var f := FileAccess.open("user://candidates.bin", FileAccess.READ)
	if f == null:
		print("打不开 user://candidates.bin"); quit(); return
	var pool = f.get_var()
	f.close()
	if not (pool is Array) or pool.is_empty():
		print("池子是空的"); quit(); return

	var n: int = pool.size()
	var rows: Array = []          # {idx, t_min, switches, eras}
	var hist := {}                # 切换次数 → 组数

	print("开始统计 %d 组……" % n)
	for i in n:
		var g: Dictionary = pool[i]
		var bodies := OrbitMath.from_group(g)
		var max_t: float = float(g.get("time", 150.0)) + 3.0
		var t := 0.0
		var last_era := _era_of(_intensity(bodies))
		var switches := 0
		while t < max_t:
			for k in SAMPLE_STEPS:
				OrbitMath.step(bodies, OrbitMath.STEP)
				t += OrbitMath.STEP
			var e := _era_of(_intensity(bodies))
			if e != last_era:
				switches += 1
				last_era = e
			if OrbitMath.check_dead(bodies) != "":
				break
		var minutes: float = t / TIME_SCALE / 60.0
		rows.append({"idx": i, "t": t, "min": minutes, "sw": switches})
		hist[switches] = int(hist.get(switches, 0)) + 1

	# ---- 报告 ----
	print("\n===== 结果（池子 %d 组，阈值 0.5 / 3.0）=====" % n)
	var keys: Array = hist.keys()
	keys.sort()
	print("切换次数分布：")
	for k in keys:
		print("  %d 次 → %3d 组（%.0f%%）" % [k, hist[k], 100.0 * hist[k] / n])

	for th in [1, 2, 3, 4]:
		var c := 0
		for r in rows:
			if r["sw"] >= th:
				c += 1
		print("切换 ≥ %d 次的组：%3d 组（%.0f%%）" % [th, c, 100.0 * c / n])

	# 想要的：又能活 30~60 分钟、切换又 ≥2
	print("\n【目标区间：现实 30~60 分钟 且 切换 ≥2 次】")
	var hit: Array = []
	for r in rows:
		if r["min"] >= 30.0 and r["min"] <= 60.0 and r["sw"] >= 2:
			hit.append(r)
	print("  符合：%d 组（占池子 %.0f%%）" % [hit.size(), 100.0 * hit.size() / n])
	for r in hit.slice(0, 15):
		print("    #%d  时长 %.1f 分钟  切换 %d 次" % [r["idx"], r["min"], r["sw"]])
	if hit.size() > 15:
		print("    ……（共 %d 组）" % hit.size())

	# 顺便看看：切换次数和时长是不是负相关（乱 → 死得快）
	print("\n【交叉表：切换次数 × 时长中位】")
	var by_sw := {}
	for r in rows:
		var k: int = min(int(r["sw"]), 5)
		if not by_sw.has(k):
			by_sw[k] = []
		by_sw[k].append(float(r["min"]))
	var ks: Array = by_sw.keys()
	ks.sort()
	for k in ks:
		var arr: Array = by_sw[k]
		arr.sort()
		print("  切换 %s 次：%3d 组，时长中位 %.1f 分钟" % [str(k) if k < 5 else "5+", arr.size(), arr[arr.size() / 2]])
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


func _era_of(i: float) -> String:
	if i < TH_NIGHT:
		return "长夜"
	if i > TH_SCORCH:
		return "烈日"
	return "恒纪元"
