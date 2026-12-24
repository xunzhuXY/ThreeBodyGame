shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 轨道视角的低面数星球材质。与地表 terrain material 使用同一套贴图和
// 高度/坡度配色，但不包含 Transvoxel 的 CUSTOM0 过渡顶点代码，因为
// global mesh 不是 VoxelLodTerrain 生成的网格。
//
// 这层只负责从太空看“星球”这一个整体；微体素细节由低空体素地形负责。

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D snow_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_noise : source_color, filter_linear_mipmap, repeat_enable;

uniform float base_radius = 3500.0;
uniform float snow_altitude_start = 20.0;
uniform float snow_altitude_end = 30.0;
uniform float sand_altitude_start = -30.0;
uniform float sand_altitude_end = -22.0;
uniform float rock_slope_start = 0.055;
uniform float rock_slope_end = 0.22;
uniform float rock_altitude_start = 24.0;
uniform float rock_altitude_end = 38.0;
uniform float snow_slope_start = 0.26;
uniform float snow_slope_end = 0.50;
uniform float height_variation = 6.0;
uniform float macro_uv_scale = 0.0006;

uniform float grass_uv_scale = 0.12;
uniform float rock_uv_scale = 0.09;
uniform float sand_uv_scale = 0.10;
uniform float snow_uv_scale = 0.085;
uniform float grass_roughness = 0.82;
uniform float rock_roughness = 0.78;
uniform float sand_roughness = 0.88;
uniform float snow_roughness = 0.62;
uniform float vertex_ao_strength = 0.0;
uniform float ambient_fill = 0.035;
uniform vec3 haze_color = vec3(0.42, 0.56, 0.74);
uniform float haze_distance = 320.0;
uniform float haze_strength = 0.45;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 triplanar(sampler2D tex, vec3 p, vec3 n, float scale) {
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= max(dot(bw, vec3(1.0)), 0.0001);
	vec3 q = p * scale;
	return texture(tex, q.zy).rgb * bw.x
		+ texture(tex, q.xz).rgb * bw.y
		+ texture(tex, q.xy).rgb * bw.z;
}

void fragment() {
	// 径向投影；方块侧面用径向采样可以避免块状网格的侧面黑块。
	// 光照使用引擎网格法线，不在这里覆盖 NORMAL。
	vec3 radial = normalize(v_world_pos);
	vec3 wn = radial;
	float altitude = length(v_world_pos) - base_radius;
	float slope = acos(clamp(dot(wn, radial), -1.0, 1.0));

	// 与地表材质同样的宏观噪声，避免整个星球只剩均匀绿色。
	vec3 macro = triplanar(macro_noise, v_world_pos, wn, macro_uv_scale);
	float h = altitude + (macro.r - 0.5) * height_variation;

	float snow_w = smoothstep(snow_altitude_start, snow_altitude_end, h);
	snow_w *= 1.0 - smoothstep(snow_slope_start, snow_slope_end, slope);
	float rock_w = smoothstep(rock_slope_start, rock_slope_end, slope);
	rock_w = max(rock_w, smoothstep(rock_altitude_start, rock_altitude_end, h) * (1.0 - snow_w));
	float sand_w = 1.0 - smoothstep(sand_altitude_start, sand_altitude_end, h);
	sand_w *= (1.0 - snow_w) * (1.0 - 0.85 * rock_w);
	float grass_w = max(1.0 - snow_w - rock_w - sand_w, 0.0);
	vec4 biome = vec4(grass_w, rock_w, sand_w, snow_w);
	biome /= max(biome.x + biome.y + biome.z + biome.w, 0.0001);

	vec3 grass_col = triplanar(grass_albedo, v_world_pos, wn, grass_uv_scale);
	vec3 rock_col = triplanar(rock_albedo, v_world_pos, wn, rock_uv_scale);
	vec3 sand_col = triplanar(sand_albedo, v_world_pos, wn, sand_uv_scale);
	vec3 snow_col = triplanar(snow_albedo, v_world_pos, wn, snow_uv_scale);

	vec3 tint = mix(vec3(0.72, 0.80, 0.62), vec3(1.22, 1.18, 0.84), macro.r);
	grass_col *= tint;
	rock_col *= mix(0.92, 1.08, macro.r);
	sand_col *= mix(0.94, 1.06, macro.r);
	snow_col *= mix(vec3(0.96, 0.99, 1.04), vec3(1.02, 1.01, 1.0), macro.r);

	vec3 albedo = grass_col * biome.x + rock_col * biome.y + sand_col * biome.z + snow_col * biome.w;
	// VoxelMesherBlocky 的 occlusion_enabled 会把方块 AO 写进顶点色。
	// 自定义材质必须自己乘上 COLOR，否则方块台阶/角落会没有接触阴影。
	albedo *= mix(vec3(1.0), COLOR.rgb, clamp(vertex_ao_strength, 0.0, 1.0));

	// 轻量距离雾：让 128m 附近粗 LOD 方块融入天空色。
	vec3 view_pos = (VIEW_MATRIX * vec4(v_world_pos, 1.0)).xyz;
	float camera_distance = length(view_pos);
	float haze = (1.0 - exp(-max(camera_distance - 60.0, 0.0) / haze_distance)) * haze_strength;
	albedo = mix(albedo, haze_color, clamp(haze, 0.0, 0.82));
	ALBEDO = albedo;
	// 极轻的自发光补一点环境光，避免方块垂直侧面在阴影里变成纯黑；
	// 数值很小，不替代 SDFGI/环境光，只作为 Teardown 式硬阴影的底色。
	EMISSION = albedo * ambient_fill;
	ROUGHNESS = grass_roughness * biome.x + rock_roughness * biome.y + sand_roughness * biome.z + snow_roughness * biome.w;
	SPECULAR = 0.30;
	METALLIC = 0.0;
}
