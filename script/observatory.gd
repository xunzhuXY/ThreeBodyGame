extends Node3D
# 观测站（雨汐 2026-09-22 · v4）
#
# 它做的事：站在旁边时，**预报未来 30 分钟的纪元走向**。
#   "预计 12 分 30 秒后进入长夜"
#
# 用法：往 real_world.tscn 里放一个 Node3D，挂上这个脚本即可（模型自己造，落点自己找）。
#
# ---- 踩过的坑（时序 + 性能，都值得记一辈子）----
#   v2 ① `_ready` 阶段玩家还在场景老位置(107.9)，而 real_world.gd 是在 _process
#        里把人钉到 (3560,0,0) 的 → 落点算到 3.5 公里外。
#        解：先 await 几帧。
#     ② 地表碰撞要几秒才生成 → 第一次射线必然落空。
#        解：每秒重试，最多 20 次。
#   v3 ③ **主线程卡死**：重算条件写成 "`_timer >= 5 秒` or `forecast.is_empty()`"，
#        而没有纪元变化时 forecast 永远是空的 → **每帧重算 11 万步** → 冻结。
#        解：加 `_computed_once` 标记；并且把长计算**分帧**做（每帧 4000 步预算）。

const NEAR_DISTANCE: float = 45.0             # 玩家离多近才算"在读表"
const REFRESH_INTERVAL: float = 10.0          # 每几秒重算一次预报
const FORECAST_REAL_SECONDS: float = 120.0    # 预报未来多少现实秒（2 分钟 —— 观测站不是预言机）
const SAMPLE_STEPS: int = 250                 # 每 250 步采一次（≈4 现实秒）
const REF_DIST: float = 140.0                 # 必须和 era.gd 一致
const STEPS_PER_FRAME: int = 4000             # ★ 分帧预算：别把主线程堵死

@export var auto_place: bool = true
const PLACE_DISTANCE: float = 60.0

var forecast: Array = []                      # 纪元变化的时刻表
var _timer: float = 0.0
var _player: Node3D = null
var _near: bool = false          # 玩家是否在观测范围内

# 分帧推演的临时状态
var _fs_running: bool = false
var _fs_bodies: Array = []
var _fs_t: float = 0.0
var _fs_max: float = 0.0
var _fs_last_era: String = ""
var _fs_out: Array = []
var _computed_once: bool = false


func _ready() -> void:
	_register_interact()
	_build_mesh()
	if auto_place:
		_place_routine.call_deferred()


# F 键：注册成动作（免得去项目设置里加）
func _register_interact() -> void:
	if InputMap.has_action("interact"):
		return
	InputMap.add_action("interact")
	var k := InputEventKey.new()
	k.physical_keycode = KEY_F
	InputMap.action_add_event("interact", k)


# ★ 2026-09-22 改：不再"靠近就自动算"，改成**按 F 观测一次**
#   理由（他提的）：自动算就是无谓的周期性开销，而且"观测站不是预言机"。
func _unhandled_input(event: InputEvent) -> void:
	if not _near or _fs_running:
		return
	if event.is_action_pressed("interact"):
		_start_forecast()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("Player") as Node3D
		if _player == null:
			return

	_near = global_position.distance_to(_player.global_position) <= NEAR_DISTANCE
	if not _near:
		globals.observatory_line = ""
		return

	if _fs_running:
		_advance_forecast()
		globals.observatory_line = "观测站：正在推演…"
		return

	globals.observatory_line = _line_text()


func _line_text() -> String:
	# 补一条"永远有内容"的读数：洛希极限余量（离最近恒星还有多少安全距离）
	var extra := ""
	var era = get_node_or_null("/root/Era")
	if era != null and era.nearest_dist > 0.0:
		var margin: float = era.nearest_dist - OrbitMath.RADIUS_STAR - OrbitMath.RADIUS_PLANET
		extra = " ｜ 洛希极限余量 %.0f" % margin

	if not _computed_once:
		return "观测站：按 F 观测（未来 %d 秒）%s" % [int(FORECAST_REAL_SECONDS), extra]
	if forecast.is_empty():
		return "观测站：未来 %d 秒内无变化%s" % [int(FORECAST_REAL_SECONDS), extra]
	var f: Dictionary = forecast[0]
	return "观测站：%d 分 %02d 秒后 → %s%s" % [
		int(f["t_real"]) / 60, int(f["t_real"]) % 60, f["era"], extra]


# ---------------- 预报（分帧推进）----------------
func _start_forecast() -> void:
	var bodies: Array = universe.snapshot()
	if bodies.is_empty():
		return
	_fs_bodies = bodies.duplicate(true)        # ★ 深拷贝：推演绝不能动到真实状态
	_fs_t = 0.0
	_fs_max = FORECAST_REAL_SECONDS * universe.time_scale
	_fs_last_era = _era_of(_intensity(_fs_bodies))
	_fs_out = []
	_fs_running = true


func _advance_forecast() -> void:
	var budget: int = STEPS_PER_FRAME
	while budget > 0 and _fs_t < _fs_max:
		var chunk: int = mini(budget, SAMPLE_STEPS)
		for k in chunk:
			OrbitMath.step(_fs_bodies, OrbitMath.STEP)
			_fs_t += OrbitMath.STEP
		budget -= chunk
		var i := _intensity(_fs_bodies)
		var e := _era_of(i)
		if e != _fs_last_era:
			_fs_last_era = e
			_fs_out.append({"t_real": _fs_t / universe.time_scale, "era": e, "intensity": i})

	if _fs_t >= _fs_max:
		_fs_running = false
		forecast = _fs_out
		_computed_once = true
		print("[观测站] 预报完成（未来 %.0f 分钟）：%s" % [
			FORECAST_REAL_SECONDS / 60.0, "无变化" if _fs_out.is_empty() else str(_fs_out)])


func _intensity(bodies: Array) -> float:
	var p := Vector3.ZERO
	var stars: Array = []
	for b in bodies:
		if b["name"] == "planet":
			p = b["pos"]
		else:
			stars.append(b["pos"])
	var s := 0.0
	for sp in stars:
		var d: float = maxf(sp.distance_to(p), 1.0)
		s += (REF_DIST * REF_DIST) / (d * d)
	return s


# 判定口径与 era.gd 一致（阈值从 Era 自动加载里读，绝不复制一份数字）
func _era_of(i: float) -> String:
	var era = get_node_or_null("/root/Era")
	if era == null:
		return "恒纪元"
	if i < era.TH_NIGHT:
		return "长夜"
	if i > era.TH_SCORCH:
		return "烈日"
	return "恒纪元"


# ---------------- 落点 ----------------
func _place_routine() -> void:
	for i in 5:
		await get_tree().process_frame
	for attempt in 20:
		if _place_once():
			return
		await get_tree().create_timer(1.0).timeout
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	if p != null:
		global_position = p.global_position + _tangent_of(p) * PLACE_DISTANCE
		_make_upright()
		print("[观测站] 20 次没找到地面，退到玩家旁边：", global_position.round())


func _place_once() -> bool:
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	if p == null:
		return false
	var up: Vector3 = p.global_position.normalized()
	var t: Vector3 = _tangent_of(p)
	var from: Vector3 = p.global_position + t * PLACE_DISTANCE + up * 300.0
	var to: Vector3 = from - up * 600.0
	var hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, [p]))   # ← ① 排除玩家
	if hit.is_empty():
		print("[观测站]：射线打不到地面")                   # ← ② 失败也说话
		return false
	global_position = hit.position
	_make_upright()
	print("[观测站] 建在 ", global_position.round(), "（离玩家 %.0f）"
		% global_position.distance_to(p.global_position))
	return true


func _tangent_of(p: Node3D) -> Vector3:
	var up: Vector3 = p.global_position.normalized()
	var t: Vector3 = up.cross(Vector3.UP)
	if t.length() < 0.1:
		t = up.cross(Vector3.RIGHT)
	if t.length() < 0.1:
		t = Vector3.RIGHT
	return t.normalized()


# 让塔"站直"：节点的 +Y 对准星球外侧
func _make_upright() -> void:
	var upright: Vector3 = global_position.normalized()
	var right: Vector3 = upright.cross(Vector3.UP)
	if right.length() < 0.1:
		right = upright.cross(Vector3.RIGHT)
	right = right.normalized()
	var fwd: Vector3 = right.cross(upright).normalized()
	global_transform.basis = Basis(right, upright, fwd)
	scale = Vector3.ONE


# ---------------- 简易的塔 ----------------
func _build_mesh() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.85, 0.95)
	mat.emission_enabled = true
	mat.emission = Color(0.35, 0.6, 1.0)
	mat.emission_energy_multiplier = 1.5

	var tower := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 3.0
	cyl.bottom_radius = 6.0
	cyl.height = 30.0
	tower.mesh = cyl
	tower.material_override = mat
	tower.position = Vector3(0, 15.0, 0)
	add_child(tower)

	var dish := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 6.0
	sph.height = 12.0
	dish.mesh = sph
	dish.material_override = mat
	dish.position = Vector3(0, 33.0, 0)
	add_child(dish)
