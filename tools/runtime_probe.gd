extends Node

## 运行期性能探针：加载真实主场景，不冻结玩家，每秒打印地形/碰撞/FPS。
## 用法：godot --path . res://tools/runtime_probe.tscn -- --seconds=26

var _main: Node
var _player: CharacterBody3D
var _terrain: VoxelLodTerrain
var _far_terrain: VoxelLodTerrain
var _t := 0.0
var _next := 0.0
var _seconds := 26.0
var _space: PhysicsDirectSpaceState3D
var _no_shadows := false
var _no_terrain := false
var _no_post := false
var _no_ssao := false
var _no_glow := false
var _no_fog := false
var _no_adjust := false
var _linear_tone := false
var _freeze_player_at := -1.0
var _player_frozen := false
var _hide_showcase := false
var _auto_move := false
var _auto_move_started := false
var _auto_move_pressed := false
var _no_vegetation := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg == "--no-shadows":
			_no_shadows = true
		elif arg == "--no-terrain":
			_no_terrain = true
		elif arg == "--no-post":
			_no_post = true
		elif arg == "--no-ssao":
			_no_ssao = true
		elif arg == "--no-glow":
			_no_glow = true
		elif arg == "--no-fog":
			_no_fog = true
		elif arg == "--no-adjust":
			_no_adjust = true
		elif arg == "--linear-tone":
			_linear_tone = true
		elif arg.begins_with("--freeze-player-at="):
			_freeze_player_at = float(arg.trim_prefix("--freeze-player-at="))
		elif arg == "--hide-showcase":
			_hide_showcase = true
		elif arg == "--auto-move":
			_auto_move = true
		elif arg == "--no-vegetation":
			_no_vegetation = true
	_main = preload("res://scene/main_scene.tscn").instantiate()
	add_child(_main)
	_player = _main.get_node("real/Player/CharacterBody3D") as CharacterBody3D
	_terrain = _main.get_node("real/Body/Planet2/VoxelLodTerrain2") as VoxelLodTerrain
	_far_terrain = _main.get_node_or_null("real/Body/Planet2/VoxelLodTerrainFar") as VoxelLodTerrain
	_space = get_viewport().get_world_3d().direct_space_state
	if _no_vegetation:
		var veg := _main.get_node_or_null("real/Vegetation")
		if veg != null and veg.has_method("set_vegetation_enabled"):
			veg.set_vegetation_enabled(false)
			print("[runtime] vegetation disabled")
	if _hide_showcase:
		for path in ["real/Player/resource", "real/Observatory", "CanvasLayer", "real/Player/CharacterBody3D/indicator"]:
			var node := _main.get_node_or_null(path) as Node
			if node is Node3D:
				(node as Node3D).visible = false
			elif node is CanvasLayer:
				(node as CanvasLayer).visible = false
			elif node is CanvasItem:
				(node as CanvasItem).visible = false
	if _no_shadows:
		for path in ["real/environment/Alight", "real/environment/Blight", "real/environment/Clight"]:
			var lamp := _main.get_node_or_null(path) as DirectionalLight3D
			if lamp != null:
				lamp.shadow_enabled = false
	if _no_terrain:
		_terrain.visible = false
	var we := _main.get_node_or_null("real/environment/WorldEnvironment") as WorldEnvironment
	if we != null and we.environment != null:
		if _no_post or _no_ssao:
			we.environment.ssao_enabled = false
		if _no_post or _no_glow:
			we.environment.glow_enabled = false
		if _no_post or _no_fog:
			we.environment.fog_enabled = false
		if _no_post or _no_adjust:
			we.environment.adjustment_enabled = false
		if _linear_tone:
			we.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	print("[runtime] player=", _player.global_position, " start")


func _process(delta: float) -> void:
	_t += delta
	if _auto_move and not _auto_move_started and _t >= 3.0:
		Input.action_press("move_forward")
		_auto_move_started = true
		_auto_move_pressed = true
		print("[runtime] auto-move forward pressed")
	if _auto_move_pressed and _t >= _seconds - 0.5:
		Input.action_release("move_forward")
		_auto_move_pressed = false
		print("[runtime] auto-move forward released")
	if _freeze_player_at > 0.0 and not _player_frozen and _t >= _freeze_player_at:
		_player_frozen = true
		_player.set_process(false)
		_player.set_physics_process(false)
		print("[runtime] player script frozen")
	if _t >= _next:
		_next = _t + 1.0
		var hit := {}
		if _space != null:
			var down := -_player.global_position.normalized()
			var q := PhysicsRayQueryParameters3D.create(_player.global_position, _player.global_position + down * 600.0)
			q.exclude = [_player]
			hit = _space.intersect_ray(q)
		var mesh_blocks := _terrain.debug_get_mesh_block_count() if _terrain != null else -1
		var data_blocks := _terrain.debug_get_data_block_count() if _terrain != null else -1
		var far_mesh := _far_terrain.debug_get_mesh_block_count() if _far_terrain != null else -1
		var far_data := _far_terrain.debug_get_data_block_count() if _far_terrain != null else -1
		var stats := _terrain.get_statistics() if _terrain != null else {}
		var cam := _player.get_node_or_null("Camera3D") as Camera3D
		print("[runtime] t=%.1f fps=%.1f pitch=%.2f draw_calls=%d process_ms=%.2f physics_ms=%.2f mesh=%d data=%d far_mesh=%d far_data=%d blocked=%s player=%s on_floor=%s ground_hit=%s focused=%s" % [
			_t, Engine.get_frames_per_second(), cam.rotation.x if cam != null else 0.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			mesh_blocks, data_blocks, far_mesh, far_data, stats.get("blocked_lods", "?"),
			_player.global_position, _player.is_on_floor(), not hit.is_empty(), DisplayServer.window_is_focused()
		])
	if _t >= _seconds:
		if _auto_move_pressed:
			Input.action_release("move_forward")
			_auto_move_pressed = false
		print("[runtime] done")
		get_tree().quit()


func _exit_tree() -> void:
	if _auto_move_pressed:
		Input.action_release("move_forward")
		_auto_move_pressed = false
