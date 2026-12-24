shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// 微体素草叶：封闭 3D 方柱草叶，保留真实侧面法线。
// 细叶侧面的法线本身没问题，但整片草会一半亮一半黑；这里把法线向
// 植株的“上”方向混合一部分，让光合作用感更柔和，同时保留体积。
uniform float wind_strength : hint_range(0.0, 1.0) = 0.20;
uniform float wind_speed : hint_range(0.0, 5.0) = 1.5;
uniform float blade_height : hint_range(0.1, 2.0) = 0.62;
uniform float normal_up_blend : hint_range(0.0, 1.0) = 0.55;

varying vec3 v_tint;
varying vec3 v_up_world;

void vertex() {
	v_tint = INSTANCE_CUSTOM.rgb;
	// 实例的局部 +Y 是植株向上方向；GLB 导出时 Blender 的 +Z 已转成 +Y。
	v_up_world = normalize((MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = dot(world_pos, vec3(0.17, 0.09, 0.13)) + INSTANCE_CUSTOM.a;
	float t = TIME * wind_speed;
	float bend = smoothstep(0.0, blade_height, VERTEX.y);
	float sway = sin(t + phase) + 0.35 * sin(t * 2.2 + phase * 1.4);
	VERTEX.x += sway * wind_strength * bend;
	VERTEX.z += cos(t * 0.75 + phase * 0.6) * wind_strength * 0.6 * bend;
}

void fragment() {
	ALBEDO = COLOR.rgb * v_tint;
	ROUGHNESS = 0.86;
	SPECULAR = 0.12;
	// 草叶背面透光，但不要变成自发光的荧光棒。
	BACKLIGHT = COLOR.rgb * v_tint * 0.20;
	EMISSION = COLOR.rgb * v_tint * 0.020;
	vec3 up_view = normalize((VIEW_MATRIX * vec4(v_up_world, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, up_view, normal_up_blend));
}
