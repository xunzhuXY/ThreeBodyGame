@tool
extends VoxelGeneratorScript

# 球形体素行星生成器。
# 2026-12 性能/视觉改造：
# - 真正支持 LOD：远处按 2^lod 的步长采样，不再让 LOD>0 的区块全空。
# - 对完全在行星内部或完全在天空里的区块做早退，避免无意义的逐 voxel 采样。
# - 噪声实例按线程安全的方式缓存，不再每个区块重复创建。
# - 洞穴层只在近处 LOD 生成（远景看不见洞穴，省 CPU）。

const SDF_CHANNEL := VoxelBuffer.CHANNEL_SDF
# Blocky 类型 ID：1 草地、2 岩石、3 沙地、4 雪地；0 是空气。
const BLOCKY_GRASS := 1
const BLOCKY_ROCK := 2
const BLOCKY_SAND := 3
const BLOCKY_SNOW := 4
# Blocky 网格用 CHANNEL_TYPE（0=空气，1=实心方块）。原型阶段同时输出两个通道：
# 平滑 Transvoxel 地形仍然读 SDF；--terrain-blocky 试验时读 TYPE。
const TYPE_CHANNEL := VoxelBuffer.CHANNEL_TYPE
# 洞穴层默认只保留在 LOD0。细层通过 NoiseLayer.max_lod 控制。
const CAVE_MAX_LOD := 0
const SOLID_FILL := -100.0
const AIR_FILL := 100.0
const EARLY_OUT_MARGIN := 2.0

@export var radius: float = 50.0
# 一个体素在世界上占多少米。VoxelLodTerrain 节点被缩放时，必须由 terrain.gd
# 同步成节点 scale；生成器内部仍在世界空间评估噪声和 SDF，最后再除以它得到
# 体素单位 SDF，这样缩放节点只改变分辨率，不改变地形形状。
@export var voxel_size: float = 1.0
@export var seed: int = 0
# 默认 blocky 时只输出 TYPE（立方体网格不需要 SDF）；平滑回退才输出 SDF。
@export var blocky_output: bool = false
# 远处平滑 LOD 层用的生成器资源：即使默认是 blocky，也强制输出 SDF。
@export var smooth_only: bool = false

@export var layers: Array[NoiseLayer] = []
@export var ZNlayers: Array[ZN_NoiseLayer] = []

var noise_instances: Array[FastNoiseLite] = []
# 植被采样在主线程复用同一套噪声公式，但要和地形 worker 线程的 noise_instances
# 分开，避免 FastNoiseLite 内部锁竞争把草/树构建拖到几百毫秒。
var surface_noise_instances: Array[FastNoiseLite] = []
var _mutex := Mutex.new()
var _noise_ready := false
var _max_offset := 0.0


func _init() -> void:
	_mutex = Mutex.new()
	# 默认平滑地表：只输出 SDF；只有显式 --terrain-blocky 才输出 TYPE。
	blocky_output = false
	for arg in OS.get_cmdline_user_args():
		if arg == "--terrain-blocky" and not smooth_only:
			blocky_output = true
		elif arg == "--terrain-smooth":
			blocky_output = false


func _get_used_channels_mask() -> int:
	if blocky_output:
		return 1 << TYPE_CHANNEL
	return 1 << SDF_CHANNEL


func _ensure_noise_ready() -> void:
	if _noise_ready:
		return
	_mutex.lock()
	if not _noise_ready:
		noise_instances.clear()
		surface_noise_instances.clear()
		_max_offset = 0.0
		for layer in layers:
			var n := FastNoiseLite.new()
			n.noise_type = FastNoiseLite.TYPE_PERLIN
			# 层里的 frequency 已经是我们自己乘到世界坐标上的；FastNoiseLite
			# 自身的 frequency 默认 0.01，必须清零，否则地形会平得几乎没起伏。
			n.frequency = 1.0
			n.seed = seed
			n.fractal_type = FastNoiseLite.FRACTAL_RIDGED if layer.ridged else FastNoiseLite.FRACTAL_FBM
			n.fractal_octaves = layer.fractal_octaves
			n.fractal_lacunarity = layer.fractal_lacunarity
			n.fractal_gain = layer.fractal_gain
			noise_instances.append(n)
			var sn := n.duplicate() as FastNoiseLite
			surface_noise_instances.append(sn)
			_max_offset += absf(layer.amplitude)
		_noise_ready = true
	_mutex.unlock()


## 外部改种子后调用，下一次生成会重建噪声实例。
func restart_with_seed(new_seed: int) -> void:
	_mutex.lock()
	seed = new_seed
	_noise_ready = false
	_mutex.unlock()


func _generate_block(buffer: VoxelBuffer, origin: Vector3i, lod: int) -> void:
	_ensure_noise_ready()

	var size: Vector3i = buffer.get_size()
	var step := 1 << lod

	# 区块半径范围：用于内部/外部早退。origin/size 是体素坐标，先换到世界坐标。
	var vs := maxf(voxel_size, 0.0001)
	var bmin := Vector3(origin) * vs
	var bmax := Vector3(
		origin.x + (size.x - 1) * step,
		origin.y + (size.y - 1) * step,
		origin.z + (size.z - 1) * step
	) * vs
	var nearest := Vector3(
		clampf(0.0, bmin.x, bmax.x),
		clampf(0.0, bmin.y, bmax.y),
		clampf(0.0, bmin.z, bmax.z)
	)
	var min_radius := nearest.length()
	var max_radius := Vector3(
		maxf(absf(bmin.x), absf(bmax.x)),
		maxf(absf(bmin.y), absf(bmax.y)),
		maxf(absf(bmin.z), absf(bmax.z))
	).length()

	var margin := _max_offset + EARLY_OUT_MARGIN
	if max_radius + margin < radius:
		if blocky_output:
			buffer.fill(1, TYPE_CHANNEL)
		else:
			buffer.fill_f(SOLID_FILL, SDF_CHANNEL)
		return
	if min_radius - margin > radius:
		if blocky_output:
			buffer.fill(0, TYPE_CHANNEL)
		else:
			buffer.fill_f(AIR_FILL, SDF_CHANNEL)
		return

	var layer_count := layers.size()
	var skip_caves := lod > CAVE_MAX_LOD

	# 把 Resource 属性取到局部数组里，避免在最内层循环反复访问 Resource。
	var layer_freq := PackedFloat32Array()
	var layer_amp := PackedFloat32Array()
	var layer_min := PackedFloat32Array()
	var layer_max := PackedFloat32Array()
	var layer_max_lod := PackedInt32Array()
	var layer_flags := PackedInt32Array()
	layer_freq.resize(layer_count)
	layer_amp.resize(layer_count)
	layer_min.resize(layer_count)
	layer_max.resize(layer_count)
	layer_max_lod.resize(layer_count)
	layer_flags.resize(layer_count)
	for i in layer_count:
		var layer: NoiseLayer = layers[i]
		layer_freq[i] = layer.frequency
		layer_amp[i] = layer.amplitude
		layer_min[i] = layer.min_radius
		layer_max[i] = layer.max_radius
		layer_max_lod[i] = layer.max_lod
		var flags := 0
		if layer.is_cave:
			flags |= 1
		if layer.only_on_surface:
			flags |= 2
		layer_flags[i] = flags

	# z / x 外循环，y 内循环；世界坐标只算一次。
	for x in size.x:
		var world_x := float(origin.x + (x << lod)) * vs
		for z in size.z:
			var world_z := float(origin.z + (z << lod)) * vs
			for y in size.y:
				var world_y := float(origin.y + (y << lod)) * vs
				var r := sqrt(world_x * world_x + world_y * world_y + world_z * world_z)

				var target_dist := radius
				for i in layer_count:
					var flags := layer_flags[i]
					if (flags & 1) != 0 and skip_caves:
						continue
					if lod > layer_max_lod[i]:
						continue
					if r < layer_min[i] or r > layer_max[i]:
						continue

					var f := layer_freq[i]
					var n := noise_instances[i].get_noise_3d(
						world_x * f, world_y * f, world_z * f
					)

					if (flags & 1) != 0:
						if n < 0.0:
							target_dist = r - 1.0
							break
					else:
						var add_noise := n * layer_amp[i]
						if (flags & 2) != 0:
							add_noise *= clampf(1.0 - absf(r - target_dist) / 5.0, 0.0, 1.0)
						target_dist += add_noise

				# SDF 存成体素单位；缩放节点后仍能在同一世界表面位置过零。
				var sdf := (r - target_dist) / vs
				if blocky_output:
					var type_id := 0
					if sdf < 0.0:
						var altitude := r - radius
						if altitude > 28.0:
							type_id = BLOCKY_SNOW
						elif altitude > 20.0:
							type_id = BLOCKY_ROCK
						elif altitude < -28.0:
							type_id = BLOCKY_SAND
						else:
							type_id = BLOCKY_GRASS
					buffer.set_voxel(type_id, x, y, z, TYPE_CHANNEL)
				else:
					buffer.set_voxel_f(sdf, x, y, z, SDF_CHANNEL)


## 供植被/物件放置使用：沿方向迭代求 LOD0 地表半径。
## 只复用上面的同一套噪声层，不包含洞穴，不做体素采样；
## 迭代到噪声梯度收敛（本工程噪声的梯度远小于 1），与近处可视表面一致。
func sample_surface_radius(direction: Vector3) -> float:
	_ensure_noise_ready()
	var d := direction.normalized()
	var r := radius
	for _iteration in 4:
		var world_x := d.x * r
		var world_y := d.y * r
		var world_z := d.z * r
		var target_dist := radius
		for i in layers.size():
			var layer: NoiseLayer = layers[i]
			if layer.is_cave:
				continue
			if r < layer.min_radius or r > layer.max_radius:
				continue
			var n := surface_noise_instances[i].get_noise_3d(
				world_x * layer.frequency,
				world_y * layer.frequency,
				world_z * layer.frequency
			)
			var add_noise := n * layer.amplitude
			if layer.only_on_surface:
				add_noise *= clampf(1.0 - absf(r - target_dist) / 5.0, 0.0, 1.0)
			target_dist += add_noise
		var next_r := clampf(target_dist, radius - _max_offset, radius + _max_offset)
		if absf(next_r - r) < 0.0005:
			return next_r
		r = next_r
	return r


## 返回 direction 处的地表位置（半径向量）。
func sample_surface_position(direction: Vector3) -> Vector3:
	var d := direction.normalized()
	return d * sample_surface_radius(d)


## 返回 direction 处的近似地表法线，用于植被坡向判断。
func sample_surface_normal(direction: Vector3, angular_step: float = 0.0008) -> Vector3:
	var up := direction.normalized()
	var helper := Vector3.UP
	if absf(up.dot(helper)) > 0.95:
		helper = Vector3.RIGHT
	var tangent_a := up.cross(helper).normalized()
	var tangent_b := up.cross(tangent_a).normalized()
	var dir_a := (up + tangent_a * angular_step).normalized()
	var dir_b := (up + tangent_b * angular_step).normalized()
	var p0 := up * sample_surface_radius(up)
	var p1 := dir_a * sample_surface_radius(dir_a)
	var p2 := dir_b * sample_surface_radius(dir_b)
	var n := (p1 - p0).cross(p2 - p0)
	if n.length_squared() < 1.0e-12:
		return up
	n = n.normalized()
	if n.dot(up) < 0.0:
		n = -n
	return n
