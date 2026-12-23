shader_type sky;
render_mode use_debanding;

// 三体行星天空：程序化白昼/黄昏大气 + 原太空全景星野 + 三颗太阳的光晕。
// 本地“上”方向来自 POSITION（相机世界坐标）；在表面时就是径向方向。
uniform sampler2D star_panorama : source_color, filter_linear_mipmap, repeat_enable;
// 由脚本更新：当前摄像机/玩家所在位置的径向“上”方向。
// 不用 POSITION，是为了避免天空被迫每秒重算整个 radiance cubemap。
uniform vec3 local_up = vec3(1.0, 0.0, 0.0);

uniform vec3 zenith_color : source_color = vec3(0.20, 0.37, 0.66);
uniform vec3 horizon_color : source_color = vec3(0.66, 0.79, 0.93);
uniform vec3 sunset_color : source_color = vec3(1.0, 0.46, 0.18);
uniform vec3 night_color : source_color = vec3(0.008, 0.012, 0.028);

uniform float star_strength : hint_range(0.0, 4.0) = 1.5;
uniform float daylight_strength : hint_range(0.0, 4.0) = 1.0;
uniform float sunset_mix : hint_range(0.0, 1.0) = 0.80;
uniform float sun_glow_strength : hint_range(0.0, 2.0) = 0.22;
uniform float sun_glow_power : hint_range(4.0, 512.0) = 96.0;
uniform float atmosphere_exposure : hint_range(0.0, 4.0) = 1.0;
// 地图视角关闭大气，只显示原来的星野；由 cameraswitch.gd 切换。
uniform bool space_mode = false;

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 up = normalize(local_up);
	float elevation = dot(dir, up);

	vec3 stars = texture(star_panorama, SKY_COORDS).rgb;

	// 汇总三颗太阳：总能量决定白昼程度，最高/最强的一颗决定夕阳颜色。
	float total_energy = 0.0;
	float best_elevation = -2.0;
	float best_energy = 0.0;
	vec3 sun_glow = vec3(0.0);

	if (LIGHT0_ENABLED) {
		float e = dot(LIGHT0_DIRECTION, up);
		total_energy += LIGHT0_ENERGY * smoothstep(-0.12, 0.24, e);
		if (LIGHT0_ENERGY > best_energy) {
			best_energy = LIGHT0_ENERGY;
			best_elevation = e;
		}
		float sd = max(dot(dir, LIGHT0_DIRECTION), 0.0);
		sun_glow += pow(sd, sun_glow_power) * LIGHT0_COLOR * LIGHT0_ENERGY;
	}
	if (LIGHT1_ENABLED) {
		float e = dot(LIGHT1_DIRECTION, up);
		total_energy += LIGHT1_ENERGY * smoothstep(-0.12, 0.24, e);
		if (LIGHT1_ENERGY > best_energy) {
			best_energy = LIGHT1_ENERGY;
			best_elevation = e;
		}
		float sd = max(dot(dir, LIGHT1_DIRECTION), 0.0);
		sun_glow += pow(sd, sun_glow_power) * LIGHT1_COLOR * LIGHT1_ENERGY;
	}
	if (LIGHT2_ENABLED) {
		float e = dot(LIGHT2_DIRECTION, up);
		total_energy += LIGHT2_ENERGY * smoothstep(-0.12, 0.24, e);
		if (LIGHT2_ENERGY > best_energy) {
			best_energy = LIGHT2_ENERGY;
			best_elevation = e;
		}
		float sd = max(dot(dir, LIGHT2_DIRECTION), 0.0);
		sun_glow += pow(sd, sun_glow_power) * LIGHT2_COLOR * LIGHT2_ENERGY;
	}
	if (LIGHT3_ENABLED) {
		float e = dot(LIGHT3_DIRECTION, up);
		total_energy += LIGHT3_ENERGY * smoothstep(-0.12, 0.24, e);
		if (LIGHT3_ENERGY > best_energy) {
			best_energy = LIGHT3_ENERGY;
			best_elevation = e;
		}
		float sd = max(dot(dir, LIGHT3_DIRECTION), 0.0);
		sun_glow += pow(sd, sun_glow_power) * LIGHT3_COLOR * LIGHT3_ENERGY;
	}

	float daylight = 1.0 - exp(-total_energy * 1.8);
	daylight = clamp(daylight * daylight_strength, 0.0, 1.0);

	float low_sun = clamp(1.0 - smoothstep(0.02, 0.35, best_elevation), 0.0, 1.0);
	low_sun *= clamp(best_energy, 0.0, 1.5) / 1.5;
	vec3 day_horizon = mix(horizon_color, sunset_color, low_sun * sunset_mix);
	vec3 day_sky = mix(day_horizon, zenith_color, pow(clamp(elevation, 0.0, 1.0), 0.48));

	// 在 3500m 半径行星上，眼高几米时真实地平线大约在 -0.03~-0.08 rad。
	// 这里把暗色地平线以下的过渡推到更下方，避免天空在地平线上出现黑带。
	float above = smoothstep(-0.28, -0.10, elevation);
	vec3 day_col = day_sky * atmosphere_exposure;
	vec3 night_col = night_color + stars * star_strength;

	// 白昼时星野被大气压暗；黄昏保留一点。
	float star_visibility = 1.0 - smoothstep(0.03, 0.55, daylight);
	night_col = night_color + stars * star_strength * star_visibility;

	vec3 mixed = mix(night_col, day_col, daylight);
	// 地平线以下只保留很暗的底色，避免星球边缘出现亮带。
	mixed = mix(night_color * 0.55, mixed, above);

	vec3 glow = sun_glow * sun_glow_strength * (0.35 + 0.65 * daylight);
	if (space_mode) {
		COLOR = night_color + stars * star_strength;
	} else {
		COLOR = mixed + glow;
	}
}
