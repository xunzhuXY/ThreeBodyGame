shader_type sky;
render_mode use_debanding;

// 球壳大气 sky shader。
//
// 不是天空盒：星空才使用 space_background.png 全景；大气部分对每条视线在
// 3500m 行星外的球壳内做 16 步积分，计算 Rayleigh / Mie 散射、太阳透射和
// 行星遮挡。相机在表面、大气内部、大气外和太空时都使用同一套模型，因此
// 未来飞行/离开大气层时天空会自然从蓝色过渡到黑色星空，并在行星边缘形成
// 大气辉光。
//
// 当前是 sky-only 近似：没有在行星圆盘前叠加一层体积雾；从太空正对行星看
// 时主要是边缘光。后续可再接大气壳层/深度后处理来补圆盘前的薄雾。

uniform sampler2D star_panorama : source_color, filter_linear_mipmap, repeat_enable;

uniform float planet_radius = 3500.0;
uniform float atmosphere_top = 4200.0;
uniform float scale_height = 110.0;
uniform vec3 rayleigh_coeff = vec3(0.00045, 0.00095, 0.0019);
uniform float mie_coeff = 0.00009;
uniform float mie_g = 0.78;

uniform float star_strength : hint_range(0.0, 4.0) = 1.5;
uniform vec3 night_color : source_color = vec3(0.008, 0.012, 0.028);
uniform float atmosphere_exposure : hint_range(0.0, 4.0) = 1.0;
uniform bool space_mode = false;

const int ATMO_SAMPLES = 16;
const float A_PI = 3.14159265359;

// 射线与以原点为球心的球求交；返回 (near, far)，没有交点时 near=-1。
vec2 ray_sphere(vec3 ro, vec3 rd, float radius) {
	float b = dot(ro, rd);
	float c = dot(ro, ro) - radius * radius;
	float h = b * b - c;
	if (h < 0.0) {
		return vec2(-1.0, -1.0);
	}
	h = sqrt(h);
	return vec2(-b - h, -b + h);
}

// 从大气内一点看向太阳，是否被行星挡住。
bool in_planet_shadow(vec3 p, vec3 light_dir) {
	vec2 hit = ray_sphere(p, light_dir, planet_radius);
	return hit.x > 0.0;
}

// 近似太阳光穿过大气的透射率：用当地密度 + 太阳高度角换算斜程。
// 不是逐样本再做一次积分，但能给出低太阳时变红、地平线变暖的效果。
vec3 sun_transmittance(vec3 p, vec3 light_dir) {
	float h = max(length(p) - planet_radius, 0.0);
	float rho = exp(-h / scale_height);
	float cos_elev = max(dot(normalize(p), light_dir), 0.0);
	float slant = 1.0 / max(cos_elev + 0.12, 0.08);
	vec3 tau = (rayleigh_coeff + vec3(mie_coeff)) * scale_height * rho * slant;
	return exp(-tau);
}

float phase_rayleigh(float cos_theta) {
	return 3.0 / (16.0 * A_PI) * (1.0 + cos_theta * cos_theta);
}

float phase_mie(float cos_theta) {
	float g = mie_g;
	float denom = 1.0 + g * g - 2.0 * g * cos_theta;
	return (1.0 - g * g) / (4.0 * A_PI * pow(max(denom, 0.0001), 1.5));
}

// 某个采样点对一颗太阳的散射贡献（未乘相机到该点的透射率）。
vec3 sun_sample(vec3 p, vec3 view_dir, vec3 light_dir, vec3 light_color, float light_energy, float rho) {
	if (in_planet_shadow(p, light_dir)) {
		return vec3(0.0);
	}
	float cos_theta = dot(view_dir, light_dir);
	float phase = phase_rayleigh(cos_theta);
	float phase_m = phase_mie(cos_theta);
	vec3 scatter = (rayleigh_coeff * phase + vec3(mie_coeff) * phase_m) * rho;
	return light_color * light_energy * sun_transmittance(p, light_dir) * scatter;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 stars = texture(star_panorama, SKY_COORDS).rgb * star_strength;
	vec3 color = night_color + stars;

	// 地图视角只显示星空，不要一个行星尺度的蓝色天空。
	if (space_mode) {
		color = night_color + stars;
	} else {
		// POSITION 在 sky shader 中是当前相机世界坐标；显式 ProcessMode=Incremental
		// 可以避免它把 radiance cubemap 逼成每帧全量重算。
		vec3 cam = POSITION;
		float cam_r = length(cam);
		vec2 atm_hit = ray_sphere(cam, dir, atmosphere_top);
		if (atm_hit.x >= 0.0 || atm_hit.y >= 0.0) {
			// 地表/大气内：射线可能从相机位置开始；太空：从进入大气壳开始。
			vec2 planet_hit = ray_sphere(cam, dir, planet_radius);
			float t0 = max(atm_hit.x, 0.0);
			float t1 = atm_hit.y;
			// 射线在穿过大气时打到行星，积分到行星表面即可；行星本体之后会遮挡天空。
			if (planet_hit.x > 0.0) {
				t1 = min(t1, planet_hit.x);
			}
			if (t1 > t0) {
				vec3 up = normalize(cam);
				float daylight = 0.0;
				if (LIGHT0_ENABLED) {
					daylight += LIGHT0_ENERGY * smoothstep(-0.12, 0.24, dot(LIGHT0_DIRECTION, up));
				}
				if (LIGHT1_ENABLED) {
					daylight += LIGHT1_ENERGY * smoothstep(-0.12, 0.24, dot(LIGHT1_DIRECTION, up));
				}
				if (LIGHT2_ENABLED) {
					daylight += LIGHT2_ENERGY * smoothstep(-0.12, 0.24, dot(LIGHT2_DIRECTION, up));
				}
				if (LIGHT3_ENABLED) {
					daylight += LIGHT3_ENERGY * smoothstep(-0.12, 0.24, dot(LIGHT3_DIRECTION, up));
				}
				daylight = clamp(daylight, 0.0, 1.0);

				// 大气内部的白昼会压暗星空；太空里星空应该可见。
				float inside_atmosphere = step(cam_r, atmosphere_top + 0.01);
				float star_visibility = 1.0 - inside_atmosphere * smoothstep(0.05, 0.45, daylight);
				vec3 space = night_color + stars * star_visibility;

				float dt = (t1 - t0) / float(ATMO_SAMPLES);
				vec3 in_scatter = vec3(0.0);
				vec3 transmittance = vec3(1.0);
				vec3 extinction = rayleigh_coeff + vec3(mie_coeff);

				for (int i = 0; i < ATMO_SAMPLES; i++) {
					float t = t0 + (float(i) + 0.5) * dt;
					vec3 p = cam + dir * t;
					float h = max(length(p) - planet_radius, 0.0);
					float rho = exp(-h / scale_height);
					vec3 sample_scatter = vec3(0.0);

					if (LIGHT0_ENABLED) {
						sample_scatter += sun_sample(p, dir, LIGHT0_DIRECTION, LIGHT0_COLOR, LIGHT0_ENERGY, rho);
					}
					if (LIGHT1_ENABLED) {
						sample_scatter += sun_sample(p, dir, LIGHT1_DIRECTION, LIGHT1_COLOR, LIGHT1_ENERGY, rho);
					}
					if (LIGHT2_ENABLED) {
						sample_scatter += sun_sample(p, dir, LIGHT2_DIRECTION, LIGHT2_COLOR, LIGHT2_ENERGY, rho);
					}
					if (LIGHT3_ENABLED) {
						sample_scatter += sun_sample(p, dir, LIGHT3_DIRECTION, LIGHT3_COLOR, LIGHT3_ENERGY, rho);
					}

					in_scatter += transmittance * sample_scatter * dt;
					transmittance *= exp(-extinction * rho * dt);
				}

				vec3 sky_color = in_scatter * atmosphere_exposure;
				color = sky_color + space * transmittance;
			}
		}
	}

	COLOR = color;
}
