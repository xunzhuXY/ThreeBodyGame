extends Node3D

@onready var follow_cam = $"../Player/CharacterBody3D/Camera3D"
@onready var map_cam = $"../Mapcamera"
@onready var ui = $"../../CanvasLayer"
@onready var world_env = $"../environment/WorldEnvironment"
var map_view = false
var _base_sdfgi := false
var _sky_material: ShaderMaterial

func _ready():
	follow_cam.current = true
	map_cam.current = false
	if world_env != null and world_env.environment != null:
		_base_sdfgi = world_env.environment.sdfgi_enabled
		if world_env.environment.sky != null:
			_sky_material = world_env.environment.sky.sky_material as ShaderMaterial

func _input(event):
	if event.is_action_pressed("toggle_map"):
		change_camera()

func change_camera():
	map_view = !map_view
	
	if map_view:
		# 切换到大地图视角
		follow_cam.current = false
		map_cam.current = true
		# SDFGI 与正交相机组合会出光带/伪影，地图视角关掉；回到第三人称再恢复。
		if world_env != null and world_env.environment != null:
			world_env.environment.sdfgi_enabled = false
		if _sky_material != null:
			_sky_material.set_shader_parameter("space_mode", true)
		if map_cam.has_method("reset_view"):
			map_cam.reset_view()
		ui.visible = false
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		# 切换到角色视角
		follow_cam.current = true
		map_cam.current = false
		if world_env != null and world_env.environment != null:
			world_env.environment.sdfgi_enabled = _base_sdfgi
		if _sky_material != null:
			_sky_material.set_shader_parameter("space_mode", false)
		ui.visible = true
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
