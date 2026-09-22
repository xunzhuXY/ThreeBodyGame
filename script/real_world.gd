extends Node3D

@onready var stars = {
	"A": $Body/A/A,
	"B": $Body/B/B,
	"C": $Body/C/C,
	"planet": $Body/Planet2
}
@onready var player = $Player

var visual_checked := false

func _process(delta):
	player.global_position = Vector3(3560,0,0)
	var posP = DataBridge.star_positions.get("planet")
	stars["planet"].global_position = Vector3.ZERO
	
	for name in ["A", "B", "C"]:
			var sim_pos = DataBridge.star_positions.get(name)
			if sim_pos == null:
				continue
			var offset = sim_pos - posP
			stars[name].global_position = offset * 300.0
	
	# 2026-09-22 雨汐加：把"视觉半径"算出来（别再靠感觉/翻检查器），只打一次
	if not visual_checked:
		visual_checked = true
		for nm in ["A", "B", "C"]:
			var inst = stars[nm]
			var names := []
			for c in inst.get_children():
				names.append(str(c.name) + "(" + c.get_class() + ")")
			print("[视觉] ", nm, " 子节点: ", names)
			for c in inst.get_children():
				if c is MeshInstance3D:
					var m = c.mesh
					print("     ", c.name, " mesh类型=", (m.get_class() if m != null else "null"), " 节点scale=", c.scale)
			print("     实例scale=", inst.scale, " 实例global_position=", inst.global_position)
