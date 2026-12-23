@tool
extends VoxelLodTerrain

func _ready():
	# 获取当前已分配的生成器（保留编辑器中的配置）
	var generator = get_generator()
	if generator and generator is VoxelGeneratorScript:
		# 生成器按世界坐标评估 SDF；节点缩放到 0.5 时必须同步体素世界尺寸，
		# 这样只提高分辨率，不改变行星形状/碰撞/植被采样结果。
		if generator.get("voxel_size") != null:
			generator.set("voxel_size", absf(scale.x))
		# 默认每次随机；截图/调试时可用用户参数 --terrain-seed=123 固定地形。
		var terrain_seed := randi()
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--terrain-seed="):
				terrain_seed = int(arg.trim_prefix("--terrain-seed="))
		generator.seed = terrain_seed
		if generator.has_method("restart_with_seed"):
			generator.restart_with_seed(generator.seed)
		# 可选：强制刷新地形（可能需要重新生成网格）
		# 有些版本会自动刷新，不需要手动调用
		print("地形生成器种子已更新为: ", generator.seed)
	else:
		print("未找到生成器或类型不正确")
