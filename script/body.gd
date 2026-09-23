extends Node3D

@export var sim_group: String = "UniverseSim"  # 空字符串 = 不参与积分（纯视觉用）
@export var mass:float = 1.0 #质量
@export var initial_velocity:Vector3 = Vector3.ZERO #初速度
@export var color:Color = Color.WHITE #颜色，用于区分
@export var is_star:bool = true
@export var velocity: Vector3
@export var Lifetime:float = 1000
@export var total_force:Vector3
@export var radius: float = 0.5

@export var F:float
@export var V:float
@export var dis_center:float

@onready var timer = $"../Timer"
@onready var A = $"../A"
@onready var B = $"../B"
@onready var C = $"../C"
@onready var P = $"../planet"

const SESSION_MIN_REAL_MIN: float = 30.0   # 一局的目标时长（现实分钟）
const SESSION_MAX_REAL_MIN: float = 60.0

var time_scale = 0.0625 #时间尺度（0.0625 = 模拟比现实慢 16 倍；做对比实验时先临时改成 1.0）
var step:float
var total_dt:float
var vec = globals.rand_vec(10,-10,10,-10,10,-10).normalized()
var frame_count:int = 0   # 2026-09-21 雨汐加：给"存活心跳"用（每 300 帧报一次）
var sim_time: float = 0.0      # 真正被模拟的时间（累加 step，跟帧率/倍速无关）
var next_report: float = 5.0   # 下一次报告的模拟时刻（实验期先设 5 秒，跑通后改回 60）
var accumulator:float = 0.0

func _ready():
	#添加计时器
	timer.autostart = true
	timer.one_shot = true
	timer.wait_time = 10**10
	timer.start()
	
	Engine.time_scale = 1
	globals.dead = false
	globals.death_logged = false
	
	if sim_group != "":
		add_to_group(sim_group)
	#print(name,"已入组")
	
	#设置初始条件
	if globals.is_read_done == false:
		globals.is_read_done = true

		# ① 优先读"候选池"（tools/gen_candidates.gd 造出来的、寿命刚好的那些）
		var pool = null
		var pf := FileAccess.open("user://candidates.bin", FileAccess.READ)
		if pf:
			pool = pf.get_var()
			pf.close()

		if pool is Array and pool.size() > 0:
			# 2026-09-22 加：开局必须是"恒纪元 + 白天"——
			# 至少一颗恒星在玩家半球（玩家在 real_world 里固定在 +X 方向）、且离得不远。
			# 不满足就重抽（池子里多数满足，抽几次就到）。
			var pick: int = -1
			for attempt in 200:                      # 过滤变多了，试的次数也放宽
				var idx: int = randi() % pool.size()
				var g = pool[idx]

				# ① 窗口过滤：只要"现实 30~60 分钟"的组
				var real_min: float = float(g.get("time", 0.0)) / 0.0625 / 60.0
				if real_min < SESSION_MIN_REAL_MIN or real_min > SESSION_MAX_REAL_MIN:
					continue

				# ② 恒纪元 + 白天：至少一颗恒星在玩家半球、且离得不远
				var ppos: Vector3 = g["P"]["pos"]
				for k in ["A", "B", "C"]:
					var d: Vector3 = g[k]["pos"] - ppos
					if d.length() > 0.0 and d.normalized().dot(Vector3.RIGHT) > 0.2 and d.length() < 220.0:
						pick = idx
						break
				if pick < 0:
					continue

				# ③ 世代不能太安静：至少经历 2 次纪元切换（2026-09-23 加）
				#    字段由 tools/annotate_pool.gd 算出来写进池子
				#    理由：实测稳定期中位数 27 分钟，而一世代只有 30~60 分钟
				#          → 不筛的话，多数世代一次环境剧变都碰不到
				if int(g.get("switches", 0)) < 2:
					pick = -1
					continue
				break
			if pick < 0:
				pick = randi() % pool.size()     # 兜底：实在没有就随便给一组
			globals.body_rand_index = pick
			globals.group = pool[pick]
			print("从候选池取第 %d 组（预期存活 t=%.1f，现实 %.1f 分钟，纪元切换 %d 次）"
				% [pick, float(globals.group.get("time", 0.0)),
				   float(globals.group.get("time", 0.0)) / 0.0625 / 60.0,
				   int(globals.group.get("switches", 0))])
		else:
			# ② 池子不在就退回原来的 body.bin
			var file = FileAccess.open("user://body.bin", FileAccess.READ)
			if file:
				globals.data = file.get_var()
				file.close()
			if globals.data is Array and globals.data.size() > 0:
				globals.body_rand_index = randi() % globals.data.size()
				globals.group = globals.data[globals.body_rand_index]
				print(globals.group["time"])
	
	var group = globals.group
	
	if name == "planet":
		mass = group["P"]["mass"]
		global_position = group["P"]["pos"]
		initial_velocity = group["P"]["vel"]
	elif name == "A":
		mass = group["A"]["mass"]
		global_position = group["A"]["pos"]
		initial_velocity = group["A"]["vel"]
	elif name == "B":
		mass = group["B"]["mass"]
		global_position = group["B"]["pos"]
		initial_velocity = group["B"]["vel"]
	elif name == "C":
		mass = group["C"]["mass"]
		global_position = group["C"]["pos"]
		initial_velocity = group["C"]["vel"]
		
	velocity = initial_velocity
	#print(name,":位置",global_position)
	
	#设置X3D的颜色，X可为A/B/C
	var MeshInstance = get_node_or_null("MeshInstance3D")
	if MeshInstance and MeshInstance.mesh is SphereMesh:
		var material = StandardMaterial3D.new() #建立新材质，方便缓存
		material.albedo_color = color #设置新材质颜色
		material.emission_enabled = is_star #开启自发光
		material.emission = color
		material.emission_energy_multiplier = 10000000
		#print(material.albedo_color)
		#print(material.emission)
		MeshInstance.material_override = material #覆盖原有材质，”强制换装“
		#print(name,"设置材质")
	
	#设置尾迹长度
	var GPUParticles = get_node_or_null("GPUParticles3D")
	if GPUParticles:
		# 2026-09-21 雨汐改（性能）：原来是 10000 粒子 × 寿命 1000 秒 ≈ 粒子全堆在场上，
		# 四个天体就是四万粒子 —— 卡顿的第一大头。尾迹只要几秒就够看。
		GPUParticles.lifetime = 8.0
		GPUParticles.trail_lifetime = 3.0      # 必须 < lifetime
		GPUParticles.amount = 400
		#print(GPUParticles.trail_lifetime)
	
	var light = get_node_or_null("light")
	if light:
		light.light_energy = 100
		light.omni_range = 100

func _physics_process(delta: float):
	# 2026-09-21 雨汐改：积分交给统一积分器（script/universe.gd）。
	# universe.enabled = false 就退回原来的"每个天体积分自己"，方便对比。
	if universe.enabled:
		return
	#快速计算模型
	step = 0.001
	accumulator += delta * time_scale
	var steps := 0
	while accumulator >= step and steps < 64:
		_physics_update(step)
		sim_time += step          # 真正被模拟的时间
		accumulator -= step
		steps += 1
	if steps >= 64:
		# 倍速太高、一帧要跑太多步：丢掉剩余的，宁可慢一点，也别把主线程卡死
		accumulator = 0.0

	frame_count += 1
	# 按【模拟时间】每 60 秒报一次：跟帧率、倍速都无关。
	# 于是"1 倍速跑到 t=300" 和 "10 倍速跑到 t=300" 可以直接对位置。
	if sim_time >= next_report:
		print("[存活] %-7s t=%7.1f | 速度 %9.3f | 位置 %s" % [
			name, sim_time, velocity.length(),
			str(Vector3(global_position.x, global_position.y, global_position.z).round())])
		next_report += 5.0

func check_end() -> void:
	# 由 universe.gd 每步调用一次：保持原有的"撞了 / 三颗飞星 / 冷死了"判定
	is_end(self, null, get_tree().get_nodes_in_group(sim_group))


func _deferred_reload():
	if get_tree():
		get_tree().reload_current_scene()

func _physics_update(dt:float):
	#读取所有天体，强制所有力清零
	var all_bodies = get_tree().get_nodes_in_group(sim_group)
	total_force = Vector3.ZERO
	
	#计算合力
	for body in all_bodies:
		
		if body == self:
			continue
		
		#引力的方向
		var forward = globals.force_forward_calculation(body.global_position,global_position)
		#分开计算引力
		var force = globals.Gravity_calculation(mass,body.mass,forward)
		#引力合力
		total_force += force
		
		is_end(self,body,all_bodies)
	
	#赋予初速度 v= （F合 * r/m） ** 0.5
	if self.initial_velocity == Vector3.ZERO:
		#判断是不是太近
		for body in all_bodies:
			if body == self:
				continue 
			#场景重开
			var dis = (body.global_position - global_position).length()
			#这里是距离范围，判定恒星之间不能太近也不能太远
			#当然也可以添加速度判断
			if dis < 170 or dis > 300:
				call_deferred("_deferred_reload")
				return
			if name == "planet":
				var maxd = 300
				var dis1 = (global_position - all_bodies[0].global_position).length()
				var dis2 = (global_position - all_bodies[1].global_position).length()
				var dis3 = (global_position - all_bodies[2].global_position).length()
				if dis1 > maxd and dis2 > maxd and dis3 > maxd:
					call_deferred("_deferred_reload")
					return
		#计算质心
		globals.center = globals.center_pos(all_bodies)
	
	
	#更新速度
	velocity = globals.velocity_update(total_force,mass,dt,velocity)
	F = total_force.length()
	V = velocity.length()
	#速度限制
	dis_center = (global_position - globals.center).length()
	#if name == "planet":
		#if velocity.length() >20:
			#velocity = velocity.normalized() * 20
		#if dis_center > 400:
			#total_force += total_force.normalized() * (dis_center ** 0.2)
			#velocity = globals.velocity_update(total_force,mass,delta * time_scale,velocity)
	#elif name != "planet" and velocity.length() > 25:
		#velocity = velocity.normalized() * 25
	
	#更新位置
	global_position += velocity * dt
	update_data()
	#print(name,"已经更新位置",global_position)
	#print(name, " 速度: ", velocity.length())

#判断结束条件
func is_end(bodyA:Node3D,bodyB:Node3D,all_bodies:Array):
	var elapsed_time = timer.wait_time - timer.time_left
		#结束判断
	if globals.dead == true:
		call_deferred("_dead")
	if globals.dead == false:
		if globals.collision_end(all_bodies):
			globals.dead = true
			print("撞了：", globals.last_collision, "（由 ", name, " 检出）")
			print("存活时间", elapsed_time)
			call_deferred("_dead")
		if name == "planet":
			# 2026-09-21 雨汐改：原来传的是 all_bodies（里面含行星自己），
			# 行星到自己的向量是零向量 → 夹角算出来 90° → 这个判定永远返回 false（死代码）。
			# 改成只传三颗恒星。阈值 9° / 400 格你自己按需要调。
			if globals.three_flying_stars(self, [A, B, C]):
				globals.dead = true
				print("三颗飞星")
				print("存活时间",elapsed_time)
				call_deferred("_dead")
			if globals.too_far(bodyA,all_bodies):
				globals.dead = true
				print("冷死了")
				print("存活时间",elapsed_time)
				call_deferred("_dead")

func _dead():
	# 2026-09-22 雨汐改：原来四个天体各写一次、互相覆盖，只剩最后一个的现场。
	# 现在：第一次截断重写（带表头），之后追加 —— 四个天体的现场都能留下。
	var elapsed = timer.wait_time - timer.time_left
	var msg = "[死亡] %s | 存活 %.2f 秒 | 位置 %s | 速度 %s" % [
		name, elapsed, str(global_position), str(velocity)]
	print(msg)

	if globals.death_logged:
		var f := FileAccess.open("user://death.log", FileAccess.READ_WRITE)
		if f:
			f.seek_end()
			f.store_line(msg)
			f.close()
	else:
		globals.death_logged = true
		var f := FileAccess.open("user://death.log", FileAccess.WRITE)
		if f:
			f.store_line("=== 死亡记录 %s ===" % Time.get_datetime_string_from_system())
			f.store_line(msg)
			f.close()

	Engine.time_scale = 0.0

func update_data():
	DataBridge.star_positions["A"] = A.global_position
	DataBridge.star_positions["B"] = B.global_position
	DataBridge.star_positions["C"] = C.global_position
	DataBridge.star_positions["planet"] = P.global_position
