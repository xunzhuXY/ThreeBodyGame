extends Node

## 视觉验收用：打开主场景，把玩家放到行星表面，等待地形流出后截图。
## 用法：godot --path . res://tools/visual_capture.tscn
## 可传参数（user args）：--surface-radius=3560 --wait=12 --out=user://shots/visual.png

var _main: Node
var _player: Node3D
var _elapsed := 0.0
var _shot_taken := false
var _wait := 10.0
var _surface_radius := 3550.0
var _pitch := -0.12
var _yaw := 0.0
var _face_sun := false
var _low_sun := false
var _showcase := false
var _no_shadows := false
var _no_ssao := false
var _hide_stars := false
var _no_vegetation := false
var _no_terrain := false
var _far_only := false
var _near_only := false
var _camera_far := 0.0
var _render_scale := 0.0
var _out_path := "user://shots/visual.png"
var _timeout := 45.0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--wait="):
			_wait = float(arg.trim_prefix("--wait="))
		elif arg.begins_with("--surface-radius="):
			_surface_radius = float(arg.trim_prefix("--surface-radius="))
		elif arg.begins_with("--out="):
			_out_path = arg.trim_prefix("--out=")
		elif arg.begins_with("--timeout="):
			_timeout = float(arg.trim_prefix("--timeout="))
		elif arg.begins_with("--pitch="):
			_pitch = float(arg.trim_prefix("--pitch="))
		elif arg.begins_with("--yaw="):
			_yaw = float(arg.trim_prefix("--yaw="))
		elif arg == "--face-sun":
			_face_sun = true
		elif arg == "--low-sun":
			_low_sun = true
		elif arg == "--showcase":
			_showcase = true
		elif arg == "--no-shadows":
			_no_shadows = true
		elif arg == "--no-ssao":
			_no_ssao = true
		elif arg == "--no-stars":
			_hide_stars = true
		elif arg == "--no-vegetation":
			_no_vegetation = true
		elif arg == "--no-terrain":
			_no_terrain = true
		elif arg == "--far-only":
			_far_only = true
		elif arg == "--near-only":
			_near_only = true
		elif arg.begins_with("--far="):
			_camera_far = float(arg.trim_prefix("--far="))
		elif arg.begins_with("--scale="):
			_render_scale = float(arg.trim_prefix("--scale="))

	_main = preload("res://scene/main_scene.tscn").instantiate()
	add_child(_main)

	if _render_scale > 0.0:
		var vp := get_viewport()
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		vp.scaling_3d_scale = _render_scale

	if _hide_stars:
		for path in ["real/Body/A/A", "real/Body/B/B", "real/Body/C/C"]:
			var star_node := _main.get_node_or_null(path) as Node3D
			if star_node != null:
				star_node.visible = false
	if _no_vegetation:
		var veg := _main.get_node_or_null("real/Vegetation")
		if veg != null:
			veg.call_deferred("set_vegetation_enabled", false)
	if _no_terrain:
		var planet := _main.get_node_or_null("real/Body/Planet2") as Node3D
		if planet != null:
			planet.visible = false
		var voxel_terrain := _main.get_node_or_null("real/Body/Planet2/VoxelLodTerrain2") as Node3D
		if voxel_terrain != null:
			voxel_terrain.visible = false
	if _far_only:
		var near_terrain := _main.get_node_or_null("real/Body/Planet2/VoxelLodTerrain2") as Node3D
		if near_terrain != null:
			near_terrain.visible = false
	if _near_only:
		var far_terrain := _main.get_node_or_null("real/Body/Planet2/VoxelLodTerrainFar") as Node3D
		if far_terrain != null:
			far_terrain.visible = false
	if _no_ssao:
		var world_env := _main.get_node_or_null("real/environment/WorldEnvironment") as WorldEnvironment
		if world_env != null and world_env.environment != null:
			world_env.environment.ssao_enabled = false
	if _no_shadows:
		var selector := _main.get_node_or_null("real") as Node
		if selector != null:
			selector.set("single_sun_shadow_caster", false)
		for lname in ["Alight", "Blight", "Clight"]:
			var dl := _main.get_node_or_null("real/environment/" + lname) as DirectionalLight3D
			if dl != null:
				dl.shadow_enabled = false

	if _showcase:
		for path in ["real/Player/resource", "real/Observatory", "CanvasLayer", "real/Player/CharacterBody3D/indicator"]:
			var node := _main.get_node_or_null(path) as Node
			if node is Node3D:
				(node as Node3D).visible = false
			elif node is CanvasLayer:
				(node as CanvasLayer).visible = false
			elif node is CanvasItem:
				(node as CanvasItem).visible = false

	# 保留 real_world 的三颗太阳更新（否则镜头会落到“夜面”）。它每帧会把
	# Player 根节点钉在 3560；验收镜头以这个锚点为基准，只平移/旋转
	# CharacterBody，把镜头放到指定半径上。
	_player = _main.get_node_or_null("real/Player/CharacterBody3D") as Node3D
	if _player != null:
		var up := Vector3(1, 0, 0)
		var forward := Vector3(0, 0, -1).rotated(up, _yaw)

		# 验收镜头：冻结玩家，手动固定在球外并朝地平线看；这样截图不受落点、
		# 初始鼠标输入影响，也不会在碰撞还没流出来时掉进行星内部。
		_player.set_process(false)
		_player.set_physics_process(false)
		_player.position = Vector3(_surface_radius - 3560.0, 0.0, 0.0)
		_player.basis = Basis.looking_at(forward, up)
		var cam := _player.get_node("Camera3D") as Camera3D
		if _camera_far > 0.0:
			cam.far = _camera_far
		cam.rotation = Vector3(_pitch, 0, 0)
		cam.make_current()
		print("[capture] frozen camera -> ", _player.global_position)

		if _low_sun:
			# 把相机搬到一颗太阳的晨昏线附近，让太阳贴近地平线。
			get_tree().create_timer(1.5).timeout.connect(_move_to_terminator)
		elif _face_sun:
			# 恒星位置由 model 层/宇宙积分器填入 DataBridge，稍等片刻再转镜头，
			# 避免在数据还是 0 的时候判断“天上有没有太阳”。
			get_tree().create_timer(1.5).timeout.connect(_aim_at_sun)


func _aim_at_sun() -> void:
	if _player == null:
		return
	var up := _player.global_position.normalized()
	var here := _player.global_position
	var best_dir := Vector3.ZERO
	var best_elevation := -1.0
	var best_score := 99.0
	for path in ["real/Body/A/A", "real/Body/B/B", "real/Body/C/C"]:
		var star := _main.get_node_or_null(path) as Node3D
		if star == null:
			continue
		var d := (star.global_position - here).normalized()
		var elevation := asin(clampf(d.dot(up), -1.0, 1.0))
		print("[capture] star %s elevation=%.1f deg" % [path.get_file(), rad_to_deg(elevation)])
		if elevation <= 0.04 or elevation > 0.9:
			continue
		# 优先选择 15° 左右的太阳：既能把太阳放进画面，又保留足够的地平线。
		var score := absf(elevation - 0.26)
		if score < best_score:
			best_score = score
			best_elevation = elevation
			best_dir = d
	if best_dir == Vector3.ZERO:
		print("[capture] no star above horizon")
		return
	var tangent := best_dir - up * best_dir.dot(up)
	if tangent.length() < 0.001:
		return
	_player.basis = Basis.looking_at(tangent.normalized(), up)
	var cam := _player.get_node("Camera3D") as Camera3D
	cam.rotation = Vector3(clampf(best_elevation - 0.22, -0.14, 0.18), 0, 0)
	print("[capture] face sun elevation=%.1f deg" % rad_to_deg(best_elevation))


func _move_to_terminator() -> void:
	if _player == null:
		return
	var star: Node3D = null
	for path in ["real/Body/A/A", "real/Body/B/B", "real/Body/C/C"]:
		star = _main.get_node_or_null(path) as Node3D
		if star != null:
			break
	if star == null:
		print("[capture] no star for terminator")
		return
	# 让太阳落在本地地平线上方约 12°：u 是本地“上”，forward 指向太阳方位。
	var s := star.global_position.normalized()
	var tangent := s.cross(Vector3.UP)
	if tangent.length() < 0.01:
		tangent = s.cross(Vector3.RIGHT)
	tangent = tangent.normalized()
	var elevation := deg_to_rad(11.0)
	var u := (s * sin(elevation) + tangent * cos(elevation)).normalized()
	var forward := (s - u * s.dot(u)).normalized()
	var radius := 3560.0
	var target_pos := u * radius
	_player.position = target_pos - Vector3(3560.0, 0.0, 0.0)
	_player.basis = Basis.looking_at(forward, u)
	var cam := _player.get_node("Camera3D") as Camera3D
	cam.rotation = Vector3(_pitch, 0, 0)
	print("[capture] terminator star=%s radius=%.0f" % [star.name, radius])


func _process(delta: float) -> void:
	_elapsed += delta
	if _player != null:
		var indicator := _player.get_node_or_null("indicator")
		if indicator != null:
			indicator.visible = false
	if _showcase and _main != null:
		# 某些运行中 HUD 会被重新显示；截图前再压一次，保证验收图不带 UI。
		var ui_node := _main.get_node_or_null("CanvasLayer") as CanvasLayer
		if ui_node != null:
			ui_node.visible = false

	if _shot_taken:
		if _elapsed > _wait + 0.5:
			get_tree().quit()
		return

	if _elapsed >= _wait:
		_shot_taken = true
		print("[capture] fps=", Engine.get_frames_per_second())
		for lname in ["Alight", "Blight", "Clight"]:
			var dl := _main.get_node_or_null("real/environment/" + lname) as DirectionalLight3D
			if dl != null:
				print("[capture] %s visible=%s energy=%.2f shadow=%s" % [lname, dl.visible, dl.light_energy, dl.shadow_enabled])
		var terrain := _main.get_node_or_null("real/Body/Planet2/VoxelLodTerrain2") as VoxelLodTerrain
		if terrain != null and terrain.material is ShaderMaterial:
			var tmat := terrain.material as ShaderMaterial
			print("[capture] terrain material shader=", tmat.shader, " grass_tex=", tmat.get_shader_parameter("grass_albedo"),
				" macro=", tmat.get_shader_parameter("macro_noise"), " base_radius=", tmat.get_shader_parameter("base_radius"))
		var cam := get_viewport().get_camera_3d()
		if terrain != null and cam != null:
			var viewer := _player.get_node_or_null("VoxelViewer") as VoxelViewer if _player != null else null
			var mpos := terrain.voxel_to_mesh_block_position(cam.global_position, 0)
			print("[capture] cam=", cam.global_position, " fwd=", -cam.global_transform.basis.z,
				" viewer=", viewer.global_position if viewer != null else Vector3.ZERO,
				" mesh_blocks=", terrain.debug_get_mesh_block_count(),
				" data_blocks=", terrain.debug_get_data_block_count(),
				" local_mesh=", terrain.debug_get_mesh_block_info(mpos, 0),
				" stats=", terrain.get_statistics())
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_path.get_base_dir()))
		var err := img.save_png(ProjectSettings.globalize_path(_out_path))
		print("[capture] saved ", ProjectSettings.globalize_path(_out_path), " err=", err, " size=", img.get_size())
	elif _elapsed >= _timeout:
		print("[capture] timeout")
		get_tree().quit()
