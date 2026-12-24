extends Node3D

# 轨道/高空星球 LOD 原型。
#
# 近景体素地形在 0.5m 分辨率下只能以 512m 左右的视野显示；飞船飞到大气
# 顶附近时，继续加载全球体素既不现实，也会看到一块块局部地形。这里在相机
# 高度超过阈值时，切换到一张由同一套 SDF 生成的低面数全球网格，并隐藏局部
# 体素地形/植被；回到低空时再切回。
#
# 这张 globe 没有微体素细节，只是轨道视角的 LOD；真正飞行玩法仍需要把飞船
# 控制、轨道/再入状态和 LOD 切换做成正式系统。

@export var terrain_path: NodePath = ^"../Body/Planet2/VoxelLodTerrain2"
@export var far_terrain_path: NodePath = ^"../Body/Planet2/VoxelLodTerrainFar"
@export var vegetation_path: NodePath = ^"../Vegetation"
# 最高切换高度。实际切换还会受当前地形视距限制：
# effective = min(switch_altitude, 行星半径 + 当前世界视距)。
# 这样像 micro 档（视距 128m）不会出现“近景地形已看不见、globe 还没切”
# 的中空高度带；quality 档仍会在 4050m 附近切换。
@export var switch_altitude := 4050.0
@export var longitude_segments := 256
@export var latitude_segments := 128
@export var debug_log := true

var _terrain: VoxelLodTerrain
var _far_terrain: VoxelLodTerrain
var _generator
var _vegetation: Node3D
var _globe: MeshInstance3D
var _built := false
var _orbital := false
var _build_ms := 0


func _ready() -> void:
	_globe = MeshInstance3D.new()
	_globe.name = "OrbitalGlobe"
	_globe.visible = false
	_globe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_globe)


func _process(_delta: float) -> void:
	if _terrain == null:
		_terrain = get_node_or_null(terrain_path) as VoxelLodTerrain
		if _terrain == null:
			return
		_generator = _terrain.get_generator()
		if _generator == null:
			return
		_vegetation = get_node_or_null(vegetation_path) as Node3D
		_far_terrain = get_node_or_null(far_terrain_path) as VoxelLodTerrain

	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var alt := cam.global_position.length()
	var threshold := _effective_switch_altitude()
	var orbital := alt > threshold
	if orbital == _orbital:
		return

	_orbital = orbital
	if orbital and not _built:
		_build_globe()
	if _globe != null:
		_globe.visible = orbital
	if _terrain != null:
		_terrain.visible = not orbital
	if _far_terrain != null:
		_far_terrain.visible = not orbital
	if _vegetation != null:
		_vegetation.visible = not orbital
	if debug_log:
		print("[orbital] altitude=%.0f threshold=%.0f orbital=%s built=%s build_ms=%d" % [alt, threshold, orbital, _built, _build_ms])


func _effective_switch_altitude() -> float:
	var threshold := switch_altitude
	if _terrain == null or _generator == null:
		return threshold
	var surface_radius := 3500.0
	if _generator.get("radius") != null:
		surface_radius = float(_generator.get("radius"))
	var world_view := absf(_terrain.scale.x) * float(_terrain.view_distance)
	return minf(threshold, surface_radius + world_view)


func _build_globe() -> void:
	if _generator == null or _terrain == null:
		return
	var t0 := Time.get_ticks_msec()
	var lon_count := maxi(16, longitude_segments)
	var lat_count := maxi(8, latitude_segments)
	var row_count := lat_count + 1
	var verts := PackedVector3Array()
	var dims := PackedVector3Array()
	verts.resize(row_count * lon_count)
	dims.resize(row_count * lon_count)

	for j in range(row_count):
		var lat := -PI * 0.5 + PI * float(j) / float(lat_count)
		var clat := cos(lat)
		var slat := sin(lat)
		for i in range(lon_count):
			var lon := TAU * float(i) / float(lon_count)
			var dir := Vector3(clat * cos(lon), slat, clat * sin(lon)).normalized()
			var r: float = _generator.sample_surface_radius(dir)
			var idx := j * lon_count + i
			dims[idx] = dir
			verts[idx] = dir * r

	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for j in range(row_count):
		for i in range(lon_count):
			var idx := j * lon_count + i
			if j == 0 or j == lat_count:
				normals[idx] = dims[idx]
				continue
			var i_prev := (i - 1 + lon_count) % lon_count
			var i_next := (i + 1) % lon_count
			var t_lon := verts[j * lon_count + i_next] - verts[j * lon_count + i_prev]
			var t_lat := verts[(j + 1) * lon_count + i] - verts[(j - 1) * lon_count + i]
			var n := t_lon.cross(t_lat)
			if n.length_squared() < 1.0e-12:
				n = dims[idx]
			elif n.dot(verts[idx]) < 0.0:
				n = -n
			normals[idx] = n.normalized()

	# Array 是引用类型，便于辅助函数追加；最后再转成 PackedInt32Array。
	var indices: Array[int] = []
	for j in range(lat_count):
		for i in range(lon_count):
			var i1 := (i + 1) % lon_count
			var a := j * lon_count + i
			var b := j * lon_count + i1
			var c := (j + 1) * lon_count + i
			var d := (j + 1) * lon_count + i1
			_append_triangle(indices, verts, a, b, c)
			_append_triangle(indices, verts, b, d, c)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(indices)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := load("res://scene/planet/orbital_planet.tres") as Material
	if mat != null:
		mesh.surface_set_material(0, mat)
	_globe.mesh = mesh
	_built = true
	_build_ms = Time.get_ticks_msec() - t0
	if debug_log:
		print("[orbital] globe built verts=%d tris=%d ms=%d" % [verts.size(), indices.size() / 3, _build_ms])


func _append_triangle(indices: Array, verts: PackedVector3Array, a: int, b: int, c: int) -> void:
	var n := (verts[b] - verts[a]).cross(verts[c] - verts[a])
	if n.length_squared() < 1.0e-14:
		return
	if n.dot(verts[a]) < 0.0:
		indices.append(a)
		indices.append(c)
		indices.append(b)
	else:
		indices.append(a)
		indices.append(b)
		indices.append(c)
