shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// 体素树/灌木/岩石共用材质。
// COLOR.a = 叶子遮罩（树干/岩石为 0，叶子为 1），用于风摆与叶片背光。
// INSTANCE_CUSTOM.r = 单实例明暗变化，INSTANCE_CUSTOM.a = 风相位。
uniform float wind_strength : hint_range(0.0, 1.0) = 0.14;
uniform float wind_speed : hint_range(0.0, 5.0) = 1.1;
uniform float leaf_backlight : hint_range(0.0, 1.0) = 0.14;

varying float v_instance_shade;

void vertex() {
	v_instance_shade = INSTANCE_CUSTOM.r;
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = dot(world_pos, vec3(0.071, 0.113, 0.057)) + INSTANCE_CUSTOM.a;
	float t = TIME * wind_speed;
	float sway = sin(t + phase) + 0.45 * sin(t * 2.07 + phase * 1.6);
	float leaf = COLOR.a;
	VERTEX.x += sway * wind_strength * leaf * (0.65 + 0.35 * INSTANCE_CUSTOM.r);
	VERTEX.z += cos(t * 0.83 + phase * 0.7) * wind_strength * 0.6 * leaf * (0.65 + 0.35 * INSTANCE_CUSTOM.r);
}

void fragment() {
	float shade = mix(0.86, 1.14, v_instance_shade);
	ALBEDO = COLOR.rgb * shade;
	ROUGHNESS = mix(0.88, 0.74, COLOR.a);
	SPECULAR = 0.20;
	BACKLIGHT = COLOR.rgb * shade * leaf_backlight * COLOR.a;
	// 无主星方向照度不足时，让近处叶团保留一点自发光，接近 NMS 的荧光植物。
	EMISSION = COLOR.rgb * 0.028 * COLOR.a;
}
