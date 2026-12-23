@tool
extends VoxelLodTerrain

# 地形画质档。默认的 micro 档把细节集中在玩家脚边，用更短的视距换取
# 0.25m 的近景体素、更短的首次加载和更高的帧率；需要更远视野时用：
#   --terrain-profile=balanced  0.5m，约 256m 视距
#   --terrain-profile=quality   0.5m，约 512m 视距（加载较慢）
#   --terrain-profile=legacy    1m，约 768m 视距（261223.4 的旧画质）
# 地形分辨率/视距是全局流送成本，切换档位需要重启场景，不能只改一个 uniform。

const WORLD_HALF_EXTENT := 4096.0
const LOD_COUNT := 5

func _ready():
	# 命令行 --terrain-profile=... 覆盖场景里的默认 micro 档。
	var profile := ""
	var terrain_seed := randi()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--terrain-profile="):
			profile = arg.trim_prefix("--terrain-profile=")
		elif arg.begins_with("--terrain-seed="):
			terrain_seed = int(arg.trim_prefix("--terrain-seed="))
	if profile != "":
		_apply_profile(profile)
	print("[terrain] profile=%s voxel=%.2fm view=%.0fm lod0=%.0fm collision_lods=%d" % [
		profile if profile != "" else _current_profile_name(),
		absf(scale.x),
		absf(scale.x) * float(view_distance),
		absf(scale.x) * lod_distance,
		collision_lod_count,
	])

	# 获取当前已分配的生成器（保留编辑器中的配置）
	var generator = get_generator()
	if generator and generator is VoxelGeneratorScript:
		# 生成器按世界坐标评估 SDF；节点缩放到 0.25/0.5 时必须同步体素
		# 世界尺寸，这样只提高分辨率，不改变行星形状/碰撞/植被采样结果。
		if generator.get("voxel_size") != null:
			generator.set("voxel_size", absf(scale.x))
		generator.seed = terrain_seed
		if generator.has_method("restart_with_seed"):
			generator.restart_with_seed(generator.seed)
		# 可选：强制刷新地形（可能需要重新生成网格）
		# 有些版本会自动刷新，不需要手动调用
		print("地形生成器种子已更新为: ", generator.seed)
	else:
		print("未找到生成器或类型不正确")


func _apply_profile(name: String) -> void:
	match name:
		"micro":
			_set_profile(0.25, 512, 32.0, 4, 64)
		"balanced":
			_set_profile(0.5, 512, 32.0, 3, 32)
		"quality":
			_set_profile(0.5, 1024, 64.0, 1, 32)
		"legacy":
			_set_profile(1.0, 768, 48.0, 1, 32)
		_:
			push_warning("[terrain] unknown profile '%s', keeping scene values" % name)


func _set_profile(voxel: float, view: int, lod_distance_value: float, collision_lods: int, mesh_block: int) -> void:
	scale = Vector3.ONE * voxel
	view_distance = view
	lod_distance = lod_distance_value
	secondary_lod_distance = lod_distance_value
	lod_count = LOD_COUNT
	collision_lod_count = collision_lods
	mesh_block_size = mesh_block
	# 世界半径保持 4096m，只按缩放换算成本地 voxel_bounds。
	var half_extent := WORLD_HALF_EXTENT / voxel
	voxel_bounds = AABB(
		Vector3(-half_extent, -half_extent, -half_extent),
		Vector3(half_extent * 2.0, half_extent * 2.0, half_extent * 2.0)
	)


func _current_profile_name() -> String:
	var voxel := absf(scale.x)
	if is_equal_approx(voxel, 0.25):
		return "micro"
	if is_equal_approx(voxel, 0.5):
		return "quality" if view_distance >= 1024 else "balanced"
	return "legacy"
