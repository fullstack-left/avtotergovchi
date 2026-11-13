// The people (PeopleKit): real skinned bodies, skinned here in the vertex
// shader from a baked animation texture, so a whole crowd of one body is a
// single MultiMesh draw and no Skeleton3D runs (tests/bake_people.gd).
//
// Mesh: CUSTOM0 = 4 bone indices, CUSTOM1 = their weights.
// anim_tex: one row per frame of every clip; bone b's skin matrix rows in
//   texels 3b, 3b+1, 3b+2 (RGBA = row xyz + translation).
// Per instance (MultiMesh). On the phone (Compatibility renderer) these may
// be half floats, so every value stays an exact half (integers < 2048):
//   INSTANCE_CUSTOM = clip A: (first row, +-(frames + 256 * tint), frame,
//                     rate); + = loops, - = once; frames < 256, tint 0..7.
//                     frame is used as is when rate is 0 (the script plays
//                     it); else frame + TIME * rate (frames/s).
//   COLOR (instance colour) = clip B, faded in: (first row, +-frames, frame,
//                     weight); weight 0 = A only.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D anim_tex : filter_nearest, repeat_disable;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mask_tex : hint_default_black, filter_linear, repeat_enable;
uniform bool use_mask = false;
uniform float roughness = 0.82;
uniform int max_bones = 4; // 2 far away: the two heaviest (renormalised)

varying flat float v_tint;

// Accumulates weight * this bone's matrix rows, between two frames.
void add_bone(int b, float w, int r0, int r1, float t, inout vec4 m0, inout vec4 m1, inout vec4 m2) {
	if (w <= 0.0) {
		return;
	}
	int x = b * 3;
	vec4 a0 = texelFetch(anim_tex, ivec2(x, r0), 0);
	vec4 a1 = texelFetch(anim_tex, ivec2(x + 1, r0), 0);
	vec4 a2 = texelFetch(anim_tex, ivec2(x + 2, r0), 0);
	vec4 b0 = texelFetch(anim_tex, ivec2(x, r1), 0);
	vec4 b1 = texelFetch(anim_tex, ivec2(x + 1, r1), 0);
	vec4 b2 = texelFetch(anim_tex, ivec2(x + 2, r1), 0);
	m0 += w * mix(a0, b0, t);
	m1 += w * mix(a1, b1, t);
	m2 += w * mix(a2, b2, t);
}

// The blended skin matrix rows of one clip at `frame`.
void clip_rows(float first, float packed, float frame, ivec4 bi, vec4 bw, out vec4 m0, out vec4 m1, out vec4 m2) {
	bool loop = packed > 0.0;
	float frames = max(mod(abs(packed) + 0.25, 256.0) - 0.25, 1.0);
	float f = loop ? mod(frame, frames) : clamp(frame, 0.0, frames - 1.0);
	float f0 = floor(f);
	float f1 = f0 + 1.0;
	f1 = loop ? mod(f1, frames) : min(f1, frames - 1.0);
	int r0 = int(first + f0);
	int r1 = int(first + f1);
	float t = f - f0;
	m0 = vec4(0.0);
	m1 = vec4(0.0);
	m2 = vec4(0.0);
	add_bone(bi.x, bw.x, r0, r1, t, m0, m1, m2);
	add_bone(bi.y, bw.y, r0, r1, t, m0, m1, m2);
	add_bone(bi.z, bw.z, r0, r1, t, m0, m1, m2);
	add_bone(bi.w, bw.w, r0, r1, t, m0, m1, m2);
}

void vertex() {
	ivec4 bi = ivec4(CUSTOM0 + 0.5);
	vec4 bw = CUSTOM1;
	if (max_bones < 4) {
		// The bake sorts the influences heaviest first.
		bw = vec4(bw.xy / max(bw.x + bw.y, 1e-4), 0.0, 0.0);
	}
	vec4 a = INSTANCE_CUSTOM;
	float frame = a.w > 0.0 ? a.z + TIME * a.w : a.z;
	vec4 m0;
	vec4 m1;
	vec4 m2;
	clip_rows(a.x, a.y, frame, bi, bw, m0, m1, m2);
	vec4 c = COLOR;
	if (c.a > 0.001) {
		vec4 n0;
		vec4 n1;
		vec4 n2;
		clip_rows(c.r, c.g, c.b, bi, bw, n0, n1, n2);
		m0 = mix(m0, n0, c.a);
		m1 = mix(m1, n1, c.a);
		m2 = mix(m2, n2, c.a);
	}
	vec4 p = vec4(VERTEX, 1.0);
	VERTEX = vec3(dot(m0, p), dot(m1, p), dot(m2, p));
	NORMAL = normalize(vec3(dot(m0.xyz, NORMAL), dot(m1.xyz, NORMAL), dot(m2.xyz, NORMAL)));
	v_tint = floor((abs(a.y) + 0.25) / 256.0);
	COLOR = vec4(1.0);
}

vec3 tint_col(int i, int slot) {
	// Tops, bottoms, headwear: muted everyday colours.
	vec3 top[12] = vec3[](vec3(0.92, 0.92, 0.9), vec3(0.55, 0.68, 0.82), vec3(0.42, 0.43, 0.45),
		vec3(0.12, 0.16, 0.28), vec3(0.08, 0.08, 0.09), vec3(0.45, 0.12, 0.14), vec3(0.22, 0.36, 0.24),
		vec3(0.72, 0.64, 0.5), vec3(0.62, 0.32, 0.14), vec3(0.32, 0.24, 0.42), vec3(0.2, 0.42, 0.55),
		vec3(0.78, 0.48, 0.52));
	vec3 bot[6] = vec3[](vec3(0.08, 0.08, 0.1), vec3(0.15, 0.2, 0.32), vec3(0.3, 0.3, 0.32),
		vec3(0.4, 0.35, 0.28), vec3(0.18, 0.22, 0.34), vec3(0.48, 0.46, 0.42));
	vec3 hat[6] = vec3[](vec3(0.05, 0.05, 0.06), vec3(0.75, 0.22, 0.26), vec3(0.2, 0.42, 0.6),
		vec3(0.85, 0.8, 0.7), vec3(0.3, 0.5, 0.25), vec3(0.55, 0.3, 0.5));
	// Tint 1..7 of a body: spread over the palettes.
	if (slot == 0) {
		return top[(i * 5 + 3) % 12];
	} else if (slot == 1) {
		return bot[(i * 7 + 1) % 6];
	}
	return hat[(i * 5) % 6];
}

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb;
	int ti = int(v_tint + 0.5);
	if (use_mask && ti > 0) {
		vec3 m = texture(mask_tex, UV).rgb;
		// Keep the cloth's shading, change its colour.
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		float k = 2.1 * lum;
		col = mix(col, tint_col(ti, 0) * k, m.r);
		col = mix(col, tint_col(ti, 1) * k, m.g);
		col = mix(col, tint_col(ti, 2) * k, m.b);
	}
	ALBEDO = col;
	ROUGHNESS = roughness;
	SPECULAR = 0.35;
}
