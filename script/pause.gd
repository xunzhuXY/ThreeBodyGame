extends Node

# 2026-09-21 雨汐改（第二版，按他的要求拆开）：
#   ESC = 释放 / 捕获鼠标，**不暂停**（他要看着模拟继续跑）
#   P   = 真正暂停 / 继续
# 原来那个"pause"动作在项目设置里根本没绑，所以按什么都没反应——
# 现在两个动作都在代码里现场注册，不用手动去设置里加。

func _ready():
	# 暂停时也要能响应按键（否则按一次暂停后就再也按不动了）
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bind("pause", KEY_ESCAPE)        # 鼠标
	_bind("pause_game", KEY_P)        # 暂停

func _bind(action: String, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	if not InputMap.action_has_event(action, ev):
		InputMap.action_add_event(action, ev)

func _input(_event):
	if Input.is_action_just_pressed("pause"):
		if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			print("[鼠标] 已释放（游戏没有暂停，ESC 再按一次收回）")
		else:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			print("[鼠标] 已捕获")
	if Input.is_action_just_pressed("pause_game"):
		get_tree().paused = !get_tree().paused
		print("[暂停] " + ("已暂停，再按 P 继续" if get_tree().paused else "继续"))
