// The shade of the tree crowns on the ground where the trees cast no shadow
// map (below the top quality, and under an overcast or night sky): one quad
// per tree in a MultiMesh (TreeKit), an ellipse offset and stretched along
// the sun, dappled by world-space noise so light falls through the leaves.
// Instance colour alpha: how dark (lower without a sun: only the sky's light
// is held back). Drawn with the transparent pass, after the ground.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform float strength = 0.5;

varying vec3 wp;

float s_hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float s_noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(s_hash(i), s_hash(i + vec2(1.0, 0.0)), f.x),
			mix(s_hash(i + vec2(0.0, 1.0)), s_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Nudged towards the camera like the road paint (terrain.gdshader), so
	// it lies on the asphalt, the slabs and the paint without fighting them.
	vec3 to_cam = CAMERA_POSITION_WORLD - wp;
	float dist = length(to_cam);
	vec3 moved = wp + to_cam / max(dist, 0.001) * 0.02 * clamp(dist * 0.08, 0.3, 4.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(moved, 1.0)).xyz;
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float a = 1.0 - smoothstep(0.25, 1.0, r);
	float n = s_noise(wp.xz * 1.1) * 0.6 + s_noise(wp.xz * 2.9) * 0.4;
	a *= 0.6 + 0.55 * n;
	ALBEDO = vec3(0.0);
	ALPHA = clamp(a, 0.0, 1.0) * strength * COLOR.a;
}
