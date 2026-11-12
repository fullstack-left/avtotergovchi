// The patrol car's livery, drawn over its white paint (next pass of the
// paint material) in the model's own space: the car's origin is between
// the axles on the ground, -z forward, +x right.
//   * a dark blue band along both sides and a light blue line above it;
//   * "YPX | YO'L PATRUL XIZMATI" on the doors (readable on both sides).
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D text_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 band_color : source_color = vec4(0.05, 0.2, 0.5, 1.0);
uniform vec4 line_color : source_color = vec4(0.3, 0.62, 0.92, 1.0);
uniform float band_y0 = 0.6;
uniform float band_y1 = 0.74;
uniform float text_y0 = 0.79;
uniform float text_y1 = 0.95;
uniform float text_z0 = -0.95;
uniform float text_z1 = 0.75;
uniform float body_front = -2.2;
uniform float body_rear = 2.25;

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	float side = smoothstep(0.45, 0.7, abs(ln.x));
	float aa = fwidth(lp.y) * 1.5;
	float band = smoothstep(band_y0 - aa, band_y0 + aa, lp.y) * (1.0 - smoothstep(band_y1 - aa, band_y1 + aa, lp.y));
	float l0 = band_y1 + 0.025;
	float line = smoothstep(l0 - aa, l0 + aa, lp.y) * (1.0 - smoothstep(l0 + 0.03 - aa, l0 + 0.03 + aa, lp.y));
	// Keep off the bumpers' ends.
	float ends = smoothstep(body_front, body_front + 0.12, lp.z) * (1.0 - smoothstep(body_rear - 0.12, body_rear, lp.z));
	float u = (lp.z - text_z0) / (text_z1 - text_z0);
	if (lp.x > 0.0) {
		u = 1.0 - u;
	}
	float v = (text_y1 - lp.y) / (text_y1 - text_y0);
	vec4 t = vec4(0.0);
	if (u > 0.0 && u < 1.0 && v > 0.0 && v < 1.0) {
		t = texture(text_tex, vec2(u, v));
	}
	vec3 col = mix(line_color.rgb, band_color.rgb, band);
	float a = max(band, line) * side * ends;
	col = mix(col, t.rgb, t.a * (1.0 - a));
	ALBEDO = col;
	ALPHA = max(a, t.a * side);
	ROUGHNESS = 0.25;
	METALLIC = 0.0;
	SPECULAR = 0.5;
}
