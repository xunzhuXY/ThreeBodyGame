extends Node3D
# 资源点：玩家靠近 + 按 E 就收集（第一步只让它转起来好认）

@export var amount: int = 1

func _ready() -> void:
	add_to_group("ResourceNodes")

func _process(delta: float) -> void:
	rotate_y(delta * 1.5)
