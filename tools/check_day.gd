extends SceneTree

# tools/check_day.gd —— 统计一个池子里"恒纪元/白天开局"的比例（雨汐 2026-09-22）
# 跑法：
#   & "<godot.exe>" --headless --path "<项目目录>" --script res://tools/check_day.gd -- candidates.bin
#   参数可换：candidates.bin / candidates_stable.bin

const TIME_SCALE: float = 0.0625

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var fname: String = args[0] if args.size() > 0 else "candidates.bin"
	var f := FileAccess.open("user://" + fname, FileAccess.READ)
	if f == null:
		print("打不开 user://", fname)
		quit(); return
	var data = f.get_var()
	f.close()
	if not (data is Array) or data.is_empty():
		print("空的或格式不对")
		quit(); return

	var day := 0        # 至少一颗星在 +X 半球（dot > 0.2，玩家在 +X 看行星）
	var high := 0       # dot > 0.6（太阳高悬）
	var near := 0       # 有星距离 < 220
	var day_and_near := 0
	var min_dists: Array = []
	for g in data:
		if not (g is Dictionary):
			continue
		var ppos: Vector3 = g["P"]["pos"]
		var best := -9.0
		var dmin := 1e9
		for k in ["A", "B", "C"]:
			var d: Vector3 = g[k]["pos"] - ppos
			var dist := d.length()
			dmin = min(dmin, dist)
			if dist > 0.0:
				best = max(best, d.normalized().dot(Vector3.RIGHT))
		min_dists.append(dmin)
		if best > 0.2:
			day += 1
		if best > 0.6:
			high += 1
		if dmin < 220.0:
			near += 1
		if best > 0.2 and dmin < 220.0:
			day_and_near += 1

	var n: int = data.size()   # data 是 Variant，必须显式标类型
	print("%s：共 %d 组" % [fname, n])
	print("  至少一颗太阳在玩家半球(dot>0.2) : %d 组（%.0f%%）" % [day, 100.0 * day / n])
	print("  太阳高悬(dot>0.6)               : %d 组（%.0f%%）" % [high, 100.0 * high / n])
	print("  有恒星距离 < 220（挨着太阳）    : %d 组（%.0f%%）" % [near, 100.0 * near / n])
	print("  两者都满足（= 恒纪元开局）      : %d 组（%.0f%%）" % [day_and_near, 100.0 * day_and_near / n])
	min_dists.sort()
	if not min_dists.is_empty():
		print("  行星离最近恒星：最小 %.0f / 中位 %.0f" % [min_dists[0], min_dists[min_dists.size() / 2]])
	quit()
