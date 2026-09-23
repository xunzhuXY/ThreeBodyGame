extends Node3D
# 资源点：玩家靠近 + 按 E 就收集（第一步只让它转起来好认）

@export var amount: int = 1

#给管理器的信号：我被拿走了
signal taken(node: Node3D)

func _ready() -> void:
	add_to_group("ResourceNodes")

func _process(delta: float) -> void:
	rotate_y(delta * 1.5)

func take() -> void:
	taken.emit(self)      # 先广播
	queue_free()          # 再销毁
