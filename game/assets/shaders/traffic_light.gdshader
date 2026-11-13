// A traffic light in one draw (TrafficLight): pole, board, housing and the
// three lenses are one mesh. The body takes the vertex colour; a lens is
// marked by UV.x = 1, 2, 3 (red, yellow, green) and `lit` says which are on.
// Each lit combination is its own material of this one shader, so a light
// changing its aspect swaps the material, not three of them.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 lit = vec3(0.0); // red, yellow, green: 1 = on
uniform vec4 red : source_color = vec4(1.0, 0.12, 0.08, 1.0);
uniform vec4 yellow : source_color = vec4(1.0, 0.7, 0.05, 1.0);
uniform vec4 green : source_color = vec4(0.1, 1.0, 0.45, 1.0);
uniform float glow = 3.2;
// An unlit lens: the lamp colour this much darker (sRGB, as Color.darkened).
uniform float off_shade = 0.22;

void fragment() {
	float k = UV.x;
	if (k < 0.5) {
		ALBEDO = COLOR.rgb;
		ROUGHNESS = 0.45;
		SPECULAR = 0.6;
	} else {
		vec3 c = k < 1.5 ? red.rgb : (k < 2.5 ? yellow.rgb : green.rgb);
		float on = k < 1.5 ? lit.x : (k < 2.5 ? lit.y : lit.z);
		// off_shade in sRGB is about its square in linear light.
		ALBEDO = c * mix(off_shade * off_shade, 1.0, on);
		EMISSION = c * glow * on;
		ROUGHNESS = mix(0.12, 0.15, on);
		SPECULAR = mix(0.8, 0.5, on);
	}
}
