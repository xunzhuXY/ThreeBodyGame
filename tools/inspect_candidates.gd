extends SceneTree

# tools/inspect_candidates.gd —— 看一眼 candidates.bin 里攒了多少、寿命分布如何（雨汐 2026-09-22）
# 跑法：& "<godot.exe>" --headless --path "<项目目录>" --script res://tools/inspect_candidates.gd

const TIME_SCALE: float = 0.0625

func _initialize() -> void:
	var f := FileAccess.open("user://candidates.bin", FileAccess.READ)
	if f == null:
		print("没有 user://candidates.bin")
		quit(); return
	var data = f.get_var()
	f.close()
	if not (data is Array):
		print("不是数组：", type_string(typeof(data)))
		quit(); return

	var ts: Array = []
	for g in data:
		if g is Dictionary and g.has("time"):
			ts.append(float(g["time"]))
	ts.sort()
	print("候选池组数: %d" % data.size())
	if ts.is_empty():
		quit(); return
	var mid: float = ts[ts.size() / 2]
	print("存活 t：最小 %.3f / 中位 %.3f / 最大 %.3f" % [ts[0], mid, ts[-1]])
	print("换算现实分钟：最小 %.1f / 中位 %.1f / 最大 %.1f"
		% [ts[0] / TIME_SCALE / 60.0, mid / TIME_SCALE / 60.0, ts[-1] / TIME_SCALE / 60.0])
	print("第一组的键: ", data[0].keys())
	# 抽 5 组看看具体数值
	for i in mini(5, data.size()):
		var g = data[i]
		var laps := 0.0
		if g.has("orbit_T") and float(g["orbit_T"]) > 0.0:
			laps = float(g["time"]) / float(g["orbit_T"])
		print("  [%d] t=%.3f (%.1f 分钟) | 能看 %.2f 圈 | A质量 %.0f | P位置 %s"
			% [i, g["time"], float(g["time"]) / TIME_SCALE / 60.0, laps,
			   g["A"]["mass"], str(g["P"]["pos"].round())])
	quit()
