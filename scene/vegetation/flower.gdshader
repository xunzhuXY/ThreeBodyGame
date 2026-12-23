shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// 花：花瓣顶点 alpha=1，可被实例色染色；花茎/花心顶点 alpha=0，保持顶点色。
uniform float wind_strength : hint_range(0.0, 1.0) = 0.15;
uniform float wind_speed : hint_range(0.0, 5.0) = 1.5;
uniform float flower_height : hint_range(0.1, 2.0) = 0.6;

varying vec3 v_tint;
varying vec3 v_instance_up;

void vertex() {
	v_tint = INSTANCE_CUSTOM.rgb;
	v_instance_up = normalize((MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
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
	if (petal < 0.5) {
		// 花茎/花心的小面片朝向杂乱，同样改用向上法线避免背面发黑。
		vec3 up_view = normalize((VIEW_MATRIX * vec4(v_instance_up, 0.0)).xyz);
		NORMAL = up_view;
	}
	vec3 petal_col = COLOR.rgb * v_tint;
	ALBEDO = mix(COLOR.rgb, petal_col, petal);
	ROUGHNESS = 0.82;
	SPECULAR = 0.20;
	BACKLIGHT = petal_col * 0.10;
}
