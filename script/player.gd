extends CharacterBody3D

@export var gravity_strength = 9.8 # 千米/秒²，相当于 9.8 m/s² 转换为千米
@export var walk_speed = 10      # 千米/秒
@export var jump_velocity = 10     # 千米/秒
@export var mouse_sensitivity = 0.001 #灵敏度
@export var player_scale = 1
@export var block_size = 2
@export var _light_on:bool = false

@onready var _indicator := $indicator
@onready var light = $Camera3D/SpotLight3D

# ---- 世界引用（★ 2026-09-22 重构：不再硬编码节点路径，可在检查器里重新指定）----
@export var planet_path: NodePath = ^"../../Body/Planet2"
@export var terrain_path: NodePath = ^"../../Body/Planet2/VoxelLodTerrain2"

var planet: Node3D               # 行星（用来算重力方向）
var terrain: VoxelLodTerrain     # 体素地形
var voxel_tool: VoxelTool
var _ready_ok: bool = false      # 初始化失败就别在 _process 里硬跑（否则一屏空引用报错）
var _awaiting_ground: bool = false   # 地形碰撞还没流出来时先悬停等它，避免掉进行星内部
var _landing_check: float = 0.0
var _undig_check: float = 0.0

# ---- 玩法数值（集中在这里，调平衡只改这一块）----
const BUILD_COST: int = 1             # 造一个要几个资源
const BUILD_SIZE: float = 4.0         # 方块边长（米）
const PICK_DISTANCE: float = 25.0     # 能捡多远（米）

var yaw = 0.0
var pitch = 0.0
var pause = false

func is_terrain_ready() -> bool:
	# 加载遮罩用它判断玩家是否已经不再等待地形碰撞。
	return _ready_ok and not _awaiting_ground


func _ready():
	add_to_group("Player")       # ★ 2026-09-22：让观测站等脚本能找到玩家
	_indicator.visible = false
	walk_speed = 10
	jump_velocity = 10
	gravity_strength = 9.8
	scale = Vector3.ONE * player_scale
	# ★ 2026-09-22 重构：安全查找 + 说人话的报错
	#   （原来直接 get_node，找不到时抛的错看不出来是"场景结构变了"）
	planet = get_node_or_null(planet_path) as Node3D
	if planet == null:
		push_error("[player] 找不到行星节点（planet_path = %s）——场景结构被改过？在检查器里重新指一下。" % planet_path)
		return
	terrain = get_node_or_null(terrain_path) as VoxelLodTerrain
	if terrain == null:
		push_error("[player] 找不到体素地形（terrain_path = %s）——场景结构被改过？在检查器里重新指一下。" % terrain_path)
		return
	# 从地形获取 VoxelTool 实例
	voxel_tool = terrain.get_voxel_tool()
	
	# 平滑地形用 SDF；--terrain-blocky 试验的 B 立方体地形用 TYPE。
	# 玩家射线/挖/放都走同一个 VoxelTool，所以只在这里切换通道。
	if terrain.get("mesher") is VoxelMesherBlocky:
		voxel_tool.set_channel(VoxelBuffer.CHANNEL_TYPE)
	else:
		voxel_tool.set_channel(VoxelBuffer.CHANNEL_SDF)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	$Camera3D.position = Vector3(0, 0.5, 0)
	$Camera3D/SpotLight3D.position = Vector3(0,0.5,0)
	floor_max_angle = deg_to_rad(75)
	_ready_ok = true
	# 出生点附近的地形碰撞要等体素流式加载。先摆正镜头，等射线打得到地面
	# 再落下去；否则玩家会在头几秒穿过还没生成的星球。
	var radial_up := (global_position - planet.global_position).normalized()
	global_transform.basis = Basis.looking_at(Vector3(0, 0, -1), radial_up)
	if not to_the_ground():
		_awaiting_ground = true
		print("[player] 地形碰撞还在加载，先悬停等待着陆…")
	
	#E键捡走
	if not InputMap.has_action("pick"):
		InputMap.add_action("pick")
		var k := InputEventKey.new()
		k.physical_keycode = KEY_E
		InputMap.action_add_event("pick", k)
	#B键放置
	if not InputMap.has_action("build"):
		InputMap.add_action("build")
		var kb := InputEventKey.new()
		kb.physical_keycode = KEY_B
		InputMap.action_add_event("build", kb)

func _process(delta):
	if not _ready_ok:          # ★ 初始化没成功就别跑，免得刷一屏空引用
		return
	if gravity_strength == null:
		gravity_strength = 0.98
	#1. 重力方向
	var down = (planet.global_position - global_position).normalized()
	var up = -down
	#更新物理引擎的向上方向，让 is_on_floor() 正确工作
	up_direction = up

	if _awaiting_ground:
		_landing_check -= delta
		$Camera3D.rotation.x = pitch
		velocity = Vector3.ZERO
		if _landing_check <= 0.0:
			_landing_check = 0.25
			if to_the_ground():
				_awaiting_ground = false
				print("[player] 已着陆")
		return
	
	#2. 应用重力
	velocity += down * gravity_strength * delta
	
	#3. 获取摄像机视角的方向，并投影到切平面（与 down 垂直）
	var camera = $Camera3D
	var cam_from = camera.global_position
	var cam_forward = -camera.global_transform.basis.z
	var cam_right = camera.global_transform.basis.x
	var cam_space_state = get_world_3d().direct_space_state
	var cam_query = PhysicsRayQueryParameters3D.create(cam_from, cam_from + cam_forward * 50.0)
	cam_query.exclude = [self]
	var cam_hit = cam_space_state.intersect_ray(cam_query)
	
	#显示放置位置
	if cam_hit and cam_hit.collider is VoxelLodTerrain:
		_indicator.global_position = cam_hit.position
		_indicator.visible = true
	else:
		_indicator.visible = false
	
	# 投影到切平面（去掉径向分量），并归一化
	cam_forward = (cam_forward - cam_forward.dot(down) * down).normalized()
	cam_right = (cam_right - cam_right.dot(down) * down).normalized()
	
	# 4. 获取输入并计算移动方向
	var input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var direction = (cam_forward * (-input_dir.y) + cam_right * input_dir.x).normalized()
	
	# 5. 更新速度：切向速度 + 径向速度（保留重力影响）
	var radial_vel = velocity.dot(down) #竖直速度
	var tangent_vel = direction * walk_speed if direction.length() > 0 else Vector3.ZERO
	velocity = tangent_vel + down * radial_vel
	
	# 6. 跳跃检测（增加射线辅助，防止因短暂离地而错过）
	var grounded = is_on_floor()
	if not grounded:
		var space_state = get_world_3d().direct_space_state
		var from = global_position
		var to = from + down * 0.3
		var query = PhysicsRayQueryParameters3D.create(from, to)
		query.exclude = [self]
		var hit = space_state.intersect_ray(query)
		if hit and from.distance_to(hit.position) < 0.25:
			grounded = true
	if Input.is_action_just_pressed("jump") and grounded:
		velocity += -down * jump_velocity
	
	# 7. 执行移动
	move_and_slide()
	# 防止被埋；每帧读体素 SDF 太贵，降到 4Hz 足够。
	_undig_check -= delta
	if _undig_check <= 0.0:
		_undig_check = 0.25
		_process_undig()
	
	# 8. 更新玩家朝向：让玩家模型始终面朝 yaw 方向，且保持“向上”为 up
	# 获取摄像机在切平面内的方向作为参考
	var ref_forward = cam_forward
	if ref_forward.length() < 0.0001:
		ref_forward = cam_right
		ref_forward = ref_forward.normalized()
	# 绕 up 轴旋转 yaw，得到玩家前向
	var player_forward = ref_forward.rotated(up, yaw).normalized()
	yaw = 0
	# 使用 looking_at 构造基向量：Z 轴指向 player_forward，Y 轴尽量指向 up
	# 这能保证角色始终直立，不会“躺下”
	global_transform.basis = Basis.looking_at(player_forward, up)
	scale = Vector3.ONE * player_scale
	
	 # 9. 设置摄像机的垂直旋转（抬头低头）
	$Camera3D.rotation.x = pitch
	$Camera3D/SpotLight3D.rotation.x = pitch * 0.25
	

func _input(event):
	if not _ready_ok or _awaiting_ground:
		return
	if Input.is_action_just_pressed("dig"):   # 假设左键绑定 "dig"
		var target = get_target_voxel()
		if target.hit:
			#print("Digging at: ", target.voxel_pos)
			dig_voxel(target.hit_point)
	elif Input.is_action_just_pressed("place"): # 假设右键绑定 "place"
		var target = get_target_voxel()
		if target.hit:
			place_voxel(target.hit_point)  
	if Input.is_action_just_pressed("pick"):
		_try_pick()
	if Input.is_action_just_pressed("build"):
		_try_build()
	if Input.is_action_just_pressed("light"):
		_light_on = !_light_on
		if _light_on:
			light.visible = true
		else:
			light.visible = false
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		if event.relative.length() > 0.001:
			if mouse_sensitivity == null:
				mouse_sensitivity = 0.001
			# 水平旋转（左右）
			yaw -= event.relative.x * mouse_sensitivity
			# 垂直旋转（上下），限制角度避免翻转
			pitch -= event.relative.y * mouse_sensitivity
			pitch = clamp(pitch, -1.5, 1.5)   # 约 -85° 到 85°
	#if Input.is_action_just_pressed("pause"):
		#get_tree().paused = not get_tree().paused
		#
		#if get_tree().paused:
			#Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			##get_tree().paused = true
		#else:
			#Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			##get_tree().paused = false

func to_the_ground() -> bool:
	if not planet:
		#print("Planet is null")
		return false
	
	# 重力方向（指向行星中心）
	var down = (planet.global_position - global_position).normalized()
	
	 # 从玩家当前位置沿重力方向发射射线
	var space_state = get_world_3d().direct_space_state
	var from = global_position
	var to = from + down * 1000.0   # 向下检测足够远的距离
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [self]
	var hit = space_state.intersect_ray(query)
	
	if hit:
		print("Hit ground at: ", hit.position)
		# 射线命中点
		var hit_point = hit.position
		# 计算玩家脚部到射线命中点的距离（胶囊体半高）
		var capsule_height = $CollisionShape3D.shape.height  # 假设你的碰撞形状是 CapsuleShape3D
		var foot_offset = capsule_height * 0.5
		# 新位置：命中点 + 向上（反重力方向）偏移 foot_offset
		global_position = hit_point - down * foot_offset
		velocity = Vector3.ZERO
		move_and_slide()
		return true
	return false

func get_target_voxel(max_distance: float = 50.0) -> Dictionary:
	var camera = get_viewport().get_camera_3d()
	var from = camera.global_position
	var direction = -camera.global_transform.basis.z
	var result = voxel_tool.raycast(from, direction, max_distance)
	if result:
		return {"hit": true, "normal": result.normal, "hit_point": result.position}
	return {"hit": false}

func dig_voxel(hit_point: Vector3):
	var local_pos = terrain.global_transform.affine_inverse() * hit_point
	voxel_tool.mode = VoxelTool.MODE_REMOVE
	voxel_tool.do_sphere(local_pos, block_size)

func place_voxel(hit_point: Vector3):
	var local_pos = terrain.global_transform.affine_inverse() * hit_point
	voxel_tool.mode = VoxelTool.MODE_ADD
	voxel_tool.do_sphere(local_pos, block_size)

#防止卡地里面
func _process_undig():
	if not terrain:
		return
	var vt : VoxelTool = voxel_tool
	if vt == null:
		return
	var to_local := terrain.global_transform.affine_inverse()
	var local_pos := to_local * global_position
	vt.channel = VoxelBuffer.CHANNEL_SDF
	var sdf: float = vt.get_voxel_f_interpolated(local_pos)
	if sdf < -0.001:  # 被埋了（在固体内部）
		#print("Character is buried, teleporting back to air")
		var up := local_pos.normalized()
		var offset_local_pos := local_pos
		for i in 10:
			offset_local_pos += 0.2 * up   # 沿径向向上移动
			sdf = vt.get_voxel_f_interpolated(offset_local_pos)
			if sdf > 0.0005:
				break
		var new_global_pos = terrain.global_transform * offset_local_pos
		global_position = new_global_pos
		velocity = Vector3.ZERO

#捡起交互
func _try_pick() -> void:
	var best: Node3D = null
	var best_d: float = PICK_DISTANCE
	for n in get_tree().get_nodes_in_group("ResourceNodes"):
		if not is_instance_valid(n):
			continue
		var d: float = global_position.distance_to(n.global_position)
		if d < best_d:
			best_d = d
			best = n
	if best == null:
		print("[资源] 附近没有可捡的东西")
		return
	globals.resource_count += int(best.amount)
	print("[资源] 捡到 1 个，共 ", globals.resource_count)
	best.take()

#建筑交互
func _try_build() -> void:
	if globals.resource_count < BUILD_COST:
		print("[建造] 资源不够（需要 %d，现有 %d）" % [BUILD_COST, globals.resource_count])
		return

	var target := get_target_voxel()
	if not target.get("hit", false):
		print("[建造] 没对着地面")
		return

	var n: Vector3 = target.get("normal", Vector3.UP)
	if n.length() > 0.0001:
		n = n.normalized()
	var hp: Vector3 = Vector3(target["hit_point"])        # ★ voxel 返回的是 Vector3i，转成 Vector3
	var pos: Vector3 = hp + n * (BUILD_SIZE * 0.5)

	_spawn_block(pos)
	globals.resource_count -= BUILD_COST
	print("[建造] 造好了，还剩 ", globals.resource_count)

#生成方块
func _spawn_block(pos: Vector3) -> void:
	var body := StaticBody3D.new()                       # 用 StaticBody 才能站上去
	get_tree().current_scene.add_child(body)             # ★ 挂到世界，不挂玩家
	body.global_position = pos

	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(BUILD_SIZE, BUILD_SIZE, BUILD_SIZE)
	mi.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.7, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.1, 0.3, 0.6)
	mat.emission_energy_multiplier = 0.6
	mi.material_override = mat
	body.add_child(mi)

	var shape := CollisionShape3D.new()                  # 碰撞体：能站上去靠它
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(BUILD_SIZE, BUILD_SIZE, BUILD_SIZE)
	shape.shape = box_shape
	body.add_child(shape)
