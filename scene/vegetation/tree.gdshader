shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// NMS 方向的平滑植被/岩石材质。
// COLOR.a = 叶子遮罩（树干/岩石 0，叶团/灌木叶 1），用于风摆、背光与纹理混合。
// INSTANCE_CUSTOM.r = 单实例明暗，INSTANCE_CUSTOM.a = 风相位。
uniform float wind_strength : hint_range(0.0, 1.0) = 0.14;
uniform float wind_speed : hint_range(0.0, 5.0) = 1.1;
uniform float leaf_backlight : hint_range(0.0, 1.0) = 0.24;

uniform sampler2D bark_detail : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D leaf_detail : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D leaf_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float detail_scale = 0.34;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.72;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.60;

varying float v_instance_shade;
varying vec3 v_world_pos;

void vertex() {
	v_instance_shade = INSTANCE_CUSTOM.r;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_pos = v_world_pos;
	float phase = dot(world_pos, vec3(0.071, 0.113, 0.057)) + INSTANCE_CUSTOM.a;
	float t = TIME * wind_speed;
	float sway = sin(t + phase) + 0.45 * sin(t * 2.07 + phase * 1.6);
	float leaf = COLOR.a;
	VERTEX.x += sway * wind_strength * leaf * (0.65 + 0.35 * INSTANCE_CUSTOM.r);
	VERTEX.z += cos(t * 0.83 + phase * 0.7) * wind_strength * 0.6 * leaf * (0.65 + 0.35 * INSTANCE_CUSTOM.r);
}

vec3 triplanar_detail(sampler2D tex, vec3 p, vec3 w) {
	return texture(tex, p.zy).rgb * w.x
		+ texture(tex, p.xz).rgb * w.y
		+ texture(tex, p.xy).rgb * w.z;
}

// 世界空间三平面法线：投影轴与 Godot 的 x/y/z 方向对应。
vec3 triplanar_normal(sampler2D tex, vec3 p, vec3 w, vec3 wn, float strength) {
	vec3 tx = texture(tex, p.zy).xyz * 2.0 - 1.0;
	vec3 ty = texture(tex, p.xz).xyz * 2.0 - 1.0;
	vec3 tz = texture(tex, p.xy).xyz * 2.0 - 1.0;
	tx.xy *= strength;
	ty.xy *= strength;
	tz.xy *= strength;
	vec3 nx = vec3(tx.z * sign(wn.x), tx.y, tx.x);
	vec3 ny = vec3(ty.x, ty.z * sign(wn.y), ty.y);
	vec3 nz = vec3(tz.x, tz.y, tz.z * sign(wn.z));
	return normalize(nx * w.x + ny * w.y + nz * w.z);
}

void fragment() {
	float leaf = clamp(COLOR.a, 0.0, 1.0);
	float shade = mix(0.86, 1.14, v_instance_shade);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 w = pow(abs(wn), vec3(4.0));
	w /= max(dot(w, vec3(1.0)), 0.0001);
	vec3 p = v_world_pos * detail_scale;

	vec3 bd = triplanar_detail(bark_detail, p, w);
	vec3 ld = triplanar_detail(leaf_detail, p, w);
	vec3 detail = mix(bd, ld, leaf);
	vec3 albedo = COLOR.rgb * shade * mix(vec3(1.0), detail * 1.08, detail_strength);

	vec3 bn = triplanar_normal(bark_normal, p, w, wn, normal_strength);
	vec3 ln = triplanar_normal(leaf_normal, p, w, wn, normal_strength);
	vec3 n = mix(bn, ln, leaf);

	ALBEDO = albedo;
	ROUGHNESS = mix(0.88, 0.74, leaf);
	SPECULAR = 0.20;
	BACKLIGHT = albedo * leaf_backlight * leaf;
	EMISSION = albedo * 0.028 * leaf;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
