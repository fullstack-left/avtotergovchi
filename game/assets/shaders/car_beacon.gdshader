// The tow truck's amber roof beacon (TrafficSystem, Lamp_Beacon): a dim
// amber lens with two bright beams turning round it, as a rotating mirror
// beacon looks. No light; one draw.
//   centre: the lamp's middle in the mesh's own space; phase: per truck, so
//   two trucks do not flash together.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 centre = vec3(0.0);
uniform float phase = 0.0;
uniform float energy = 9.0;
uniform float speed = 4.4; // rad/s: about 0.7 turns a second

varying vec3 local;

void vertex() {
	local = VERTEX - centre;
}

void fragment() {
	vec3 amber = vec3(1.0, 0.45, 0.03);
	float a = atan(local.x, local.z) - TIME * speed - phase;
	float beam = pow(abs(cos(a)), 10.0);
	ALBEDO = amber * 0.6;
	ROUGHNESS = 0.25;
	EMISSION = amber * (0.12 + beam) * energy;
}
