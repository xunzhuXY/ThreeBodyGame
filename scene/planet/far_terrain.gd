extends VoxelLodTerrain

# 远处平滑 LOD 地形层。
#
# 默认近景是 0.125m blocky；它的 LOD 到远处会变成大块方块。这里在其下面
# 叠一层低分辨率 Transvoxel 平滑地形，负责 64m 以外的远景。它不参与
# 碰撞（碰撞由近景 blocky 负责），种子从近景主地形同步，保证两张表面
# 是同一颗星球。

@export var main_terrain_path: NodePath = ^"../VoxelLodTerrain2"
@export var debug_log := true


func _ready() -> void:
	# 平滑回退已经有完整 smooth 地形，不再叠一层远景。
	var args := OS.get_cmdline_user_args()
	if args.has("--terrain-smooth"):
		visible = false
		process_mode = Node.PROCESS_MODE_DISABLED
		return
	var gen := get_generator()
	if gen != null and gen.get("voxel_size") != null:
		gen.set("voxel_size", absf(scale.x))
	call_deferred("_sync_from_main")


func _sync_from_main() -> void:
	# 等主地形 _ready 里随机/CLI 种子设置完。
	await get_tree().process_frame
	await get_tree().process_frame
	var main := get_node_or_null(main_terrain_path) as VoxelLodTerrain
	if main == null:
		push_warning("[far] main terrain not found: %s" % main_terrain_path)
		return
	var main_gen := main.get_generator()
	var gen := get_generator()
	if main_gen == null or gen == null:
		return
	gen.seed = main_gen.seed
	if gen.has_method("restart_with_seed"):
		gen.restart_with_seed(gen.seed)
	if debug_log:
		print("[far] smooth layer synced seed=%s voxel=%.2fm view=%.0fm" % [
			gen.seed, absf(scale.x), absf(scale.x) * float(view_distance)
		])
