extends SceneTree

# tools/inspect_bin.gd —— 看清楚 body.bin 里到底存了什么（洪汐 2026-09-21）
# 跑法：
#   & "<godot.exe>" --headless --path "<项目目录>" --script res://tools/inspect_bin.gd

func _initialize() -> void:
	var f := FileAccess.open("user://body.bin", FileAccess.READ)
	if f == null:
		print("打不开 user://body.bin")
		quit(); return
	var data = f.get_var()
	f.close()
	print("顶层类型: ", type_string(typeof(data)))
	if not (data is Array):
		print("不是数组，内容：", data)
		quit(); return
	print("组数: ", data.size())
	print("第一组的类型: ", type_string(typeof(data[0])))
	var g = data[0]
	if g is Dictionary:
		print("第一组的键: ", g.keys())
		for k in g.keys():
			var v = g[k]
			print("  [", k, "] 类型=", type_string(typeof(v)))
			if v is Dictionary:
				for k2 in v.keys():
					var v2 = v[k2]
					print("      ", k2, " 类型=", type_string(typeof(v2)), "  值=", v2)
			else:
				print("      值=", v)
	else:
		print("第一组内容：", g)
	quit()
