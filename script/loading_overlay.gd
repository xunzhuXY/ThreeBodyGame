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
var _elapsed := 0.0
var _settle := 0.0
var _fade := 0.0
var _fading := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_player = get_node_or_null("../../real/Player/CharacterBody3D")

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
	var fps := Engine.get_frames_per_second()
	if landed and (fps >= SETTLE_FPS or _elapsed >= MAX_WAIT_SECONDS):
		_settle += delta
		if _settle >= SETTLE_SECONDS:
			_fading = true
	else:
		_settle = 0.0
