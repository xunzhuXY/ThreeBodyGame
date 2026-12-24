shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// 微体素花：花瓣顶点 alpha=1，可以被实例色染色；花茎/花心顶点 alpha=0，
// 保留自身颜色。花茎同样是 3D 细方柱，不做双面平面片。
uniform float wind_strength : hint_range(0.0, 1.0) = 0.15;
uniform float wind_speed : hint_range(0.0, 5.0) = 1.5;
uniform float flower_height : hint_range(0.1, 2.0) = 0.6;

varying vec3 v_tint;

void vertex() {
	v_tint = INSTANCE_CUSTOM.rgb;
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = dot(world_pos, vec3(0.17, 0.09, 0.13)) + INSTANCE_CUSTOM.a;
	float t = TIME * wind_speed;
	float bend = smoothstep(0.0, flower_height, VERTEX.y);
	float sway = sin(t + phase) + 0.35 * sin(t * 2.2 + phase * 1.4);
	VERTEX.x += sway * wind_strength * bend;
	VERTEX.z += cos(t * 0.75 + phase * 0.6) * wind_strength * 0.6 * bend;
}

void fragment() {
	float petal = COLOR.a;
	vec3 petal_col = COLOR.rgb * v_tint;
	ALBEDO = mix(COLOR.rgb, petal_col, petal);
	ROUGHNESS = 0.74;
	SPECULAR = 0.22;
	BACKLIGHT = petal_col * 0.16;
	EMISSION = petal_col * 0.075 * petal;
}
