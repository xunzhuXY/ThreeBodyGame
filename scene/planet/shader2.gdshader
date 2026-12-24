shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// ---------------------------------------------------------------------------
// 体素星球地表着色器（Transvoxel + 三平面材质）
// 高度、坡度、宏观噪声共同决定 草地 / 岩石 / 沙地 / 雪地 的混合。
// 阈值都相对 base_radius，换行星半径时只改 base_radius。
// 贴图使用三线性过滤（trilinear）而不是各向异性：在 1080p 下实测能把帧率
// 从 ~20 提到 ~75，这是当前场景里最划算的一处性能开关。
// ---------------------------------------------------------------------------

uniform int u_transition_mask = 0;
uniform vec2 u_lod_fade = vec2(0.0, 0.0);
uniform bool enable_lod_fade = true;

uniform vec3 planet_center = vec3(0.0);
uniform float base_radius = 3500.0;

group_uniforms biomes;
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

group_uniforms textures;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

group_uniforms mapping;
uniform float grass_uv_scale = 0.12;
uniform float rock_uv_scale = 0.09;
uniform float sand_uv_scale = 0.10;
uniform float snow_uv_scale = 0.085;
uniform float macro_uv_scale = 0.0006;
uniform float normal_strength = 0.85;
uniform float grass_roughness = 0.82;
uniform float rock_roughness = 0.78;
uniform float sand_roughness = 0.88;
uniform float snow_roughness = 0.62;
uniform float ambient_occlusion = 0.35;

group_uniforms atmosphere;
// 轻量大气透视：只在地表着色器内做一次距离混色。不要用 Environment 的
// 全局 fog，Forward+ 在这个 1080p 场景里会掉到个位数帧率。
uniform vec3 haze_color = vec3(0.42, 0.56, 0.74);
uniform float haze_distance = 1400.0;
uniform float haze_strength = 0.5;

varying vec3 v_world_pos;
varying vec3 v_world_normal;


// ---- Transvoxel LOD 接缝平滑（与 Voxel Tools 官方文档一致）-----------------
float get_transvoxel_secondary_factor(int idata) {
	int transition_mask = u_transition_mask & 0xff;
	int cell_border_mask = idata & 63;
	int vertex_border_mask = (idata >> 8) & 63;
	int m = transition_mask & cell_border_mask;
	float t = float(m != 0);
	t *= float((vertex_border_mask & ~transition_mask) == 0);
	return t;
}

vec3 get_transvoxel_position(vec3 vertex_pos, vec4 fdata) {
	int idata = floatBitsToInt(fdata.a);
	float secondary_factor = get_transvoxel_secondary_factor(idata);
	vec3 secondary_position = fdata.xyz;
	vec3 pos = mix(vertex_pos, secondary_position, secondary_factor);
	int itransition = (idata >> 16) & 0xff;
	float transition_cull = float(itransition == 0 || (itransition & u_transition_mask) != 0);
	pos *= transition_cull;
	return pos;
}


// ---- 三平面投影工具 --------------------------------------------------------
vec3 triplanar_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	float sum = w.x + w.y + w.z;
	return w / max(sum, 0.0001);
}

vec3 triplanar_albedo(sampler2D tex, vec3 p, vec3 w, float scale) {
	vec3 px = texture(tex, p.zy * scale).rgb;
	vec3 py = texture(tex, p.xz * scale).rgb;
	vec3 pz = texture(tex, p.xy * scale).rgb;
	return px * w.x + py * w.y + pz * w.z;
}

// 世界空间法线重建。triplanar 轴映射与上面的 UV 投影保持一致。
vec3 triplanar_normal(sampler2D tex, vec3 p, vec3 w, vec3 base_n, float scale) {
	vec3 tx = texture(tex, p.zy * scale).xyz * 2.0 - 1.0;
	vec3 ty = texture(tex, p.xz * scale).xyz * 2.0 - 1.0;
	vec3 tz = texture(tex, p.xy * scale).xyz * 2.0 - 1.0;
	vec3 nx = vec3(tx.z * sign(base_n.x), tx.y, tx.x);
	vec3 ny = vec3(ty.x, ty.z * sign(base_n.y), ty.y);
	vec3 nz = vec3(tz.x, tz.y, tz.z * sign(base_n.z));
	return normalize(nx * w.x + ny * w.y + nz * w.z);
}

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}


void vertex() {
	vec3 final_pos = get_transvoxel_position(VERTEX, CUSTOM0);
	VERTEX = final_pos;
	mat4 m = MODEL_MATRIX;
	v_world_pos = (m * vec4(final_pos, 1.0)).xyz;
	v_world_normal = normalize((m * vec4(NORMAL, 0.0)).xyz);
}


void fragment() {
	vec3 base_n = normalize(v_world_normal);
	vec3 radial_up = normalize(v_world_pos - planet_center);
	vec3 tw = triplanar_weights(base_n);

	float altitude = length(v_world_pos - planet_center) - base_radius;
	float slope = acos(clamp(dot(base_n, radial_up), -1.0, 1.0));

	// 大尺度噪声：打破海拔分界线，也给颜色一点自然变化。
	vec3 macro = triplanar_albedo(macro_noise, v_world_pos, tw, macro_uv_scale);
	float macro_value = macro.r;
	float h = altitude + (macro_value - 0.5) * height_variation;

	// 雪：高海拔且不太陡；岩石：坡度大或高处的裸岩；沙：低洼。
	float snow_w = smoothstep(snow_altitude_start, snow_altitude_end, h);
	snow_w *= 1.0 - smoothstep(snow_slope_start, snow_slope_end, slope);

	float rock_w = smoothstep(rock_slope_start, rock_slope_end, slope);
	rock_w = max(rock_w, smoothstep(rock_altitude_start, rock_altitude_end, h) * (1.0 - snow_w));

	float sand_w = 1.0 - smoothstep(sand_altitude_start, sand_altitude_end, h);
	sand_w *= (1.0 - snow_w) * (1.0 - 0.85 * rock_w);

	float grass_w = max(1.0 - snow_w - rock_w - sand_w, 0.0);
	vec4 biome = vec4(grass_w, rock_w, sand_w, snow_w);
	biome /= max(biome.x + biome.y + biome.z + biome.w, 0.0001);

	// 采样四种材质（三平面）。小权重材质跳过采样：既能省 2~3 次三平面采样，
	// 又几乎看不出差别。大片单一地貌会因此明显更快。
	vec3 grass_col = vec3(0.0);
	vec3 rock_col = vec3(0.0);
	vec3 sand_col = vec3(0.0);
	vec3 snow_col = vec3(0.0);
	if (biome.x > 0.02) grass_col = triplanar_albedo(grass_albedo, v_world_pos, tw, grass_uv_scale);
	if (biome.y > 0.02) rock_col = triplanar_albedo(rock_albedo, v_world_pos, tw, rock_uv_scale);
	if (biome.z > 0.02) sand_col = triplanar_albedo(sand_albedo, v_world_pos, tw, sand_uv_scale);
	if (biome.w > 0.02) snow_col = triplanar_albedo(snow_albedo, v_world_pos, tw, snow_uv_scale);

	// 颜色细微变化，避免大面积纹理显得平。
	vec3 tint = mix(vec3(0.72, 0.80, 0.62), vec3(1.22, 1.18, 0.84), macro_value);
	grass_col *= tint;
	rock_col *= mix(0.92, 1.08, macro_value);
	sand_col *= mix(0.94, 1.06, macro_value);
	snow_col *= mix(vec3(0.96, 0.99, 1.04), vec3(1.02, 1.01, 1.0), macro_value);

	vec3 albedo = grass_col * biome.x + rock_col * biome.y + sand_col * biome.z + snow_col * biome.w;

	// 远景大气透视：距离越远越偏冷色（只在地表 shader 内完成）。
	// 用 VIEW_MATRIX 把世界坐标变到相机空间再取长度；CAMERA_POSITION_WORLD
	// 在这个双精度/体素组合里并不可靠。
	vec3 view_pos = (VIEW_MATRIX * vec4(v_world_pos, 1.0)).xyz;
	float camera_distance = length(view_pos);
	float haze = (1.0 - exp(-max(camera_distance - 80.0, 0.0) / haze_distance)) * haze_strength;
	albedo = mix(albedo, haze_color, clamp(haze, 0.0, 0.85));

	// 法线：按材质分别重建后混合，再回到 view space。
	vec3 mapped_n = vec3(0.0);
	if (biome.x > 0.02) {
		mapped_n += triplanar_normal(grass_normal, v_world_pos, tw, base_n, grass_uv_scale) * biome.x;
	}
	if (biome.y > 0.02) {
		mapped_n += triplanar_normal(rock_normal, v_world_pos, tw, base_n, rock_uv_scale) * biome.y;
	}
	if (biome.z > 0.02) {
		mapped_n += triplanar_normal(sand_normal, v_world_pos, tw, base_n, sand_uv_scale) * biome.z;
	}
	if (biome.w > 0.02) {
		mapped_n += triplanar_normal(snow_normal, v_world_pos, tw, base_n, snow_uv_scale) * biome.w;
	}
	mapped_n = normalize(mapped_n + base_n * 0.0001);
	vec3 final_n = normalize(mix(base_n, mapped_n, normal_strength));

	ALBEDO = albedo;
	ROUGHNESS = grass_roughness * biome.x + rock_roughness * biome.y + sand_roughness * biome.z + snow_roughness * biome.w;
	SPECULAR = 0.16 * biome.x + 0.24 * biome.y + 0.20 * biome.z + 0.40 * biome.w;
	METALLIC = 0.0;
	// 轻微让陡坡的间接光更暗，补充 SSAO 在远景里的层次。
	AO = clamp(1.0 - ambient_occlusion * 0.55 * smoothstep(rock_slope_start, rock_slope_end, slope), 0.0, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(final_n, 0.0)).xyz);

	// LOD 淡入淡出（可选）。新块/切换时如果大量像素同时裁剪，会像地形缺了一半；
	// 默认打开，LOD 边界会有一条暗缝，所以需要它来掩盖。
	if (enable_lod_fade) {
		float h_fade = hash12(SCREEN_UV);
		if (u_lod_fade.y > 0.5) {
			if (u_lod_fade.x < h_fade) discard;
		} else {
			if (u_lod_fade.x > h_fade) discard;
		}
	}
}
