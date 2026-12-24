extends Node3D

# 体素植被流送管理器（2026-12-23 植被阶段）
#
# 说明：
# - 不依赖物理射线，直接用 SphereGenerator 的 sample_surface_radius() 求地表，
#   所以植被在碰撞流送之前就能铺满；树/草在 LOD0/LOD1 的地形上可能略有高低差，
#   树根模型本身向下埋了 0.75m 可遮住。
# - 地形按 3D 立方体块切成 chunk（树 32m、草 16m），只保留玩家附近范围内的块；
#   进入范围才生成，离开就释放。块内容由 chunk 坐标 + 行星种子决定，生成是确定性的。
# - 树/灌木/岩石使用同一套顶点色材质；草/花用可随风摆动的双面材质。
# - 生成在每帧预算内分批进行，避免一次铺完造成长时间卡顿。

const TREE_SCENE_PATHS := [
	"res://assets/vegetation/tree_oak_a.glb",
	"res://assets/vegetation/tree_oak_b.glb",
	"res://assets/vegetation/tree_oak_tall_a.glb",
	"res://assets/vegetation/tree_pine_a.glb",
	"res://assets/vegetation/tree_pine_b.glb",
]
# 远处树 LOD：同物种但只有 3 个叶团、6 边椭球，约 100 面；只负责 160–256m 的森林轮廓。
const TREE_FAR_SCENE_PATHS := [
	"res://assets/vegetation/tree_oak_a_far.glb",
	"res://assets/vegetation/tree_oak_b_far.glb",
	"res://assets/vegetation/tree_oak_tall_a_far.glb",
	"res://assets/vegetation/tree_pine_a_far.glb",
	"res://assets/vegetation/tree_pine_b_far.glb",
]
const BUSH_SCENE_PATHS := [
	"res://assets/vegetation/bush_a.glb",
	"res://assets/vegetation/bush_b.glb",
]
const ROCK_SCENE_PATHS := [
	"res://assets/vegetation/rock_a.glb",
	"res://assets/vegetation/rock_b.glb",
]
const GRASS_SCENE_PATH := "res://assets/vegetation/grass_tuft.glb"
const FLOWER_SCENE_PATH := "res://assets/vegetation/flower.glb"

const TREE_MATERIAL := preload("res://scene/vegetation/tree_material.tres")
const ROCK_MATERIAL := preload("res://scene/vegetation/rock_material.tres")
const GRASS_MATERIAL := preload("res://scene/vegetation/grass_material.tres")
const FLOWER_MATERIAL := preload("res://scene/vegetation/flower_material.tres")

@export_group("World")
@export var enabled: bool = true
@export var terrain_path: NodePath = ^"../Body/Planet2/VoxelLodTerrain2"
@export var debug_log: bool = false

@export_group("Trees / rocks")
@export var tree_radius: float = 256.0
@export var tree_far_distance: float = 160.0
# 树块用 64m：块内树共用同一种树的 MultiMesh，块越大 draw call 越少，
# 对林冠阴影 pass 的收益尤其大（32m 时阴影 pass 会把 draw call 推到 700+）。
@export var tree_chunk_size: float = 64.0
@export var tree_cell_size: float = 8.0
@export var tree_forest_threshold: float = -0.15
@export var tree_scale_min: float = 0.85
@export var tree_scale_max: float = 1.25
@export var rock_slope_min_dot: float = 0.70
# 法线与径向的 dot 低于此值不长树（0.86 约等于 30° 坡）。
@export var tree_slope_min_dot: float = 0.86
@export var player_clear_radius: float = 2.5
# 出生点附近留一小块草地：玩家固定在 +X 一边落地，不会一睁眼就在树冠里。
@export var spawn_clearing_radius: float = 12.0
# 块与 3500m 球面相交判定的径向余量（地形高度约 ±41m）。
@export var terrain_shell_margin: float = 55.0

@export_group("Grass / flowers")
@export var grass_radius: float = 64.0
@export var grass_chunk_size: float = 16.0
@export var grass_cell_size: float = 0.90
@export var grass_patch_threshold: float = -0.40
@export var grass_density: float = 0.92
@export var grass_scale_min: float = 0.75
@export var grass_scale_max: float = 1.25
@export var flower_chance: float = 0.03
@export var flower_scale_min: float = 0.45
@export var flower_scale_max: float = 0.7

@export_group("Streaming")
@export var target_refresh_interval: float = 0.25
@export var load_budget_usec: int = 4000

var terrain: VoxelLodTerrain
var generator
var _player: Node3D

var _tree_meshes: Array[Mesh] = []
var _tree_far_meshes: Array[Mesh] = []
var _bush_meshes: Array[Mesh] = []
var _rock_meshes: Array[Mesh] = []
var _grass_mesh: Mesh
var _flower_mesh: Mesh

var _tree_chunks: Dictionary = {}
var _grass_chunks: Dictionary = {}
var _tree_targets: Dictionary = {}
var _grass_targets: Dictionary = {}
var _pending_tree: Array[Vector3i] = []
var _pending_grass: Array[Vector3i] = []

var _last_seed: int = 0
var _spawn_clear_position := Vector3.ZERO
var _forest_noise: FastNoiseLite
var _grass_noise: FastNoiseLite
var _target_timer: float = 0.0
var _ready_ok: bool = false
var _ready_logged: bool = false
var _stats: Dictionary = {}

const FOREST_NOISE_SCALE := 0.006
const GRASS_NOISE_SCALE := 0.055
const EARLY_GRASS_MARGIN := 8.0

# 花色：这些会乘在灰色花瓣的顶点色上，因此是线性空间近似值。
const FLOWER_TINTS := [
	Color(1.0, 0.98, 0.92, 1.0),   # 奶白
	Color(1.0, 0.72, 0.15, 1.0),   # 暖黄
	Color(1.0, 0.50, 0.65, 1.0),   # 粉红
	Color(0.65, 0.55, 1.0, 1.0),   # 紫
	Color(1.0, 0.50, 0.20, 1.0),   # 橙
]


func _ready() -> void:
	_load_assets()
	_resolve_generator()


func _process(delta: float) -> void:
	if not enabled:
		return
	if not _ready_ok:
		_ready_ok = _resolve_generator()
		if not _ready_ok:
			return
	if _player == null:
		_player = get_tree().get_first_node_in_group("Player") as Node3D
		if _player == null:
			return
	var player_pos := _player.global_position
	if player_pos.length_squared() < 1.0:
		return

	var current_seed := int(generator.get("seed"))
	if current_seed != _last_seed:
		_last_seed = current_seed
		_clear_all_chunks()
		_setup_noises()
		_refresh_spawn_clearing()
		_ready_logged = false

	_target_timer -= delta
	if _target_timer <= 0.0:
		_target_timer = target_refresh_interval
		_refresh_targets()

	_load_some()

	if debug_log and not _ready_logged and _pending_tree.is_empty() and _pending_grass.is_empty():
		_ready_logged = true
		_stats = get_vegetation_stats()
		print("[vegetation] ready: ", _stats)


func set_vegetation_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		_clear_all_chunks()


func get_vegetation_stats() -> Dictionary:
	var trees := 0
	var bushes := 0
	var rocks := 0
	var grass := 0
	var flowers := 0
	for node in _tree_chunks.values():
		if node == null:
			continue
		for child in node.get_children():
			if child is MultiMeshInstance3D:
				var count: int = (child as MultiMeshInstance3D).multimesh.instance_count
				match child.name:
					"Trees":
						trees += count
					"Bushes":
						bushes += count
					"Rocks":
						rocks += count
	for node in _grass_chunks.values():
		if node == null:
			continue
		for child in node.get_children():
			if child is MultiMeshInstance3D:
				var count: int = (child as MultiMeshInstance3D).multimesh.instance_count
				match child.name:
					"Grass":
						grass += count
					"Flowers":
						flowers += count
	return {
		"tree_chunks": _tree_chunks.size(),
		"grass_chunks": _grass_chunks.size(),
		"trees": trees,
		"bushes": bushes,
		"rocks": rocks,
		"grass": grass,
		"flowers": flowers,
	}


# ---------------------------------------------------------------------------
# initialization / assets
# ---------------------------------------------------------------------------

func _resolve_generator() -> bool:
	if terrain == null:
		terrain = get_node_or_null(terrain_path) as VoxelLodTerrain
	if terrain == null:
		push_warning("[vegetation] 找不到 VoxelLodTerrain: %s" % str(terrain_path))
		return false
	var g = terrain.get_generator()
	if g == null or not g.has_method("sample_surface_radius"):
		push_warning("[vegetation] 生成器没有 sample_surface_radius()，无法散布植被")
		return false
	if generator == null:
		generator = g
		_last_seed = int(generator.get("seed"))
		_setup_noises()
		_refresh_spawn_clearing()
	return true


func _refresh_spawn_clearing() -> void:
	if generator != null and generator.has_method("sample_surface_position"):
		# 当前开局固定把 Player 根节点放在 (3560, 0, 0)，因此落点方向是 +X。
		_spawn_clear_position = generator.sample_surface_position(Vector3.RIGHT)


func _load_assets() -> void:
	_tree_meshes.clear()
	for path in TREE_SCENE_PATHS:
		var m := _load_mesh_from_scene(path)
		if m != null:
			_tree_meshes.append(m)
	_tree_far_meshes.clear()
	for path in TREE_FAR_SCENE_PATHS:
		var fm := _load_mesh_from_scene(path)
		if fm != null:
			_tree_far_meshes.append(fm)
	_bush_meshes.clear()
	for path in BUSH_SCENE_PATHS:
		var m := _load_mesh_from_scene(path)
		if m != null:
			_bush_meshes.append(m)
	_rock_meshes.clear()
	for path in ROCK_SCENE_PATHS:
		var m := _load_mesh_from_scene(path)
		if m != null:
			_rock_meshes.append(m)
	_grass_mesh = _load_mesh_from_scene(GRASS_SCENE_PATH)
	_flower_mesh = _load_mesh_from_scene(FLOWER_SCENE_PATH)
	if debug_log:
		print("[vegetation] meshes: trees=%d far_trees=%d bushes=%d rocks=%d grass=%s flower=%s" % [
			_tree_meshes.size(), _tree_far_meshes.size(), _bush_meshes.size(), _rock_meshes.size(),
			str(_grass_mesh != null), str(_flower_mesh != null)])


func _load_mesh_from_scene(path: String) -> Mesh:
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("[vegetation] 无法加载植被场景: " + path)
		return null
	var inst := scene.instantiate()
	var mesh := _find_mesh(inst)
	inst.free()
	return mesh


func _find_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D:
		return (node as MeshInstance3D).mesh
	for child in node.get_children():
		var mesh := _find_mesh(child)
		if mesh != null:
			return mesh
	return null


func _setup_noises() -> void:
	_forest_noise = FastNoiseLite.new()
	_forest_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_forest_noise.seed = _last_seed + 101
	_forest_noise.frequency = 1.0
	_forest_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_forest_noise.fractal_octaves = 2
	_forest_noise.fractal_gain = 0.5
	_forest_noise.fractal_lacunarity = 2.0

	_grass_noise = FastNoiseLite.new()
	_grass_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_grass_noise.seed = _last_seed + 202
	_grass_noise.frequency = 1.0
	_grass_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_grass_noise.fractal_octaves = 2
	_grass_noise.fractal_gain = 0.5
	_grass_noise.fractal_lacunarity = 2.0


# ---------------------------------------------------------------------------
# streaming
# ---------------------------------------------------------------------------

func _refresh_targets() -> void:
	var player_pos := _player.global_position
	var desired_trees := _compute_desired_chunks(player_pos, tree_chunk_size, tree_radius)
	var desired_grass := _compute_desired_chunks(player_pos, grass_chunk_size, grass_radius)

	_tree_targets = desired_trees
	_grass_targets = desired_grass

	for key in _tree_chunks.keys():
		if not desired_trees.has(key):
			_free_chunk(_tree_chunks[key])
			_tree_chunks.erase(key)
	for key in _grass_chunks.keys():
		if not desired_grass.has(key):
			_free_chunk(_grass_chunks[key])
			_grass_chunks.erase(key)

	_pending_tree.clear()
	for key in desired_trees.keys():
		if not _tree_chunks.has(key):
			_pending_tree.append(key)
	_pending_tree.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return _chunk_distance_sq(a, tree_chunk_size, player_pos) < _chunk_distance_sq(b, tree_chunk_size, player_pos)
	)

	_pending_grass.clear()
	for key in desired_grass.keys():
		if not _grass_chunks.has(key):
			_pending_grass.append(key)
	_pending_grass.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return _chunk_distance_sq(a, grass_chunk_size, player_pos) < _chunk_distance_sq(b, grass_chunk_size, player_pos)
	)

	if _pending_tree.is_empty() and _pending_grass.is_empty():
		# 已经追上了玩家；下一次目标变化后允许再次打日志。
		_ready_logged = true


func _load_some() -> void:
	var start := Time.get_ticks_usec()
	# 初始铺满时允许一帧多块（遮罩还在）；正常行走时一帧最多一块，
	# 避免“新树块 + 新草块”叠在同一帧把帧时间翻倍。
	var one_chunk_per_frame := _ready_logged
	while Time.get_ticks_usec() - start < load_budget_usec:
		var did_work := false

		if not _pending_tree.is_empty():
			var key: Vector3i = _pending_tree.pop_front()
			if _tree_targets.has(key) and not _tree_chunks.has(key):
				var tree_start := Time.get_ticks_usec()
				var tree_chunk = _build_tree_chunk(key)
				if tree_chunk != null:
					add_child(tree_chunk)
				_tree_chunks[key] = tree_chunk
				did_work = true
				if debug_log and float(Time.get_ticks_usec() - tree_start) > 50000.0:
					print("[vegetation] slow tree build %.1fms" % (float(Time.get_ticks_usec() - tree_start) / 1000.0))
				if one_chunk_per_frame:
					break

		if not _pending_grass.is_empty() and Time.get_ticks_usec() - start < load_budget_usec:
			var gkey: Vector3i = _pending_grass.pop_front()
			if _grass_targets.has(gkey) and not _grass_chunks.has(gkey):
				var grass_start := Time.get_ticks_usec()
				var grass_chunk = _build_grass_chunk(gkey)
				if grass_chunk != null:
					add_child(grass_chunk)
				_grass_chunks[gkey] = grass_chunk
				did_work = true
				if debug_log and float(Time.get_ticks_usec() - grass_start) > 50000.0:
					print("[vegetation] slow grass build %.1fms" % (float(Time.get_ticks_usec() - grass_start) / 1000.0))
				if one_chunk_per_frame:
					break

		if not did_work:
			break


func _compute_desired_chunks(player_pos: Vector3, chunk_size: float, radius: float) -> Dictionary:
	var result := {}
	var pkey := _position_chunk(player_pos, chunk_size)
	var span := int(ceil((radius + chunk_size) / chunk_size))
	var base_radius := float(generator.get("radius"))
	var r2 := radius * radius
	for dx in range(-span, span + 1):
		for dy in range(-span, span + 1):
			for dz in range(-span, span + 1):
				var key := pkey + Vector3i(dx, dy, dz)
				if _chunk_distance_sq(key, chunk_size, player_pos) > r2:
					continue
				if not _chunk_intersects_shell(key, chunk_size, base_radius):
					continue
				result[key] = true
	return result


func _chunk_intersects_shell(key: Vector3i, chunk_size: float, base_radius: float) -> bool:
	var min_r := INF
	var max_r := 0.0
	for ci in 8:
		var corner := (Vector3(key) + Vector3(float(ci & 1), float((ci >> 1) & 1), float((ci >> 2) & 1))) * chunk_size
		var r := corner.length()
		min_r = minf(min_r, r)
		max_r = maxf(max_r, r)
	return max_r >= base_radius - terrain_shell_margin and min_r <= base_radius + terrain_shell_margin


func _chunk_distance_sq(key: Vector3i, chunk_size: float, point: Vector3) -> float:
	var bmin := Vector3(key) * chunk_size
	var bmax := bmin + Vector3.ONE * chunk_size
	var closest := Vector3(
		clampf(point.x, bmin.x, bmax.x),
		clampf(point.y, bmin.y, bmax.y),
		clampf(point.z, bmin.z, bmax.z)
	)
	return closest.distance_squared_to(point)


func _free_chunk(node) -> void:
	if node != null:
		node.queue_free()


func _clear_all_chunks() -> void:
	for node in _tree_chunks.values():
		_free_chunk(node)
	for node in _grass_chunks.values():
		_free_chunk(node)
	_tree_chunks.clear()
	_grass_chunks.clear()
	_tree_targets.clear()
	_grass_targets.clear()
	_pending_tree.clear()
	_pending_grass.clear()


func _position_chunk(pos: Vector3, chunk_size: float) -> Vector3i:
	return Vector3i(
		int(floor(pos.x / chunk_size)),
		int(floor(pos.y / chunk_size)),
		int(floor(pos.z / chunk_size))
	)


# ---------------------------------------------------------------------------
# chunk geometry
# ---------------------------------------------------------------------------

func _chunk_frame(key: Vector3i, chunk_size: float) -> Dictionary:
	var center := (Vector3(key) + Vector3(0.5, 0.5, 0.5)) * chunk_size
	var up := center.normalized()
	var helper := Vector3.UP
	if absf(up.dot(helper)) > 0.95:
		helper = Vector3.RIGHT
	var tx := up.cross(helper).normalized()
	var ty := up.cross(tx).normalized()
	return {"up": up, "tx": tx, "ty": ty, "center": center}


func _tangent_to_direction(up: Vector3, tx: Vector3, ty: Vector3, u: float, v: float) -> Vector3:
	var inv_r := 1.0 / maxf(1.0, float(generator.get("radius")))
	return (up + (tx * u + ty * v) * inv_r).normalized()


func _upright_basis(up: Vector3, yaw: float) -> Basis:
	# 建立一个局部 Y = up 的基，再绕局部 Y 转 yaw。
	# 之前用 Basis(up, yaw) 只会绕径向轴旋转，模型的 Y 轴并没有指向径向，
	# 导致草和树都侧躺着。
	var helper := Vector3.FORWARD
	if absf(up.dot(helper)) > 0.95:
		helper = Vector3.RIGHT
	var tangent := up.cross(helper).normalized()
	return Basis.looking_at(tangent, up) * Basis(Vector3.UP, yaw)


func _hash_key(key: Vector3i, salt: int) -> int:
	var h: int = int(key.x) * 73856093 ^ int(key.y) * 19349663 ^ int(key.z) * 83492791
	h ^= int(salt) * 2654435761
	h = (h ^ (h >> 13)) & 0x7FFFFFFF
	return h


func _forest_value(pos: Vector3) -> float:
	return _forest_noise.get_noise_3d(pos.x * FOREST_NOISE_SCALE, pos.y * FOREST_NOISE_SCALE, pos.z * FOREST_NOISE_SCALE)


func _grass_value(pos: Vector3) -> float:
	return _grass_noise.get_noise_3d(pos.x * GRASS_NOISE_SCALE, pos.y * GRASS_NOISE_SCALE, pos.z * GRASS_NOISE_SCALE)


func _build_tree_chunk(key: Vector3i):
	if _tree_meshes.is_empty():
		return null
	var frame := _chunk_frame(key, tree_chunk_size)
	var up: Vector3 = frame["up"]
	var tx: Vector3 = frame["tx"]
	var ty: Vector3 = frame["ty"]
	var rng := RandomNumberGenerator.new()
	rng.seed = _hash_key(key, 7001)

	var player_pos := _player.global_position
	var tree_index := _hash_key(key, 7003) % _tree_meshes.size()
	var tree_far: bool = (frame["center"] as Vector3).distance_to(player_pos) > tree_far_distance and not _tree_far_meshes.is_empty()
	var tree_mesh: Mesh = _tree_meshes[tree_index]
	if tree_far:
		tree_mesh = _tree_far_meshes[tree_index % _tree_far_meshes.size()]
	var bush_mesh := _bush_meshes[_hash_key(key, 7007) % _bush_meshes.size()] if not _bush_meshes.is_empty() else null
	var rock_mesh := _rock_meshes[_hash_key(key, 7011) % _rock_meshes.size()] if not _rock_meshes.is_empty() else null

	var tree_transforms: Array[Transform3D] = []
	var tree_custom: Array[Color] = []
	var bush_transforms: Array[Transform3D] = []
	var bush_custom: Array[Color] = []
	var rock_transforms: Array[Transform3D] = []
	var rock_custom: Array[Color] = []

	var cell := tree_cell_size
	var extent := tree_chunk_size * 0.85
	var steps := int(floor(extent / cell))

	for gx in range(-steps, steps + 1):
		for gy in range(-steps, steps + 1):
			var u := (float(gx) + rng.randf_range(-0.42, 0.42)) * cell
			var v := (float(gy) + rng.randf_range(-0.42, 0.42)) * cell
			var dir := _tangent_to_direction(up, tx, ty, u, v)
			var pos: Vector3 = generator.sample_surface_position(dir)
			if _position_chunk(pos, tree_chunk_size) != key:
				continue
			if pos.distance_to(player_pos) < player_clear_radius:
				continue

			var forest := _forest_value(pos)
			var kind := 0
			if forest > tree_forest_threshold and rng.randf() < 0.92:
				kind = 1  # tree
			else:
				var roll := rng.randf()
				if roll < 0.18:
					kind = 2  # bush
				elif roll < 0.22:
					kind = 3  # rock
			if kind == 0:
				continue
			if (kind == 1 or kind == 2) and spawn_clearing_radius > 0.0:
				if pos.distance_squared_to(_spawn_clear_position) < spawn_clearing_radius * spawn_clearing_radius:
					continue

			var normal: Vector3 = generator.sample_surface_normal(dir)
			if kind == 1 and normal.dot(dir) < tree_slope_min_dot:
				continue
			if kind == 3 and normal.dot(dir) < rock_slope_min_dot:
				continue

			var yaw := rng.randf_range(0.0, TAU)
			match kind:
				1:
					var s := rng.randf_range(tree_scale_min, tree_scale_max)
					var basis := _upright_basis(up, yaw).scaled(Vector3.ONE * s)
					tree_transforms.append(Transform3D(basis, pos))
					tree_custom.append(Color(rng.randf(), 0.0, 0.0, rng.randf_range(0.0, TAU)))
				2:
					if bush_mesh == null:
						continue
					var s := rng.randf_range(0.65, 1.15)
					var basis := _upright_basis(up, yaw).scaled(Vector3.ONE * s)
					bush_transforms.append(Transform3D(basis, pos - up * 0.05))
					bush_custom.append(Color(rng.randf(), 0.0, 0.0, rng.randf_range(0.0, TAU)))
				3:
					if rock_mesh == null:
						continue
					var s := rng.randf_range(0.65, 1.25)
					var basis := _upright_basis(normal, yaw).scaled(Vector3.ONE * s)
					rock_transforms.append(Transform3D(basis, pos - normal * 0.15))
					rock_custom.append(Color(rng.randf(), 0.0, 0.0, rng.randf_range(0.0, TAU)))

	if tree_transforms.is_empty() and bush_transforms.is_empty() and rock_transforms.is_empty():
		return null

	var chunk := Node3D.new()
	chunk.name = "TreeChunk_%d_%d_%d" % [key.x, key.y, key.z]
	if not tree_transforms.is_empty():
		chunk.add_child(_make_multimesh(tree_mesh, tree_transforms, tree_custom, TREE_MATERIAL, "Trees", not tree_far))
	if not bush_transforms.is_empty():
		chunk.add_child(_make_multimesh(bush_mesh, bush_transforms, bush_custom, TREE_MATERIAL, "Bushes", true))
	if not rock_transforms.is_empty():
		chunk.add_child(_make_multimesh(rock_mesh, rock_transforms, rock_custom, ROCK_MATERIAL, "Rocks", true))
	return chunk


func _build_grass_chunk(key: Vector3i):
	if _grass_mesh == null:
		return null
	var frame := _chunk_frame(key, grass_chunk_size)
	var up: Vector3 = frame["up"]
	var tx: Vector3 = frame["tx"]
	var ty: Vector3 = frame["ty"]
	var rng := RandomNumberGenerator.new()
	rng.seed = _hash_key(key, 9001)

	var grass_transforms: Array[Transform3D] = []
	var grass_custom: Array[Color] = []
	var flower_transforms: Array[Transform3D] = []
	var flower_custom: Array[Color] = []

	var cell := grass_cell_size
	var extent := grass_chunk_size * 0.85
	var steps := int(floor(extent / cell))
	var center_r: float = generator.sample_surface_radius(up)
	var patch := float(grass_chunk_size) + EARLY_GRASS_MARGIN * 2.0
	var bmin := Vector3(key) * grass_chunk_size - Vector3.ONE * EARLY_GRASS_MARGIN
	var bmax := bmin + Vector3.ONE * patch

	for gx in range(-steps, steps + 1):
		for gy in range(-steps, steps + 1):
			var u := (float(gx) + rng.randf_range(-0.42, 0.42)) * cell
			var v := (float(gy) + rng.randf_range(-0.42, 0.42)) * cell
			var dir := _tangent_to_direction(up, tx, ty, u, v)
			var approx_pos := dir * center_r
			if approx_pos.x < bmin.x or approx_pos.x > bmax.x or approx_pos.y < bmin.y or approx_pos.y > bmax.y or approx_pos.z < bmin.z or approx_pos.z > bmax.z:
				continue

			var pos: Vector3 = generator.sample_surface_position(dir)
			if _position_chunk(pos, grass_chunk_size) != key:
				continue
			if _grass_value(pos) < grass_patch_threshold:
				continue
			if rng.randf() > grass_density:
				continue

			var yaw := rng.randf_range(0.0, TAU)
			var tilt := Basis(Vector3.RIGHT, rng.randf_range(-0.06, 0.06))
			var s := rng.randf_range(grass_scale_min, grass_scale_max)
			var basis := _upright_basis(up, yaw) * tilt
			basis = basis.scaled(Vector3.ONE * s)
			var phase := rng.randf_range(0.0, TAU)
			var brightness := rng.randf_range(0.70, 1.00)
			var warmth := rng.randf_range(0.86, 1.12)
			grass_transforms.append(Transform3D(basis, pos - up * 0.02))
			grass_custom.append(Color(brightness * warmth, brightness, brightness * 0.82, phase))

			if _flower_mesh != null and rng.randf() < flower_chance:
				var fyaw := rng.randf_range(0.0, TAU)
				var fs := rng.randf_range(flower_scale_min, flower_scale_max)
				var fbasis := _upright_basis(up, fyaw) * Basis(Vector3.RIGHT, rng.randf_range(-0.05, 0.05))
				fbasis = fbasis.scaled(Vector3.ONE * fs)
				var tint: Color = FLOWER_TINTS[rng.randi_range(0, FLOWER_TINTS.size() - 1)]
				flower_transforms.append(Transform3D(fbasis, pos - up * 0.02))
				flower_custom.append(Color(tint.r, tint.g, tint.b, rng.randf_range(0.0, TAU)))

	if grass_transforms.is_empty() and flower_transforms.is_empty():
		return null

	var chunk := Node3D.new()
	chunk.name = "GrassChunk_%d_%d_%d" % [key.x, key.y, key.z]
	if not grass_transforms.is_empty():
		chunk.add_child(_make_multimesh(_grass_mesh, grass_transforms, grass_custom, GRASS_MATERIAL, "Grass", false))
	if not flower_transforms.is_empty():
		chunk.add_child(_make_multimesh(_flower_mesh, flower_transforms, flower_custom, FLOWER_MATERIAL, "Flowers", false))
	return chunk


func _make_multimesh(mesh: Mesh, transforms: Array[Transform3D], custom: Array[Color], material: Material, node_name: String, shadows: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_custom_data(i, custom[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi
