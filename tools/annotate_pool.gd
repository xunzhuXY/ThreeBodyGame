extends SceneTree

# tools/annotate_pool.gd —— 给候选池"补字段"（雨汐 2026-09-23）
#
# 目的：给每一组算出一个 switches（存活期内的纪元切换次数），写回池子。
#   游戏侧（body.gd）挑组时就能直接筛 "switches >= 2"，不必重跑生成器。
#
# 为什么用"补字段"而不是重跑生成：
#   - 零重跑（几分钟 vs 2~3 小时）
#   - 保留全部数据，以后想改门槛（>=1 / >=3）只重跑这一步
#
# 判定口径与 era.gd 完全一致（0.5 / 3.0）：
#   I = Σ (140/d)² ； I<0.5 长夜 ； I>3.0 烈日 ； 其余 恒纪元
#
# 安全：先备份原池子到 candidates.bin.bak-before-annotate，再写回。
#
# 跑法：
#   & "<godot.exe>" --headless --path "<项目>" --script res://tools/annotate_pool.gd

const TIME_SCALE: float = 0.0625
const REF_DIST: float = 140.0
const SAMPLE_STEPS: int = 500
const TH_NIGHT: float = 0.5
const TH_SCORCH: float = 3.0
const POOL := "user://candidates.bin"


func _initialize() -> void:
	var f := FileAccess.open(POOL, FileAccess.READ)
	if f == null:
		print("打不开 ", POOL); quit(); return
	var pool = f.get_var()
	f.close()
	if not (pool is Array) or pool.is_empty():
		print("池子是空的"); quit(); return

	# 备份
	var bak := "user://candidates.bin.bak-before-annotate"
	var src := FileAccess.open(POOL, FileAccess.READ)
	if src:
		var raw: PackedByteArray = src.get_buffer(src.get_length())
		src.close()
		var dst := FileAccess.open(bak, FileAccess.WRITE)
		if dst:
			dst.store_buffer(raw)
			dst.close()
			print("已备份 → ", bak)

	var n: int = pool.size()
	print("开始标注 %d 组……" % n)
	for i in n:
		var g: Dictionary = pool[i]
		g["switches"] = _count_switches(g)
		g["real_minutes"] = float(g.get("time", 0.0)) / TIME_SCALE / 60.0
		if (i + 1) % 10 == 0:
			print("  …… %d / %d" % [i + 1, n])

	var out := FileAccess.open(POOL, FileAccess.WRITE)
	if out == null:
		print("写回失败！"); quit(); return
	out.store_var(pool)
	out.close()

	# 复核：写回去的字段还在不在
	var chk := FileAccess.open(POOL, FileAccess.READ)
	var back = chk.get_var()
	chk.close()
	var ok: int = 0
	var ge2: int = 0
	var ge2_time_ok: int = 0
	for g in back:
		if g.has("switches"):
			ok += 1
		if int(g.get("switches", 0)) >= 2:
			ge2 += 1
			var m: float = float(g.get("real_minutes", 0.0))
			if m >= 30.0 and m <= 60.0:
				ge2_time_ok += 1
	print("\n===== 完成 =====")
	print("  带 switches 字段的组：%d / %d" % [ok, back.size()])
	print("  switches >= 2 ：%d 组" % ge2)
	print("  switches >= 2 且 30~60 分钟：%d 组" % ge2_time_ok)
	quit()


func _count_switches(g: Dictionary) -> int:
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
	return switches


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
