class_name OrbitMath
extends RefCounted

# ============================================================================
# 纯数学物理模块 —— 2026-09-21 雨汐写
# ============================================================================
# 它是什么：一份"不碰节点、不碰场景"的物理。
# 为什么要它：
#   "候选筛选器"要在几秒内把几百组初始条件跑一遍，靠建场景 + 渲染是不可能的；
#   但如果筛选器自己再写一套积分，那"预测"和"实跑"又会分家（今晚刚治好的病）。
#   所以：**物理只有一份，谁都能调**。
#
# 规矩：universe.gd 和 tools/pick_candidates.gd 都必须用这里的常量和函数，
#       不许各自复制一份数值（今晚已经吃过"两处不一致"的亏了）。
# ============================================================================

# ---- 常数（数值必须和游戏里的一致）----
const G: float = 0.3
const SOFTENING: float = 0.1           # 软化因子，避免近距奇点
const STEP: float = 0.001              # 和 universe.gd 的 STEP 保持一致

# ---- 死亡阈值（和 globals.gd / body.gd 里的数值对齐）----
const ANGLE_THRESHOLD_DEG: float = 9.0 # 三颗飞星：三颗恒星两两夹角都 ≤ 9°
const CENTER_DISTANCE: float = 400.0   # 且行星离质心 > 400
const TOO_FAR_DISTANCE: float = 500.0  # 冷死了：行星离三颗星都 > 500

# ---- 天体半径（★ 必须显式给，因为这里没有 mesh）----
# 注意：游戏里那颗恒星视觉上巨大，是靠 scale=500000 放大出来的；
# 碰撞判定当初用的是 SphereMesh 的**原始半径 0.5**，等于形同虚设。
# 所以这里明确写死一份"物理半径"。
# ⚠ 实测标定（2026-09-21 22:56）：
#   第一组数据里行星离恒星 C 只有 52.4 格，而游戏里判定用的是
#   "行星 50 + 恒星 0.5（SphereMesh 的原始半径）= 50.5" → 勉强不撞。
#   我一开始拍 8.0 就变成 58 > 52.4，第一帧全判"撞了"（5/5 组瞬间死亡）。
#   所以这里**必须照游戏口径**：恒星 0.5。
#   （想让它变成"真会撞"的危险，就自己改大恒星半径——但那是设计改动，得同步改游戏侧。）
const RADIUS_STAR: float = 30.0
const RADIUS_PLANET: float = 10.0


# ---- 单个引力 ----
#数值F = （G*m1*m2/r**2）
#向量F = 单位向量 * 数值F
static func gravity(m1: float, m2: float, delta_pos: Vector3) -> Vector3:
	var d2 := delta_pos.length_squared()
	if d2 == 0.0:
		return Vector3.ZERO
	var magnitude := (G * m1 * m2) / (d2 + SOFTENING)   # 软化因子，避免近距奇点
	return delta_pos.normalized() * magnitude


# ---- 某个天体受到的总引力 ----
static func net_force(b: Dictionary, bodies: Array) -> Vector3:
	var force := Vector3.ZERO
	#遍历一遍所有星体对b（除了b自己）的力，同时算向量总和，这就是外界对b的力量总和
	for o in bodies:
		if o == b:
			continue
		force += gravity(b["mass"], o["mass"], o["pos"] - b["pos"])
	return force


# ---- 走一步 kick-drift-kick（顺序必须和 universe.gd 一致）----
static func step(bodies: Array, dt: float) -> void:
	# ① 先把所有加速度算齐（用同一时刻的位置），再统一半踢
	#加速度 = 合力/质量
	#速度积分:速度 = 加速度 * dt
	var accs: Array[Vector3] = []  
	for b in bodies:
		var m: float = b["mass"]
		accs.append(net_force(b, bodies) / m if m != 0.0 else Vector3.ZERO)
	for i in bodies.size():
		bodies[i]["vel"] += accs[i] * (dt * 0.5)

	# ② 全体漂移
	for b in bodies:
		b["pos"] += b["vel"] * dt

	# ③ 用新位置重算力，再半踢
	for i in bodies.size():
		var b: Dictionary = bodies[i]
		var m: float = b["mass"]
		if m != 0.0:
			b["vel"] += net_force(b, bodies) / m * (dt * 0.5)
	
	#KDK,记好了，是算得准，类似于平均速度
	#先算前半dt的速度，再算后半dt的速度，最后前后速度之和除以2
	#这里省掉了v/2，直接v = (a旧 + a新) * dt/2 
	#实际上算了移动前后的v和a，保证v和精准计算，同时解决了移动到哪的问题


# ---- 死亡判定：返回死因字符串；还活着就返回 "" ----
static func check_dead(bodies: Array) -> String:
	# ① 撞了（两两半径和）
	for i in bodies.size():
		for j in range(i + 1, bodies.size()):
			var a: Dictionary = bodies[i]
			var b: Dictionary = bodies[j]
			if (b["pos"] - a["pos"]).length() <= (a["radius"] + b["radius"]):
				return "撞了 %s×%s" % [a["name"], b["name"]]

	# 分出"三颗恒星"和"行星"
	var stars: Array = []
	var planet: Dictionary = {}
	for b in bodies:
		if b["name"] == "planet":
			planet = b
		else:
			stars.append(b)
	if planet.is_empty() or stars.size() < 3:
		return ""

	# ② 三颗飞星：三颗恒星夹角两两 ≤ 9°，且行星离质心 > 400
	var vecs: Array = []
	for s in stars:
		vecs.append(s["pos"] - planet["pos"])
	var all_narrow := true
	for i in vecs.size():
		for j in range(i + 1, vecs.size()):
			if vecs[i].angle_to(vecs[j]) > deg_to_rad(ANGLE_THRESHOLD_DEG):
				all_narrow = false
	if all_narrow:
		var centroid := Vector3.ZERO
		var total_mass := 0.0
		for s in stars:
			centroid += s["pos"] * s["mass"]
			total_mass += s["mass"]
		if total_mass > 0.0:
			centroid /= total_mass
			if planet["pos"].distance_to(centroid) > CENTER_DISTANCE:
				return "三颗飞星"

	# ③ 冷死了：行星离三颗星都 > 500
	var too_far := true
	for s in stars:
		if (planet["pos"] - s["pos"]).length() <= TOO_FAR_DISTANCE:
			too_far = false
	if too_far:
		return "冷死了"

	return ""


# ---- 把 body.bin 里的一组数据转成本模块的状态数组 ----
static func from_group(group: Dictionary) -> Array:
	var out: Array = []
	for key in ["A", "B", "C", "P"]:
		if not group.has(key):
			continue
		var g: Dictionary = group[key]
		var is_planet :bool = (key == "P")
		out.append({
			"name": "planet" if is_planet else key,
			"mass": float(g["mass"]),
			"pos": g["pos"],
			"vel": g["vel"],
			"radius": RADIUS_PLANET if is_planet else RADIUS_STAR,
		})
	return out


# ---- 跑到死（或跑到时间上限），返回存活时间 t ----
# 死因放到 out_reason 里带出来（GDScript 没有出参，用 Array 传引用）
static func run_until_dead(bodies: Array, max_t: float, out_reason: Array = []) -> float:
	var t := 0.0
	while t < max_t:
		step(bodies, STEP)
		t += STEP
		var reason := check_dead(bodies)
		if reason != "":
			if out_reason.size() > 0:
				out_reason[0] = reason
			return t
	if out_reason.size() > 0:
		out_reason[0] = ""     # 到上限还活着
	return max_t
