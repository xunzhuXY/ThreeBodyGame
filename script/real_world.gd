extends Node3D

# ---- 视觉层的两个关键比例（★ 2026-09-22 重构：从魔法数字提成常量）----
const VISUAL_SCALE: float = 300.0          # 视觉距离 = 物理距离 × 这个（改它要同步改恒星实例 Scale）
const PLAYER_ORBIT_RADIUS: float = 3560.0  # 玩家站的位置（离行星中心多远）
const SUN_SHADOW_LIGHTS := {
	"A": "environment/Alight",
	"B": "environment/Blight",
	"C": "environment/Clight",
}
@export var single_sun_shadow_caster: bool = true  # 三颗太阳里只让最强的那颗投阴影，省 2/3 阴影开销

@onready var stars = {
	"A": $Body/A/A,
	"B": $Body/B/B,
	"C": $Body/C/C,
	"planet": $Body/Planet2
}
@onready var player = $Player

var visual_checked := false
var _shadow_update_timer := 0.0
var _sky_material: ShaderMaterial
var _sky_last_up := Vector3.ZERO
var _sky_update_timer := 0.0

func _ready() -> void:
	# 行星天空 shader 的“本地向上”由脚本提供，避免让 Sky 走 REALTIME 重算。
	var world_env := get_node_or_null("environment/WorldEnvironment") as WorldEnvironment
	if world_env != null and world_env.environment != null and world_env.environment.sky != null:
		_sky_material = world_env.environment.sky.sky_material as ShaderMaterial

func _process(delta):
	player.global_position = Vector3(PLAYER_ORBIT_RADIUS, 0, 0)
	var posP = DataBridge.star_positions.get("planet")
	stars["planet"].global_position = Vector3.ZERO
	
	for name in ["A", "B", "C"]:
			var sim_pos = DataBridge.star_positions.get(name)
			if sim_pos == null:
				continue
			var offset = sim_pos - posP
			stars[name].global_position = offset * VISUAL_SCALE

	# 阴影投影太阳每 0.35s 选一次即可；每帧改 shadow_enabled 反而可能触发阴影贴图重建。
	_shadow_update_timer -= delta
	if _shadow_update_timer <= 0.0:
		_shadow_update_timer = 0.35
		_update_sun_shadows()

	_sky_update_timer -= delta
	if _sky_update_timer <= 0.0:
		_sky_update_timer = 0.2
		_update_sky_local_up()

	# 2026-09-22 视觉自检：启动打一次"视觉半径"，确认比例还对得上
	#   （恒星实测半径应该 ≈ 物理 30 × VISUAL_SCALE = 9000~10500）
	if not visual_checked:
		visual_checked = true
		for nm in ["A", "B", "C"]:
			var inst = stars[nm]
			var r: float = 0.0
			if inst is MeshInstance3D and inst.mesh is SphereMesh:
				r = inst.mesh.radius * inst.scale.x
			print("[视觉] %s 世界半径 = %.0f ｜ 离行星 %.0f" % [nm, r, inst.global_position.length()])
		print("[视觉] 行星球体素半径 = 3500（该是恒星的 1/3）")


func _update_sky_local_up() -> void:
	if _sky_material == null:
		return
	var body := get_tree().get_first_node_in_group("Player") as Node3D
	if body == null:
		return
	var pos := body.global_position
	if pos.length_squared() < 1.0:
		return
	var up := pos.normalized()
	# 只在行星上的方向明显改变时更新天空；站着不动/小步移动不重算。
	if up.distance_squared_to(_sky_last_up) < 0.000004:
		return
	_sky_last_up = up
	_sky_material.set_shader_parameter("local_up", up)


func _update_sun_shadows() -> void:
	if not single_sun_shadow_caster:
		return
	var up: Vector3 = player.global_position.normalized()
	var player_pos: Vector3 = player.global_position
	var best_light: DirectionalLight3D = null
	var best_score := -1.0
	var lights: Array[DirectionalLight3D] = []
	for star_name in SUN_SHADOW_LIGHTS:
		var light := get_node_or_null(SUN_SHADOW_LIGHTS[star_name]) as DirectionalLight3D
		if light == null:
			continue
		lights.append(light)
		var star: Node3D = stars[star_name]
		var sun_dir: Vector3 = (star.global_position - player_pos).normalized()
		var exposure := sun_dir.dot(up)
		if exposure <= 0.0:
			continue
		# 贡献按 能量 × 高度角 粗估；只让最亮的那颗太阳投阴影。
		var score := light.light_energy * exposure
		if score > best_score:
			best_score = score
			best_light = light
	for light in lights:
		var should_cast: bool = light == best_light
		if light.shadow_enabled != should_cast:
			light.shadow_enabled = should_cast
