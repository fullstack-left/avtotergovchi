// Fields beside the country road (RuralBuilder): one material for every crop.
// UV = (metres along the road, metres away from it); the crop is COLOR.a:
//   0.1 cotton, 0.3 wheat, 0.5 rice, 0.7 melons / vegetables, 0.9 ploughed.
// The rows are drawn, not modelled; they fade to the crop's average colour
// where they would shimmer (far away, on a phone).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D noise_tex : source_color, filter_linear_mipmap, repeat_enable;
global uniform float wetness;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float kind = COLOR.a;
	vec2 uv = UV;
	float n = texture(noise_tex, uv * 0.11).g;
	float n2 = texture(noise_tex, uv * 0.017 + vec2(0.3, 0.7)).r;
	// Rows across the field (perpendicular to the road), 0.9 m apart.
	float row_w = 0.9;
	float fw = fwidth(uv.x) / row_w;
	float row = 0.5 + 0.5 * cos(uv.x * 6.2832 / row_w);
	float fade = smoothstep(0.35, 0.08, fw);
	vec3 soil = vec3(0.4, 0.31, 0.23) * (0.85 + 0.3 * n);
	vec3 col;
	float rough = 0.95;
	if (kind < 0.2) {
		// Cotton in September: dense dark-green bushes in rows, a few white
		// bolls showing (near the camera only), dry soil between the rows.
		vec3 plant = vec3(0.19, 0.31, 0.1) * (0.8 + 0.4 * n);
		float bush = smoothstep(0.15, 0.55, row);
		col = mix(soil, plant, mix(0.8, bush, fade * 0.7));
		float near_ = smoothstep(0.12, 0.03, fw);
		float boll = step(0.93, hash(floor(uv * vec2(7.0, 5.0)))) * bush * near_;
		col = mix(col, vec3(0.86, 0.86, 0.82), boll * 0.6);
	} else if (kind < 0.4) {
		vec3 straw = vec3(0.74, 0.62, 0.32) * (0.85 + 0.3 * n);
		col = mix(straw * 0.88, straw * 1.06, mix(0.5, row, fade * 0.6));
	} else if (kind < 0.6) {
		// Rice: bright green over standing water.
		vec3 green = vec3(0.3, 0.52, 0.16) * (0.85 + 0.3 * n);
		col = mix(vec3(0.16, 0.24, 0.2), green, mix(0.85, smoothstep(0.2, 0.6, row), fade));
		rough = 0.55;
	} else if (kind < 0.8) {
		float patchy = smoothstep(0.45, 0.62, n * 0.7 + row * 0.3);
		col = mix(soil, vec3(0.25, 0.4, 0.13), patchy * 0.8);
	} else {
		// Ploughed: furrows.
		col = soil * mix(0.86, mix(0.7, 1.08, row), fade);
	}
	col *= COLOR.rgb * (0.88 + 0.24 * n2);
	ALBEDO = col * (1.0 - 0.35 * wetness);
	ROUGHNESS = rough * (1.0 - 0.4 * wetness);
	SPECULAR = 0.3;
}
