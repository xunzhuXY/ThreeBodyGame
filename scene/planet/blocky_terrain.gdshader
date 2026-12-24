shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 真方块地形材质（每种 TYPE 一个模型/材质）。
//
// 生成器按海拔把固体方块分成草/岩/沙/雪四种 TYPE；VoxelBlockyLibrary 的
// 1..4 号模型各自用本 shader 和一个贴图。贴图以世界位置径向投影采样，
// 这样不依赖块状网格的 UV，也不会因为三平面法线而在侧面出黑块。
// 光照使用引擎网格法线，不覆盖 NORMAL。

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_noise : source_color, filter_linear_mipmap, repeat_enable;
uniform float uv_scale = 0.12;
uniform float macro_scale = 0.0006;
uniform float roughness = 0.82;
uniform float specular = 0.30;
uniform float vertex_ao_strength = 0.2;
uniform float ambient_fill = 0.12;
uniform vec3 haze_color = vec3(0.42, 0.56, 0.74);
uniform float haze_distance = 320.0;
uniform float haze_strength = 0.45;
// 近景 blocky 只画到这个距离；更远处由平滑远处地形层接手。
uniform float max_draw_distance = 96.0;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 triplanar_world(sampler2D tex, vec3 p, vec3 n, float scale) {
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= max(dot(bw, vec3(1.0)), 0.0001);
	vec3 q = p * scale;
	return texture(tex, q.zy).rgb * bw.x
		+ texture(tex, q.xz).rgb * bw.y
		+ texture(tex, q.xy).rgb * bw.z;
}

void fragment() {
	vec3 radial = normalize(v_world_pos);
	vec3 albedo = triplanar_world(albedo_tex, v_world_pos, radial, uv_scale);
	vec3 macro = triplanar_world(macro_noise, v_world_pos, radial, macro_scale);
	albedo *= mix(vec3(0.84, 0.90, 0.80), vec3(1.12, 1.08, 0.96), macro.r);

	if (vertex_ao_strength > 0.0) {
		albedo *= mix(vec3(1.0), COLOR.rgb, clamp(vertex_ao_strength, 0.0, 1.0));
	}

	vec3 view_pos = (VIEW_MATRIX * vec4(v_world_pos, 1.0)).xyz;
	float camera_distance = length(view_pos);
	if (max_draw_distance > 0.0 && camera_distance > max_draw_distance) {
		discard;
	}
	float haze = (1.0 - exp(-max(camera_distance - 60.0, 0.0) / haze_distance)) * haze_strength;
	albedo = mix(albedo, haze_color, clamp(haze, 0.0, 0.82));

	ALBEDO = albedo;
	EMISSION = albedo * ambient_fill;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	METALLIC = 0.0;
}
