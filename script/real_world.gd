extends Node3D

# ---- 视觉层的两个关键比例（★ 2026-09-22 重构：从魔法数字提成常量）----
const VISUAL_SCALE: float = 300.0          # 视觉距离 = 物理距离 × 这个（改它要同步改恒星实例 Scale）
const PLAYER_ORBIT_RADIUS: float = 3560.0  # 玩家站的位置（离行星中心多远）

@onready var stars = {
	"A": $Body/A/A,
	"B": $Body/B/B,
	"C": $Body/C/C,
	"planet": $Body/Planet2
}
@onready var player = $Player

var visual_checked := false

func _process(delta):
	player.global_position = Vector3(PLAYER_ORBIT_RADIUS, 0, 0)
	var posP = DataBridge.star_positions.get("planet")
	stars["planet"].global_position = Vector3.ZERO
	
	for name in ["A", "B", "C"]:
			var sim_pos = DataBridge.star_positions.get(name)
			if sim_pos == null:
				continue
			var offset = sim_pos - posP
			stars[name].global_position = offset * VISUAL_SCALE
	
	# 2026-09-22 视觉自检：启动打一次"视觉半径"，确认比例还对得上
	#   （恒星实测半径应该 ≈ 物理 30 × VISUAL_SCALE = 9000~10500）
	if not visual_checked:
		visual_checked = true
		for nm in ["A", "B", "C"]:
			var inst = stars[nm]
			var r: float = 0.0
			if inst is MeshInstance3D and inst.mesh is SphereMesh:
				r = inst.mesh.radius * inst.scale.x
			print("[视觉] %s 世界半径 = %.0f ｜ 离行星 %.0f" % [nm, r, inst.global_position.length()])
		print("[视觉] 行星球体素半径 = 3500（该是恒星的 1/3）")
