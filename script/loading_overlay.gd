extends Control

# 启动加载遮罩。
#
# 体素地形/植被是 CPU 流送的，0.5m 或更高分辨率时头几秒帧率会很低。
# 这个遮罩先盖住流送过程，等玩家已经落地、帧率也稳定下来后再淡出，
# 让启动看起来是一次“加载”，而不是游戏卡死。它不负责减少生成成本；
# 成本由 terrain.gd 的画质档（micro / balanced / quality / legacy）控制。

const SETTLE_FPS := 24.0
const SETTLE_SECONDS := 0.6
const MAX_WAIT_SECONDS := 35.0
const FADE_SECONDS := 0.7

var _player: Node
var _near_terrain: VoxelLodTerrain
var _far_terrain: VoxelLodTerrain
var _last_terrain_signature := -1
var _terrain_stable := 0.0
var _elapsed := 0.0
var _settle := 0.0
var _fade := 0.0
var _fading := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_player = get_node_or_null("../../real/Player/CharacterBody3D")
	_near_terrain = get_node_or_null("../../real/Body/Planet2/VoxelLodTerrain2") as VoxelLodTerrain
	_far_terrain = get_node_or_null("../../real/Body/Planet2/VoxelLodTerrainFar") as VoxelLodTerrain

	var bg := ColorRect.new()
	bg.color = Color(0.012, 0.016, 0.020, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)

	var title := Label.new()
	title.text = "THREE-BODY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 58)
	title.add_theme_color_override("font_color", Color(0.90, 0.94, 0.88))
	box.add_child(title)

	var sub := Label.new()
	sub.text = "MICROVOXEL SURVIVAL"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", Color(0.55, 0.68, 0.62))
	box.add_child(sub)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	box.add_child(gap)

	var status := Label.new()
	status.text = "正在生成地表 · GENERATING TERRAIN"
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 22)
	status.add_theme_color_override("font_color", Color(0.78, 0.82, 0.78))
	box.add_child(status)


func _process(delta: float) -> void:
	_elapsed += delta
	if _fading:
		_fade += delta
		modulate.a = clampf(1.0 - _fade / FADE_SECONDS, 0.0, 1.0)
		if _fade >= FADE_SECONDS:
			visible = false
			set_process(false)
			print("[loading] overlay hidden at %.1fs" % _elapsed)
		return

	if _player == null:
		# 场景结构变化时不要永久挡住游戏。
		visible = false
		set_process(false)
		return

	var landed := true
	if _player.has_method("is_terrain_ready"):
		landed = bool(_player.call("is_terrain_ready"))

	# 不只等“玩家落地”；还要等近景/远景的数据块和网格块数量稳定下来。
	# 否则遮罩可能先消失，玩家看到的是还在继续生成的半成品地形。
	var signature := _terrain_signature()
	if signature != _last_terrain_signature:
		_last_terrain_signature = signature
		_terrain_stable = 0.0
	else:
		_terrain_stable += delta
	var streams_ready := signature > 0 and _terrain_stable >= SETTLE_SECONDS

	var fps := Engine.get_frames_per_second()
	if landed and streams_ready and (fps >= SETTLE_FPS or _elapsed >= MAX_WAIT_SECONDS):
		_settle += delta
		if _settle >= SETTLE_SECONDS:
			_fading = true
	else:
		_settle = 0.0


func _terrain_signature() -> int:
	if _near_terrain == null or _far_terrain == null:
		return -1
	var near_data := _near_terrain.debug_get_data_block_count()
	var near_mesh := _near_terrain.debug_get_mesh_block_count()
	if near_data <= 0 or near_mesh <= 0:
		return -1
	# --terrain-smooth 下远景层会被禁用；此时只要求近景加载完成。
	if not _far_terrain.is_visible_in_tree():
		return near_data * 1000003 + near_mesh * 1009
	var far_data := _far_terrain.debug_get_data_block_count()
	var far_mesh := _far_terrain.debug_get_mesh_block_count()
	if far_data <= 0 or far_mesh <= 0:
		return -1
	return near_data * 1000003 + near_mesh * 1009 + far_data * 31 + far_mesh
