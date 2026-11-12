// People (PersonKit): one low-poly body, animated here in the vertex shader
// so that a whole crowd is a single MultiMesh draw.
//
// The mesh's UV2 holds per vertex (bone, colour slot):
//   bones: 0 pelvis, 1 torso, 2 head, 3/4 left upper / fore arm,
//          5/6 right upper / fore arm, 7/8 left thigh / shin, 9/10 right
//   slots: 0 skin, 1 top, 2 bottom, 3 shoes, 4 hair, 5 hat, 6 vest, 7 dress
// Per person (INSTANCE_CUSTOM in a MultiMesh, `person` on a single mesh):
//   x = top + 16 * bottom + 256 * skin   (palette indices)
//   y = hair + 16 * hat + 256 * hat_on (0/1)
//   z = phase 0..1 (so a crowd does not walk in step)
//   w = animation: 0 idle, 1 walk, 2 talk, 3 signal (baton), 4 wave, 5 run
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform bool multimesh = true;
uniform vec4 person = vec4(0.0);

const vec3 HIP_L = vec3(-0.095, 0.93, 0.0);
const vec3 HIP_R = vec3(0.095, 0.93, 0.0);
const vec3 KNEE_L = vec3(-0.095, 0.5, 0.0);
const vec3 KNEE_R = vec3(0.095, 0.5, 0.0);
const vec3 SH_L = vec3(-0.215, 1.43, 0.0);
const vec3 SH_R = vec3(0.215, 1.43, 0.0);
const vec3 EL_L = vec3(-0.235, 1.13, 0.0);
const vec3 EL_R = vec3(0.235, 1.13, 0.0);
const vec3 NECK = vec3(0.0, 1.5, 0.0);

varying vec3 v_col;
varying vec3 v_local;
varying float v_slot;
varying float v_rough;

vec3 top_col(int i) {
	vec3 c[16] = vec3[](vec3(0.92, 0.92, 0.9), vec3(0.55, 0.68, 0.82), vec3(0.42, 0.43, 0.45), vec3(0.12, 0.16, 0.28),
		vec3(0.06, 0.06, 0.07), vec3(0.45, 0.1, 0.12), vec3(0.2, 0.36, 0.22), vec3(0.72, 0.64, 0.5),
		vec3(0.85, 0.7, 0.2), vec3(0.62, 0.3, 0.12), vec3(0.32, 0.22, 0.42), vec3(0.18, 0.42, 0.55),
		vec3(0.8, 0.45, 0.5), vec3(0.3, 0.3, 0.2), vec3(0.16, 0.22, 0.34), vec3(0.24, 0.27, 0.32));
	return c[i & 15];
}

vec3 bottom_col(int i) {
	vec3 c[8] = vec3[](vec3(0.08, 0.08, 0.1), vec3(0.15, 0.2, 0.32), vec3(0.3, 0.3, 0.32), vec3(0.42, 0.36, 0.28),
		vec3(0.12, 0.12, 0.14), vec3(0.2, 0.24, 0.36), vec3(0.5, 0.48, 0.44), vec3(0.16, 0.2, 0.26));
	return c[i & 7];
}

vec3 skin_col(int i) {
	vec3 c[4] = vec3[](vec3(0.85, 0.68, 0.55), vec3(0.76, 0.58, 0.44), vec3(0.66, 0.48, 0.35), vec3(0.56, 0.4, 0.28));
	return c[i & 3];
}

vec3 hair_col(int i) {
	vec3 c[4] = vec3[](vec3(0.04, 0.035, 0.03), vec3(0.16, 0.1, 0.06), vec3(0.45, 0.44, 0.42), vec3(0.8, 0.8, 0.78));
	return c[i & 3];
}

vec3 hat_col(int i) {
	// 0 do'ppi (black), 1 the service's cap (dark blue), 2..7 headscarves.
	vec3 c[8] = vec3[](vec3(0.05, 0.05, 0.06), vec3(0.08, 0.13, 0.28), vec3(0.75, 0.2, 0.25), vec3(0.2, 0.42, 0.6),
		vec3(0.88, 0.85, 0.78), vec3(0.55, 0.2, 0.5), vec3(0.85, 0.6, 0.2), vec3(0.2, 0.5, 0.35));
	return c[i & 7];
}

mat3 rx(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
}

mat3 rz(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(c, s, 0.0), vec3(-s, c, 0.0), vec3(0.0, 0.0, 1.0));
}

void vertex() {
	vec4 d = multimesh ? INSTANCE_CUSTOM : person;
	int bone = int(UV2.x + 0.5);
	int slot = int(UV2.y + 0.5);
	int pa = int(d.x + 0.5);
	int pb = int(d.y + 0.5);
	int anim = int(d.w + 0.5);
	float t = TIME + d.z * 7.0;

	float hip_l = 0.0; float hip_r = 0.0; float knee_l = 0.0; float knee_r = 0.0;
	float sh_l = 0.0; float sh_r = 0.0; float el_l = 0.12; float el_r = 0.12;
	float ab_l = 0.06; float ab_r = 0.06; // arms a little away from the body
	float bob = 0.0; float nod = 0.0; float lean = 0.0;
	if (anim == 1 || anim == 5) {
		float run = anim == 5 ? 1.0 : 0.0;
		float w = t * mix(5.8, 9.5, run);
		float s = sin(w);
		float amp = mix(0.42, 0.7, run);
		hip_l = amp * s;
		hip_r = -amp * s;
		knee_l = -mix(0.6, 1.2, run) * max(0.0, cos(w));
		knee_r = -mix(0.6, 1.2, run) * max(0.0, -cos(w));
		sh_l = -mix(0.32, 0.6, run) * s;
		sh_r = mix(0.32, 0.6, run) * s;
		el_l = mix(0.22, 1.2, run) + 0.12 * max(0.0, -s);
		el_r = mix(0.22, 1.2, run) + 0.12 * max(0.0, s);
		bob = mix(0.025, 0.05, run) * abs(cos(w));
		lean = mix(0.04, 0.14, run);
	} else if (anim == 2) {
		// Talking: the forearms rise and fall with the words.
		el_r = 0.9 + 0.35 * sin(t * 2.3);
		sh_r = 0.25 + 0.1 * sin(t * 1.7);
		el_l = 0.5 + 0.25 * sin(t * 1.9 + 1.0);
		nod = 0.06 * sin(t * 2.9);
	} else if (anim == 3) {
		// The inspector's stop signal: the baton arm up and forward.
		sh_r = 1.75 + 0.05 * sin(t * 1.3);
		el_r = 0.15;
		ab_r = 0.18;
		el_l = 0.1;
	} else if (anim == 4) {
		sh_r = 2.6;
		ab_r = 0.3 + 0.35 * sin(t * 6.0);
		el_r = 0.3;
	} else {
		// Standing: breathing and a slow shift of the weight.
		bob = 0.006 * sin(t * 1.6);
		hip_l = 0.03 * sin(t * 0.4);
		hip_r = -hip_l;
		sh_l = 0.04 * sin(t * 0.7);
		sh_r = -0.04 * sin(t * 0.7 + 0.5);
	}

	vec3 p = VERTEX;
	vec3 n = NORMAL;
	if (bone == 8) {
		p = KNEE_L + rx(knee_l) * (p - KNEE_L); n = rx(knee_l) * n;
	} else if (bone == 10) {
		p = KNEE_R + rx(knee_r) * (p - KNEE_R); n = rx(knee_r) * n;
	}
	if (bone == 7 || bone == 8) {
		p = HIP_L + rx(hip_l) * (p - HIP_L); n = rx(hip_l) * n;
	} else if (bone == 9 || bone == 10) {
		p = HIP_R + rx(hip_r) * (p - HIP_R); n = rx(hip_r) * n;
	}
	if (bone == 4) {
		p = EL_L + rx(el_l) * (p - EL_L); n = rx(el_l) * n;
	} else if (bone == 6) {
		p = EL_R + rx(el_r) * (p - EL_R); n = rx(el_r) * n;
	}
	if (bone == 3 || bone == 4) {
		mat3 m = rx(sh_l) * rz(-ab_l);
		p = SH_L + m * (p - SH_L); n = m * n;
	} else if (bone == 5 || bone == 6) {
		mat3 m = rx(sh_r) * rz(ab_r);
		p = SH_R + m * (p - SH_R); n = m * n;
	}
	if (bone == 2) {
		p = NECK + rx(nod) * (p - NECK); n = rx(nod) * n;
	}
	// The upper body leans into the walk.
	if (bone >= 1 && bone <= 6) {
		p = vec3(0.0, 0.95, 0.0) + rx(lean) * (p - vec3(0.0, 0.95, 0.0));
		n = rx(lean) * n;
	}
	p.y += bob;
	// The hat (do'ppi, cap, scarf) only on those who wear one.
	if (slot == 5 && ((pb >> 8) & 1) == 0) {
		p = vec3(0.0, 1.0, 0.0);
	}
	VERTEX = p;
	NORMAL = n;
	v_local = VERTEX;
	v_slot = float(slot);
	v_rough = 0.85;
	if (slot == 0) {
		v_col = skin_col(pa >> 8);
		v_rough = 0.6;
	} else if (slot == 1) {
		v_col = top_col(pa & 15);
	} else if (slot == 2) {
		v_col = bottom_col((pa >> 4) & 15);
	} else if (slot == 3) {
		v_col = vec3(0.05, 0.045, 0.04);
		v_rough = 0.5;
	} else if (slot == 4) {
		v_col = hair_col(pb & 15);
	} else if (slot == 5) {
		v_col = hat_col((pb >> 4) & 15);
	} else if (slot == 6) {
		v_col = vec3(0.78, 0.95, 0.12); // the reflective vest
		v_rough = 0.4;
	} else {
		v_col = top_col(pa & 15);
	}
}

void fragment() {
	vec3 col = v_col;
	int slot = int(v_slot + 0.5);
	if (slot == 7) {
		// Atlas silk: wavy vertical bands of colour (khan-atlas).
		float u = v_local.x * 22.0 + sin(v_local.y * 9.0) * 1.6 + v_local.z * 18.0;
		float band = fract(u / 6.2832);
		vec3 a = v_col;
		vec3 b = vec3(0.95, 0.85, 0.3);
		vec3 c = vec3(0.12, 0.25, 0.6);
		col = band < 0.33 ? a : (band < 0.55 ? b : (band < 0.8 ? c : vec3(0.9, 0.9, 0.88)));
	} else if (slot == 5 && v_col.r < 0.07 && v_col.b < 0.07) {
		// The do'ppi's white pepper motifs on black.
		float m = step(0.8, sin(v_local.x * 90.0) * sin(v_local.z * 90.0));
		col = mix(col, vec3(0.9), m);
	} else if (slot == 6) {
		// Reflective stripes on the vest.
		float s = step(0.92, fract((v_local.y - 1.0) * 6.0));
		col = mix(col, vec3(0.75, 0.75, 0.78), s);
	}
	ALBEDO = col;
	ROUGHNESS = v_rough;
}
