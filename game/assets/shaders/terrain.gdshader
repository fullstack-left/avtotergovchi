// Every flat surface of the town and the country in ONE shader: tiled PBR
// ground (asphalt, kerbs and slabs, stone), lawns, crop fields and road
// paint. They were four shaders (ground, grass, crop, marking); on OpenGL
// every shader is several programs to build on a phone's first start (the
// engine builds four default variants of each before the ones it draws
// with), so one shader with a `mode` per material is seconds less behind
// the loading page. The branches are on a uniform: every pixel of a draw
// takes the same one. `--gfx=old` keeps the four old shaders (EnvironmentSetup).
//   mode 0  tiled PBR ground (ground.gdshader) + lane-edge grime on asphalt
//   mode 1  lawn (grass.gdshader)
//   mode 2  crop fields, UV in metres, crop kind in COLOR.a (crop.gdshader)
//   mode 3  road paint, nudged towards the camera (marking.gdshader)
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform int mode = 0;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// mode 0
uniform vec4 tint : source_color = vec4(1.0);
uniform float normal_strength = 1.0;
uniform float macro_scale = 0.071;
uniform float macro_strength = 0.28;
uniform float roughness_offset = 0.0;
uniform float ao_strength = 1.0;
// Asphalt only: darker, oilier patches of wear (tyre tracks, old patches).
uniform float wear_patches = 0.0;
// mode 1
uniform vec4 lush : source_color = vec4(0.29, 0.44, 0.17, 1.0);
uniform vec4 dry : source_color = vec4(0.47, 0.5, 0.26, 1.0);
uniform float tile = 3.0;
uniform float detail = 0.5;
uniform float bump = 0.45;
// mode 3
uniform vec4 paint : source_color = vec4(0.93, 0.93, 0.91, 1.0);
uniform float wear = 0.22;
uniform float camera_bias = 0.012;
// 0 dry .. 1 soaked (Weather: rain).
global uniform float wetness;

varying vec3 wpos;

float t_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (mode == 3) {
		// Paint wins the depth test against the asphalt without floating.
		vec3 to_cam = CAMERA_POSITION_WORLD - wpos;
		float dist = length(to_cam);
		vec3 moved = wpos + to_cam / max(dist, 0.001) * camera_bias * clamp(dist * 0.08, 0.3, 4.0);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(moved, 1.0)).xyz;
	}
}

void fragment() {
	vec3 albedo = vec3(0.5);
	float rough = 0.9;
	float spec = 0.5;
	float ao = 1.0;
	vec3 nmap = vec3(0.5, 0.5, 1.0);
	float ndepth = 0.0;
	if (mode == 0) {
		vec3 a = texture(albedo_tex, UV).rgb;
		float macro = texture(albedo_tex, UV * macro_scale + vec2(0.37, 0.11)).g;
		macro += texture(albedo_tex, UV * macro_scale * 0.31 + vec2(0.71, 0.53)).r;
		a *= mix(1.0, 0.72 + macro * 0.32, macro_strength);
		// Worn asphalt: large soft darker blotches, slightly smoother (polished
		// by tyres), from the same macro samples (no extra texture read).
		float blot = smoothstep(0.55, 0.85, macro * 0.5 + 0.25) * wear_patches;
		a *= 1.0 - 0.22 * blot;
		float puddle = wetness * smoothstep(0.62, 0.42, macro * 0.5);
		albedo = a * tint.rgb * COLOR.rgb * (1.0 - 0.45 * wetness);
		vec3 arm = texture(arm_tex, UV).rgb;
		ao = mix(1.0, arm.r, ao_strength);
		float r = clamp(arm.g + roughness_offset - 0.12 * blot, 0.04, 1.0);
		rough = mix(r * (1.0 - 0.55 * wetness), 0.05, puddle);
		nmap = texture(normal_tex, UV).rgb;
		ndepth = normal_strength;
	} else if (mode == 1) {
		vec2 p = wpos.xz;
		vec2 uv1 = p / tile;
		vec2 uv2 = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * p / (tile * 2.9) + vec2(0.31, 0.77);
		vec3 a = texture(albedo_tex, uv1).rgb;
		vec3 b = texture(albedo_tex, uv2).rgb;
		vec3 avg = textureLod(albedo_tex, vec2(0.5), 12.0).rgb;
		float lum_avg = max(dot(avg, vec3(0.3, 0.59, 0.11)), 0.01);
		float lum = dot(mix(a, b, 0.45), vec3(0.3, 0.59, 0.11)) / lum_avg;
		float m1 = textureLod(albedo_tex, p / 173.0, 6.0).g;
		float m2 = textureLod(albedo_tex, p / 57.0 + vec2(0.43, 0.19), 5.0).g;
		float macro = clamp((m1 * 0.6 + m2 * 0.4 - avg.g) * 9.0 + 0.5, 0.0, 1.0);
		vec3 base = mix(lush.rgb, dry.rgb, macro * 0.4);
		float dist = length(wpos - CAMERA_POSITION_WORLD);
		float near_ = 1.0 - smoothstep(6.0, 70.0, dist);
		float k = detail * (0.35 + 0.65 * near_);
		albedo = base * clamp(1.0 + (lum - 1.0) * k, 0.55, 1.45) * COLOR.rgb * (1.0 - 0.25 * wetness);
		nmap = texture(normal_tex, uv1).rgb;
		ndepth = bump * near_;
		rough = 0.93 * (1.0 - 0.25 * wetness);
		spec = 0.22;
	} else if (mode == 2) {
		float kind = COLOR.a;
		vec2 uv = UV;
		float n = texture(albedo_tex, uv * 0.11).g;
		float n2 = texture(albedo_tex, uv * 0.017 + vec2(0.3, 0.7)).r;
		float row_w = 0.9;
		float fw = fwidth(uv.x) / row_w;
		float row = 0.5 + 0.5 * cos(uv.x * 6.2832 / row_w);
		float fade = smoothstep(0.35, 0.08, fw);
		vec3 soil = vec3(0.4, 0.31, 0.23) * (0.85 + 0.3 * n);
		vec3 col;
		rough = 0.95;
		if (kind < 0.2) {
			vec3 plant = vec3(0.19, 0.31, 0.1) * (0.8 + 0.4 * n);
			float bush = smoothstep(0.15, 0.55, row);
			col = mix(soil, plant, mix(0.8, bush, fade * 0.7));
			float near_ = smoothstep(0.12, 0.03, fw);
			float boll = step(0.93, t_hash(floor(uv * vec2(7.0, 5.0)))) * bush * near_;
			col = mix(col, vec3(0.86, 0.86, 0.82), boll * 0.6);
		} else if (kind < 0.4) {
			vec3 straw = vec3(0.74, 0.62, 0.32) * (0.85 + 0.3 * n);
			col = mix(straw * 0.88, straw * 1.06, mix(0.5, row, fade * 0.6));
		} else if (kind < 0.6) {
			vec3 green = vec3(0.3, 0.52, 0.16) * (0.85 + 0.3 * n);
			col = mix(vec3(0.16, 0.24, 0.2), green, mix(0.85, smoothstep(0.2, 0.6, row), fade));
			rough = 0.55;
		} else if (kind < 0.8) {
			float patchy = smoothstep(0.45, 0.62, n * 0.7 + row * 0.3);
			col = mix(soil, vec3(0.25, 0.4, 0.13), patchy * 0.8);
		} else {
			col = soil * mix(0.86, mix(0.7, 1.08, row), fade);
		}
		col *= COLOR.rgb * (0.88 + 0.24 * n2);
		albedo = col * (1.0 - 0.35 * wetness);
		rough = rough * (1.0 - 0.4 * wetness);
		spec = 0.3;
	} else {
		vec3 grime = texture(albedo_tex, UV * 0.37).rgb;
		float w = smoothstep(0.25, 0.75, texture(albedo_tex, UV * 0.11 + vec2(0.3)).g);
		albedo = mix(paint.rgb * COLOR.rgb, grime * 1.1, w * wear) * (1.0 - 0.3 * wetness);
		rough = 0.62 * (1.0 - 0.5 * wetness);
		spec = 0.35;
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = 0.0;
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	NORMAL_MAP = nmap;
	NORMAL_MAP_DEPTH = ndepth;
}
