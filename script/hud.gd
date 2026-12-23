extends CanvasLayer
# HUD：资源 + 纪元 + 观测站读数（雨汐 2026-09-22）
# 用法：挂在 main_scene.tscn 的 CanvasLayer 上（控件都在代码里造，不用手动摆）

var _res_label: Label
var _era_label: Label
var _obs_label: Label


func _ready() -> void:
	_res_label = Label.new()
	_res_label.position = Vector2(24, 20)
	_res_label.add_theme_font_size_override("font_size", 30)
	_res_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.6))
	add_child(_res_label)

	_era_label = Label.new()
	_era_label.position = Vector2(24, 62)
	_era_label.add_theme_font_size_override("font_size", 20)
	add_child(_era_label)

	_obs_label = Label.new()
	_obs_label.position = Vector2(24, 92)
	_obs_label.add_theme_font_size_override("font_size", 20)
	_obs_label.add_theme_color_override("font_color", Color(0.7, 0.95, 0.75))
	add_child(_obs_label)


var _ui_accum: float = 0.0

func _process(delta: float) -> void:
	# 每帧改 Label 文本会触发排版和字形缓存更新，对帧率不友好；10Hz 足够。
	_ui_accum += delta
	if _ui_accum < 0.1:
		return
	_ui_accum = 0.0
	_res_label.text = "资源：%d" % globals.resource_count

	# Era 是自动加载；没配好也不崩
	var era := get_node_or_null("/root/Era")
	if era == null:
		_era_label.text = "纪元：（还没配 Era 自动加载）"
	else:
		var col := Color(0.75, 0.95, 1.0)
		if not era.era_is_calm:
			col = Color(1.0, 0.55, 0.4)
		_era_label.add_theme_color_override("font_color", col)

		var mm: int = int(era.era_elapsed) / 60
		var ss: int = int(era.era_elapsed) % 60
		var warn: String = "   ⚠ 轨道剧变" if era.alert else ""
		_era_label.text = "[%s] %d:%02d ｜ 辐照 %.2f ｜ 最近 %s 距 %.0f%s" % [
			era.era, mm, ss, era.intensity, era.nearest_star, era.nearest_dist, warn]

	# 观测站：站在旁边才有内容（observatory.gd 会写 globals.observatory_line）
	_obs_label.text = globals.observatory_line
