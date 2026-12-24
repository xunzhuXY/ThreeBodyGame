@tool
extends VoxelLodTerrain

# 地形画质档。当前默认是 0.25m 平滑 micro（No Man's Sky 方向的平滑地表）：
# 近景 0.25m、128m 视距，128m 外由 VoxelLodTerrainFar 的 2m 平滑远景接手。
# 世界种子和体素数据会持久化，默认 seed=7 的预热缓存随包提供。
#   --terrain-profile=balanced  0.5m，约 256m 视距
#   --terrain-profile=quality   0.5m，约 512m 视距（加载较慢）
#   --terrain-profile=legacy    1m，约 768m 视距（261223.4 的旧画质）
# 地形分辨率/视距是全局流送成本，切换档位需要重启场景，不能只改一个 uniform。
#
# --terrain-blocky 仍保留为可选实验；--terrain-smooth 是兼容旧命令的开关。

const WORLD_HALF_EXTENT := 4096.0
const LOD_COUNT := 5
const BLOCKY_SHADER := preload("res://scene/planet/blocky_terrain.gdshader")
const BLOCKY_TEXTURES: Array[Texture2D] = [
	preload("res://assets/terrain/grass_albedo.png"),
	preload("res://assets/terrain/rock_albedo.png"),
	preload("res://assets/terrain/sand_albedo.png"),
	preload("res://assets/terrain/snow_albedo.png"),
]
const BLOCKY_MACRO: Texture2D = preload("res://assets/terrain/macro_noise.png")
const WORLD_SEED_PATH := "user://world_terrain.cfg"
const WORLD_FORMAT_VERSION := 1
const DEFAULT_WORLD_SEED := 7
const CACHE_DIR := "user://terrain_cache"
const PREWARM_DIR := "res://assets/terrain_cache"
# 改变生成器/图层/体素格式时加一，旧缓存自动停止使用。
const CACHE_VERSION := "v12"

func _ready():
	# 261224.3 起，默认是 0.125m blocky ultra（Teardown 方向）。
	# 平滑回退：--terrain-smooth（不带 profile 时回到 0.25m smooth micro）。
	# 兼容旧参数：--terrain-blocky、--terrain-profile=...
	var profile := ""
	var cli_seed := -1
	var new_seed := false
	var blocky := false
	var smooth_requested := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--terrain-profile="):
			profile = arg.trim_prefix("--terrain-profile=")
		elif arg.begins_with("--terrain-seed="):
			cli_seed = int(arg.trim_prefix("--terrain-seed="))
		elif arg == "--terrain-new-seed":
			new_seed = true
		elif arg == "--terrain-smooth":
			blocky = false
			smooth_requested = true
		elif arg == "--terrain-blocky":
			blocky = true
	var terrain_seed := _resolve_world_seed(cli_seed, new_seed)
	if profile == "":
		profile = "ultra" if blocky else "micro"
	_apply_profile(profile)
	print("[terrain] profile=%s voxel=%.2fm view=%.0fm lod0=%.0fm collision_lods=%d blocky=%s" % [
		profile if profile != "" else _current_profile_name(),
		absf(scale.x),
		absf(scale.x) * float(view_distance),
		absf(scale.x) * lod_distance,
		collision_lod_count,
		blocky,
	])

	# 获取当前已分配的生成器（保留编辑器中的配置）
	if blocky:
		_enable_blocky()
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

	_setup_near_cache(terrain_seed, profile, blocky)


func _resolve_world_seed(cli_seed: int, new_seed: bool) -> int:
	if cli_seed >= 0:
		return cli_seed
	# 编辑器里的 @tool 只做预览，不要创建/改写用户的种子存档。
	if Engine.is_editor_hint():
		return randi()
	var cfg := ConfigFile.new()
	var err := cfg.load(WORLD_SEED_PATH)
	if not new_seed and err == OK and int(cfg.get_value("terrain", "world_format", 0)) == WORLD_FORMAT_VERSION:
		var saved := int(cfg.get_value("terrain", "seed", -1))
		if saved >= 0:
			if str(cfg.get_value("terrain", "cache_version", "")) != CACHE_VERSION:
				cfg.set_value("terrain", "cache_version", CACHE_VERSION)
				cfg.save(WORLD_SEED_PATH)
			return saved
	# 首次运行（或旧格式种子存档）固定到 7；这样能直接命中随包预热的缓存。
	# 想要新世界用 --terrain-new-seed，指定种子用 --terrain-seed=N。
	var generated := randi() if new_seed else DEFAULT_WORLD_SEED
	cfg.set_value("terrain", "seed", generated)
	cfg.set_value("terrain", "world_format", WORLD_FORMAT_VERSION)
	cfg.set_value("terrain", "cache_version", CACHE_VERSION)
	cfg.save(WORLD_SEED_PATH)
	print("[terrain] world seed=%d saved to %s" % [generated, WORLD_SEED_PATH])
	return generated


func _setup_near_cache(seed_value: int, profile_name: String, is_blocky: bool) -> void:
	if Engine.is_editor_hint():
		return
	var cache_root := ProjectSettings.globalize_path(CACHE_DIR)
	DirAccess.make_dir_recursive_absolute(cache_root)
	var mode := "blocky" if is_blocky else "smooth"
	var file_name := "near_%s_%d_%s_%s.sqlite" % [CACHE_VERSION, seed_value, profile_name, mode]
	var path := "%s/%s" % [CACHE_DIR, file_name]
	_copy_prewarm_cache(file_name)
	var stream := VoxelStreamSQLite.new()
	stream.database_path = path
	stream.save_generator_output = true
	set_stream(stream)
	# 保持生成的块在内存中，save_generator_output 才会落盘；同时减少流送重复生成。
	cache_generated_blocks = true
	print("[terrain] near cache=%s" % path)


func _copy_prewarm_cache(file_name: String) -> void:
	var dst := ProjectSettings.globalize_path("%s/%s" % [CACHE_DIR, file_name])
	if FileAccess.file_exists(dst):
		return
	var src := ProjectSettings.globalize_path("%s/%s" % [PREWARM_DIR, file_name])
	if not FileAccess.file_exists(src):
		return
	var err := DirAccess.copy_absolute(src, dst)
	if err == OK:
		print("[terrain] prewarm cache copied: %s" % file_name)


func _enable_blocky() -> void:
	# 用草/岩/沙/雪四个方块模型组成 VoxelBlockyLibrary；网格没有 Transvoxel 的
	# CUSTOM0，所以材质换成同一套三平面贴图的无过渡版本。碰撞沿用方块 AABB。
	var lib := VoxelBlockyLibrary.new()
	# ID 0 必须保留给空气；1..4 分别是草/岩石/沙/雪。
	# 每个模型带独立材质（同 shader、不同贴图），避免把所有地貌塞进一个
	# 世界三平面材质。绘制调用会多一点，但贴图和颜色是正确的方块语义。
	lib.add_model(VoxelBlockyModelEmpty.new())
	for i in 4:
		var cube := VoxelBlockyModelCube.new()
		cube.atlas_size_in_tiles = Vector2i(1, 1)
		cube.collision_aabbs = [AABB(Vector3.ZERO, Vector3.ONE)]
		var mat := ShaderMaterial.new()
		mat.shader = BLOCKY_SHADER
		mat.set_shader_parameter("albedo_tex", BLOCKY_TEXTURES[i])
		mat.set_shader_parameter("macro_noise", BLOCKY_MACRO)
		cube.set_material_override(0, mat)
		lib.add_model(cube)
	lib.bake()
	var blocky_mesher := VoxelMesherBlocky.new()
	blocky_mesher.library = lib
	if has_method("set_mesher"):
		call("set_mesher", blocky_mesher)
	else:
		set("mesher", blocky_mesher)
	# 让 4 个模型的 material_override 生效；平滑地形材质不再用于方块模式。
	material = null
	print("[terrain] blocky mesher enabled (grass/rock/sand/snow materials)")


func _apply_profile(name: String) -> void:
	match name:
		"micro":
			_set_profile(0.25, 512, 32.0, 4, 64)
		"ultra":
			# 0.25m 近景；LOD0 半径 16m，4 级 LOD 覆盖到 96m。16m 内保持
			# 0.25m 真方块，16m 外再进入 0.5m/1m/2m LOD；更远处由
			# VoxelLodTerrainFar 的 2m 平滑 LOD（512m 视距，含碰撞）接手。
			_set_profile(0.25, 384, 64.0, 4, 128, 4)
		"balanced":
			_set_profile(0.5, 512, 32.0, 3, 32)
		"quality":
			_set_profile(0.5, 1024, 64.0, 1, 32)
		"legacy":
			_set_profile(1.0, 768, 48.0, 1, 32)
		_:
			push_warning("[terrain] unknown profile '%s', keeping scene values" % name)


func _set_profile(voxel: float, view: int, lod_distance_value: float, collision_lods: int, mesh_block: int, lod_count_value: int = LOD_COUNT) -> void:
	scale = Vector3.ONE * voxel
	view_distance = view
	lod_distance = lod_distance_value
	secondary_lod_distance = lod_distance_value
	lod_count = lod_count_value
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
	if is_equal_approx(voxel, 0.125):
		return "ultra"
	if is_equal_approx(voxel, 0.25):
		return "micro"
	if is_equal_approx(voxel, 0.5):
		return "quality" if view_distance >= 1024 else "balanced"
	return "legacy"
