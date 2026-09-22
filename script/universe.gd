extends Node

# ============================================================================
# 统一积分器（autoload，名字 universe）—— 2026-09-21 雨汐写
# ============================================================================
# 为什么要有它：
#   原来 real_world 的 body.gd 和 prediction_model 的 prediction_body.gd
#   各自在自己的 _physics_process 里"轮流动"：A 走完 N 步，B 才开始走，
#   而 B 读到的是 A 的**最终**位置。倍速越高，"轮次错位"越大；
#   两份脚本又是各算各的 —— 所以"预测的寿命"和"实跑的寿命"对不上。
#
# 这个脚本干的事：
#   1. 一个地方、固定步长、所有天体**同时**更新（kick-drift-kick）；
#   2. 步长与帧率/倍速完全解耦（累加器，余数留到下一帧）；
#   3. 每步之后调用各天体自己的 check_end()，死亡/重开逻辑保持原样。
#
# 开关：enabled = false 就退回到原来"每个天体积分自己"的行为（方便对比）。
# ============================================================================

const STEP: float = 0.001          # 固定步长（物理时间单位，不是秒）
const MAX_STEPS: int = 64          # 一帧最多走多少步（防倍速太高把主线程卡死）

var enabled: bool = true
var time_scale: float = 0.0625     # 模拟节奏（0.0625 = 模拟比现实慢 16 倍；做实验时临时改 1.0）
var accumulator: float = 0.0
var sim_time: float = 0.0
var report_interval: float = 5.0   # 每多少模拟时间打印一次
var next_report: float = 5.0
var group_name: String = "UniverseSim"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _physics_process(delta: float) -> void:
	if not enabled:
		return
	var bodies := get_tree().get_nodes_in_group(group_name)
	if bodies.is_empty() or globals.dead:
		return

	accumulator += delta * time_scale
	var steps := 0
	while accumulator >= STEP and steps < MAX_STEPS:
		_step(bodies, STEP)
		accumulator -= STEP
		steps += 1
	if steps > 0:
		for b in bodies:
			if b.has_method("check_end"):
				b.check_end()
	if steps >= MAX_STEPS:
		accumulator = 0.0          # 追不上就丢掉，别越积越多

	_refresh_bridge(bodies)

	if sim_time >= next_report:
		for b in bodies:
			print("[统一] %-7s t=%7.1f | 速度 %9.3f | 位置 %s" % [
				b.name, sim_time, b.velocity.length(), str(b.global_position.round())])
		next_report += report_interval


# ---- 一步 kick-drift-kick ----
func _step(bodies: Array, dt: float) -> void:
	# ① 半踢：v += a(x) · dt/2
	for b in bodies:
		b.velocity += _acceleration(b, bodies) * (dt * 0.5)
	# ② 漂移：x += v · dt
	for b in bodies:
		b.global_position += b.velocity * dt
	# ③ 再半踢：v += a(x') · dt/2
	for b in bodies:
		b.velocity += _acceleration(b, bodies) * (dt * 0.5)

	sim_time += dt




func _acceleration(b: Node3D, bodies: Array) -> Vector3:
	var force := Vector3.ZERO
	for o in bodies:
		if o == b:
			continue
		force += globals.Gravity_calculation(b.mass, o.mass, o.global_position - b.global_position)
	if b.mass == 0.0:
		return Vector3.ZERO
	return force / b.mass


# 让 DataBridge 里的星体位置跟着更新（别的脚本/UI 在读）
func _refresh_bridge(bodies: Array) -> void:
	for b in bodies:
		if b.has_method("update_data"):
			b.update_data()


# ---- 快照：把"当前完整物理状态"给出去（观测站/预测要用） ----
# 2026-09-22 加：预测必须有【速度和质量】，光有位置算不出未来。
# 返回的是新字典，调用方拿去随便推演，不会动到真实状态。
func snapshot() -> Array:
	var out: Array = []
	for b in get_tree().get_nodes_in_group(group_name):
		var is_planet: bool = (b.name == "planet")
		out.append({
			"name": str(b.name),
			"mass": float(b.mass),
			"pos": b.global_position,
			"vel": b.velocity,
			"radius": OrbitMath.RADIUS_PLANET if is_planet else OrbitMath.RADIUS_STAR,
		})
	return out
