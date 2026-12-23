extends Node

# 可操作的飞行测试工具（不是正式游戏玩法）。
#
# 用法：
#   godot --path . res://tools/flight_probe.tscn
#   godot --path . res://tools/flight_probe.tscn -- --auto-flight
#
# 操作：鼠标看，WASD 平移，Space 沿行星径向上升，Ctrl 下降，Shift 加速，
# Esc 退出。相机从出生点附近起飞，越过 4050m 时进入轨道星球 LOD，越过
# 4200m 大气顶后进入星空；这是验证球壳大气和轨道 LOD 的开发入口。
# 未来的“科技解锁飞行”应复用这套高度/大气/LOD 逻辑，而不是把它写死在测试工具里。

@export var fly_speed := 40.0
@export var fast_multiplier := 4.0
@export var mouse_sensitivity := 0.0015
@export var viewer_distance: int = 512

var _main: Node
var _camera: Camera3D
var _viewer: VoxelViewer
var _terrain: VoxelLodTerrain
var _generator
var _auto := false
var _auto_shot := ""
var _elapsed := 0.0
var _print_timer := 0.0
var _auto_done := false
var _orbital_cutoff := 4050.0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--auto-flight":
			_auto = true
		elif arg.begins_with("--auto-shot="):
			_auto_shot = arg.trim_prefix("--auto-shot=")

	_main = (load("res://scene/main_scene.tscn") as PackedScene).instantiate()
	add_child(_main)
	await get_tree().process_frame

	var ui := _main.get_node_or_null("CanvasLayer") as CanvasLayer
	if ui != null:
		ui.visible = false
	var real := _main.get_node_or_null("real")
	if real == null:
		push_error("[flight] no real world")
		return

	# 关掉玩家自己的控制和视角，把 Terrain viewer 交给飞行相机。
	var player := real.get_node_or_null("Player") as Node3D
	var player_body := real.get_node_or_null("Player/CharacterBody3D") as Node3D
	if player_body != null:
		player_body.set_process(false)
		player_body.set_physics_process(false)
	if player != null:
		player.visible = false
	var old_viewer := real.get_node_or_null("Player/CharacterBody3D/VoxelViewer") as VoxelViewer
	if old_viewer != null:
		old_viewer.queue_free()
	var switcher := real.get_node_or_null("cameraswitch") as Node
	if switcher != null:
		switcher.set_process_input(false)

	_terrain = real.get_node_or_null("Body/Planet2/VoxelLodTerrain2") as VoxelLodTerrain
	if _terrain == null:
		push_error("[flight] no voxel terrain")
		return
	_generator = _terrain.get_generator()
	if _generator == null:
		push_error("[flight] no generator")
		return
	# 与 orbital_planet.gd 使用同一个公式：不要让本地地形视距短于
	# 到 globe 的切换高度，否则中间会出现“看不到地面也没 globe”的高度带。
	var surface_radius := 3500.0
	if _generator.get("radius") != null:
		surface_radius = float(_generator.get("radius"))
	_orbital_cutoff = minf(4050.0, surface_radius + absf(_terrain.scale.x) * float(_terrain.view_distance))

	_camera = Camera3D.new()
	_camera.name = "FlightCamera"
	_camera.fov = 70.0
	_camera.near = 0.05
	_camera.far = 200000.0
	add_child(_camera)
	_viewer = VoxelViewer.new()
	_viewer.view_distance = viewer_distance
	_viewer.requires_visuals = true
	_viewer.requires_collisions = false
	_camera.add_child(_viewer)

	# 出生点附近起飞，沿 +X 径向向外；初始朝球面切向看。
	var up := Vector3.RIGHT
	var r: float = _generator.sample_surface_radius(up) + 3.0
	_camera.global_position = up * r
	_camera.look_at(_camera.global_position + Vector3.FORWARD, up)
	_camera.make_current()
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	print("[flight] ready at radius=%.1f; WASD move, Space up, Ctrl down, Shift boost, Esc quit" % r)
	if _auto:
		print("[flight] auto mode")


func _input(event: InputEvent) -> void:
	if _camera == null:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		get_tree().quit()
		return
	if not _auto and event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		_camera.rotate_object_local(Vector3.UP, -event.relative.x * mouse_sensitivity)
		_camera.rotate_object_local(Vector3.RIGHT, -event.relative.y * mouse_sensitivity)


func _process(delta: float) -> void:
	if _camera == null:
		return
	_elapsed += delta
	var radial := _camera.global_position.normalized()
	var alt := _camera.global_position.length()

	if _auto:
		_camera.global_position += radial * fly_speed * fast_multiplier * delta
		# 自动模式稍微朝球面切向/下方看，方便同时看到大气边缘和星球。
		var tangent := radial.cross(Vector3.UP)
		if tangent.length() < 0.01:
			tangent = radial.cross(Vector3.RIGHT)
		tangent = tangent.normalized()
		var look_dir := (tangent - radial * 0.8).normalized()
		_camera.look_at(_camera.global_position + look_dir * 100.0, radial)
	else:
		var dir := Vector3.ZERO
		var forward := -_camera.global_transform.basis.z
		var right := _camera.global_transform.basis.x
		if Input.is_key_pressed(KEY_W):
			dir += forward
		if Input.is_key_pressed(KEY_S):
			dir -= forward
		if Input.is_key_pressed(KEY_D):
			dir += right
		if Input.is_key_pressed(KEY_A):
			dir -= right
		if Input.is_key_pressed(KEY_SPACE):
			dir += radial
		if Input.is_key_pressed(KEY_CTRL):
			dir -= radial
		var speed := fly_speed * (fast_multiplier if Input.is_key_pressed(KEY_SHIFT) else 1.0)
		if dir.length_squared() > 0.0001:
			_camera.global_position += dir.normalized() * speed * delta

	# 轨道 LOD 由 orbital_planet.gd 切换；超过当前档位的有效切换高度后
	# 不再请求近景地形块。
	alt = _camera.global_position.length()
	if _viewer != null:
		_viewer.view_distance = 0 if alt > _orbital_cutoff else viewer_distance

	_print_timer -= delta
	if _print_timer <= 0.0:
		_print_timer = 1.0
		print("[flight] t=%.1f altitude=%.0f fps=%.0f" % [_elapsed, alt, Engine.get_frames_per_second()])

	if _auto and not _auto_done and alt >= 4350.0:
		_auto_done = true
		if _auto_shot != "":
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var err := img.save_png(ProjectSettings.globalize_path(_auto_shot))
			print("[flight] auto shot ", _auto_shot, " err=", err)
		await get_tree().create_timer(0.5).timeout
		get_tree().quit()
