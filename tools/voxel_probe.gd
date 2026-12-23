extends Node

## 开发期探针：只加载体素行星，打印 LOD/碰撞/生成统计，不启动玩法。

var _t := 0.0
var _terrain: VoxelLodTerrain


func _ready() -> void:
	var planet: Node3D = preload("res://scene/planet/planetvoxel.tscn").instantiate()
	add_child(planet)
	_terrain = planet.get_node("VoxelLodTerrain2")
	print("[probe] generate_collisions=", _terrain.get_generate_collisions(),
		" view_distance=", _terrain.get_view_distance(),
		" lod_count=", _terrain.get_lod_count(),
		" lod_distance=", _terrain.get_lod_distance(),
		" mesh_block_size=", _terrain.get_mesh_block_size(),
		" data_block_size=", _terrain.get_data_block_size())
	var viewer := VoxelViewer.new()
	viewer.view_distance = 2500
	viewer.requires_visuals = true
	viewer.requires_collisions = true
	viewer.position = Vector3(3560, 0, 0)
	add_child(viewer)


func _process(delta: float) -> void:
	_t += delta
	if _t > 5.0 and _t < 5.1:
		print("[probe] stats=", _terrain.get_statistics())
		print("[probe] data_blocks=", _terrain.debug_get_data_block_count(),
			" mesh_blocks=", _terrain.debug_get_mesh_block_count())
		get_tree().quit()
