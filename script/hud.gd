extends CanvasLayer
# HUD：显示资源计数（雨汐 2026-09-22）
# 用法：把主场景 main_scene.tscn 里那个 CanvasLayer 挂上这个脚本（不用手动摆控件）

var _label: Label


func _ready() -> void:
	_label = Label.new()
	_label.position = Vector2(24, 20)
	_label.add_theme_font_size_override("font_size", 30)
	_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.6))
	add_child(_label)


func _process(_delta: float) -> void:
	if _label:
		_label.text = "资源：%d" % globals.resource_count
