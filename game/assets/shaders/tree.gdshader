// Trees (TreeKit) in ONE shader: the crowns (foliage.gdshader) and the
// trunks (trunk.gdshader), told apart by `trunk` - one shader less to build
// on a phone's first start. `--gfx=old` keeps the two old shaders.
//
// Crowns: the colour is the vertex colour (a baked light-to-shade gradient,
// darker low in the crown and in its hollows) times the instance colour (the
// tree's own green), broken up by world-space noise; the sunlit top is a
// little warmer and the underside a little bluer (sky and ground bounce), so
// the low-poly balls read as foliage, not as green plastic. No shadow maps
// are sampled (the round crowns shadowed themselves in dithered speckles).
// Trunks: bark, and the lime wash on the lower metre of the street trees
// (instance colour red = 1), with a darker band where the trunk meets the
// ground.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert_wrap, specular_disabled, shadows_disabled;

uniform bool trunk = false;
uniform float sway = 0.06; // metres at the top of a 10 m crown
uniform float noise_scale = 0.9;
uniform float noise_strength = 0.22;

varying vec3 wp;
varying float height;
varying float wash;
varying float up_n;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i + vec3(0, 0, 0)), hash3(i + vec3(1, 0, 0)), f.x),
			mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The trunk mesh is 3 m tall round its middle; the instance scales it.
	height = (VERTEX.y + 1.5) * length(MODEL_MATRIX[1].xyz);
	wash = COLOR.r;
	up_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
	if (!trunk) {
		vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float up = max(wp.y - origin.y + 1.0, 0.0) * 0.1; // more sway higher up
		float ph = origin.x * 0.37 + origin.z * 0.23;
		vec3 wind = vec3(sin(TIME * 1.3 + ph), 0.0, cos(TIME * 0.9 + ph * 1.7)) * sway * up;
		wind += vec3(sin(TIME * 3.1 + wp.y * 1.7 + ph), 0.0, 0.0) * sway * 0.25 * up;
		VERTEX += inverse(mat3(MODEL_MATRIX)) * wind;
	}
}

void fragment() {
	if (trunk) {
		vec3 bark = vec3(0.33, 0.26, 0.19) * (0.85 + 0.3 * vnoise(wp * vec3(6.0, 1.5, 6.0)));
		float band = wash * (1.0 - smoothstep(1.08, 1.16, height));
		vec3 c = mix(bark, vec3(0.88, 0.88, 0.85), band);
		c *= mix(0.62, 1.0, smoothstep(0.0, 0.35, height)); // soil splash at the foot
		ALBEDO = c;
		ROUGHNESS = 0.95;
	} else {
		float n = vnoise(wp * noise_scale) * 0.65 + vnoise(wp * noise_scale * 3.1) * 0.35;
		vec3 c = COLOR.rgb * mix(1.0 - noise_strength, 1.0 + noise_strength * 0.6, n);
		// Warmer where the leaves face the sky, cooler underneath.
		c *= mix(vec3(0.86, 0.92, 1.0), vec3(1.06, 1.04, 0.9), clamp(up_n * 0.5 + 0.5, 0.0, 1.0));
		ALBEDO = c;
		ROUGHNESS = 0.92;
		BACKLIGHT = c * 0.3; // light through the leaves at the edges
	}
}
