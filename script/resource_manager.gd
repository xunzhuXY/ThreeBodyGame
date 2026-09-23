extends Node3D
# 资源点撒布：挂在 Player 下面的一个子节点上（get_parent() 就是玩家）
# 2026-09-22 雨汐 v3：
#   v1 教训：在 _ready() 里撒 → 地形碰撞还没生成
#   v2 教训：探路射线打中了玩家自己的 CharacterBody3D（根节点没碰撞体，碰撞体在子节点）
#            → 误判"就绪" → 撤点全空。所以这里把玩家整棵子树都排除，并且失败会重试。
const PICKUP_SCRIPT := preload("res://script/resource_node.gd")

const RESPAWN_SECONDS = 30
const MAX_ALIVE = 8
const INITIAL_COUNT = 8
const DIST_MIN: float = 30.0
const DIST_MAX: float = 120.0
const RETRY_INTERVAL: float = 1.0
const MAX_TRIES: int = 15

#资源点常量
const POINT_RADIUS :float = 3.5
const POINT_HEIGHT :float = POINT_RADIUS * 2.0
const POINT_COLOR = Color(1.0, 0.85, 0.2)
const POINT_EMISSION = Color(1.0, 0.7, 0.1) #自发光
const POINT_EMISSION_ENERGY :float = 2.0      #自发光强度

var points:Array = [] #记录生成位置, 每条：{ node, pos, timer }
var _tries: int = 0
var _timer: float = 0.0
var _done: bool = false

func _process(delta: float) -> void:
	_update_respawns(delta)
	if _done:
		return
	_timer += delta
	if _timer < RETRY_INTERVAL:
		return
	_timer = 0.0
	_tries += 1

	var player: Node3D = get_parent()
	var up : Vector3 = player.global_position.normalized() # 行星在原点，径向就是"上"
	var exclude := _collect_bodies(player)          # ★ 玩家整棵子树都排除
	var space := get_world_3d().direct_space_state

	# 探路：玩家正上方 300 → 正下方 300。必须打到"不是玩家"的东西（也就是地形）
	var probe_to: Vector3 = player.global_position - up * 300.0
	var q := PhysicsRayQueryParameters3D.create(player.global_position + up * 300.0, probe_to, 0xFFFFFFFF, exclude)
	var hit := space.intersect_ray(q)

	if hit.is_empty():
		print("[资源] 第 %d 次：还打不到地面（地形碰撞没就绪）" % _tries)
		if _tries >= MAX_TRIES:
			print("[资源] 放弃了。玩家位置：", player.global_position, "（up=", up, "）")
			_done = true
		return

	print("[资源] 地形射线命中: ", hit.get("collider"))

	# 越试越近：一开始撒远的，连续失败就往玩家脚边收
	var d_min: float = DIST_MIN
	var d_max: float = DIST_MAX
	if _tries > 4:
		d_min = 10.0
		d_max = 50.0
	if _tries > 8:
		d_min = 3.0
		d_max = 20.0

	var placed := _scatter(space, exclude, d_min, d_max)
	print("[资源] 第 %d 次撒了 %d 个（尝试半径 %.0f~%.0f）" % [_tries, placed, d_min, d_max])
	if placed >= INITIAL_COUNT or _tries >= MAX_TRIES:
		_done = true
		
# 收集一棵子树里所有碰撞体（用来把玩家自己排除出射线）
func _collect_bodies(node: Node) -> Array:
	var out: Array = []
	if node is CollisionObject3D:
		out.append(node)
	for c in node.get_children():
		out.append_array(_collect_bodies(c))
	return out


func _scatter(space: PhysicsDirectSpaceState3D,
		exclude: Array, d_min: float, d_max: float) -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var player: Node3D = get_parent()
	var up : Vector3 = player.global_position.normalized() # 行星在原点，径向就是"上"
	var tangent_a: Vector3 = up.cross(Vector3.RIGHT)
	if tangent_a.length() < 0.1:
		tangent_a = up.cross(Vector3.UP)
	tangent_a = tangent_a.normalized()
	var tangent_b: Vector3 = up.cross(tangent_a).normalized()

	var base := player.global_position
	var placed := 0
	var guard := 0
	while placed < INITIAL_COUNT and guard < 400:
		guard += 1
		var angle := rng.randf_range(0.0, TAU)
		var dist := rng.randf_range(d_min, d_max)
		var offset: Vector3 = (tangent_a * cos(angle) + tangent_b * sin(angle)) * dist
		var from: Vector3 = base + offset + up * 400.0
		var to: Vector3 = base + offset - up * 400.0
		var q := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, exclude)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		
		var n := _spawn(hit.position)
		points.append({"node": n, "pos": hit.position, "timer": 0.0})
		
		placed += 1

	return placed

func _spawn(pos:Vector3) -> Node3D:
	var player: Node3D = get_parent()
	var up : Vector3 = player.global_position.normalized() # 行星在原点，径向就是"上"
	var node := Node3D.new()
	node.set_script(PICKUP_SCRIPT)
	add_child(node)
	node.global_position = pos + up * 7.0    # ★ v4：放在地表之上（原来 -8 是全埋进地里，看不见）

	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = POINT_RADIUS
	sphere.height = POINT_HEIGHT
	mi.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = POINT_COLOR
	mat.emission_enabled = true
	mat.emission = POINT_EMISSION
	mat.emission_energy_multiplier = POINT_EMISSION_ENERGY
	mi.material_override = mat
	node.add_child(mi)
	node.taken.connect(_on_taken)                                   # 连信号
	return node   

func _on_taken(node: Node3D) -> void:
	for rec in points:
		if rec["node"] == node:
			print("[资源] 被拿走了，它在 ",rec["pos"])
			rec["node"] = null
			rec["timer"] = RESPAWN_SECONDS
			return
	print("[资源] 警告：被拿走的点不在表里")

#生成计时
func _update_respawns(delta:float) -> void:
	for rec in points:
		if rec["node"] != null:
			continue
		rec["timer"] -= delta
		if rec["timer"] <= 0.0:
			rec["node"] = _spawn(rec["pos"])
			rec["timer"] = 0.0
			print("[资源] 原地重生了一个")
