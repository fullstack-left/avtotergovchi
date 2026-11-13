// Every building surface of the town in ONE material (one shader to compile,
// one draw per chunk): walls, windows, gates, roofs, domes - drawn from the
// world position, the normal and the vertex colour alone (no textures, no
// UVs). CityBuilder writes the colour; its alpha picks the style:
//   < 0.1   mahalla house: lime plaster, tall windows with white frames and
//           dark panes, a darker plinth
//   < 0.2   courtyard wall (devor): plaster over brick, plinth, a coping line
//   < 0.3   gate (darvoza): painted sheet metal with vertical ribs and a frame
//   < 0.4   shop building: a glazed shop front on the ground floor, a sign
//           band above it, windows on the floors above
//   < 0.5   panel block (the 1970s 4-5 storey kind): panel seams, windows
//   < 0.6   metal roof: corrugated sheet (ribs down the slope)
//   < 0.7   plain (parapets, chimneys, plinths, posts)
//   < 0.8   glass (kiosks, bus stops)
//   < 0.9   glazed tiles (domes, minaret bands): small tile grid
//   else    fabric (bazaar awnings): soft stripes
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform float floor_h = 3.1;
uniform vec3 glass_color : source_color = vec3(0.12, 0.15, 0.19);
// Night: windows that are lit (0 by day).
uniform float night_lights = 0.0;
// The 2026-11-14 look (0 with --gfx=old): a darker foot where the walls meet
// the ground, the sky's glint at the top of the panes by day, and at night
// shop fronts and windows lit unevenly in warm and cool light, brighter
// towards the ceiling, instead of flat cream slabs.
uniform float v2 = 0.0;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float box(float x, float a, float b) {
	return step(a, x) * step(x, b);
}

void fragment() {
	vec3 base = COLOR.rgb;
	float style = COLOR.a;
	float wall = 1.0 - step(0.6, abs(wn.y));
	// Along-the-wall coordinate (walls are mostly axis-free: use the larger axis).
	float u = abs(wn.x) > abs(wn.z) ? wp.z : wp.x;
	float h = wp.y;
	vec3 c = base;
	float rough = 0.9;
	float spec = 0.3;
	float metal = 0.0;
	float emit = 0.0;
	vec3 ecol = vec3(1.0, 0.85, 0.6);
	// v2: how far up its pane a pixel is (0 bottom .. 1 top), and the pane.
	float pane_t = 0.0;
	float pane = 0.0;
	float lamp_k = 0.5;
	if (style < 0.1) {
		// Mahalla house. Bays 2.6 m; a window in most bays of each floor.
		float fy = fract(h / floor_h);
		float fl = floor(h / floor_h);
		float bx = fract(u / 2.6);
		float cell = hash(vec2(floor(u / 2.6), fl) + floor(wp.xz / 41.0));
		float has_win = step(0.28, cell) * wall * step(0.4, h);
		float win = box(bx, 0.3, 0.7) * box(fy, 0.3, 0.82) * has_win;
		float frame = box(bx, 0.26, 0.74) * box(fy, 0.26, 0.86) * has_win * (1.0 - win);
		float mull = (1.0 - step(0.012, abs(bx - 0.5))) * win;
		vec3 glass = glass_color + vec3(0.05, 0.05, 0.04) * cell;
		glass = mix(glass, vec3(0.75, 0.66, 0.5), step(0.9, cell) * 0.5); // curtains
		c = mix(base, base * 0.68, (1.0 - step(0.45, h)) * wall); // plinth
		c = mix(c, vec3(0.92, 0.92, 0.9), frame);
		c = mix(c, vec3(0.9), mull);
		c = mix(c, glass, win * (1.0 - mull));
		rough = mix(0.92, 0.15, win);
		spec = mix(0.25, 0.6, win);
		emit = win * step(0.55, cell) * night_lights;
		pane = win * (1.0 - mull);
		pane_t = clamp((fy - 0.3) / 0.52, 0.0, 1.0);
		lamp_k = cell;
	} else if (style < 0.2) {
		// Courtyard wall: plaster, a plinth and a coping line near the top.
		float plinth = 1.0 - step(0.5, h);
		float stain = hash(floor(vec2(u, h) * vec2(0.6, 1.4))) * 0.06;
		c = base * (1.0 - stain);
		c = mix(c, base * 0.62, plinth * wall);
		float coping = box(fract(h), 0.0, 1.0) * step(2.15, h);
		c = mix(c, base * 0.78, coping * wall);
	} else if (style < 0.3) {
		// Gate: ribs every 12 cm, a darker frame band at the bottom and top.
		float rib = smoothstep(0.35, 0.5, abs(fract(u / 0.12) - 0.5));
		c = base * (0.82 + 0.18 * rib);
		c = mix(c, base * 0.6, (1.0 - step(0.15, h)) * wall);
		rough = 0.5;
		spec = 0.5;
		metal = 0.35;
	} else if (style < 0.4) {
		// Shop building: glazed front 0.3-2.9 m, sign band 3.0-3.9 m, floors above.
		float bx = fract(u / 3.0);
		float bay = floor(u / 3.0);
		float k = hash(vec2(bay, floor(wp.y / 40.0)) + floor(wp.xz / 23.0));
		float shop = box(h, 0.3, 2.9) * wall * (1.0 - box(bx, 0.0, 0.05));
		float sign_band = box(h, 3.0, 3.85) * wall;
		vec3 sign_col = mix(vec3(0.75, 0.12, 0.1), vec3(0.1, 0.35, 0.65), step(0.5, k));
		sign_col = mix(sign_col, vec3(0.95, 0.75, 0.15), step(0.8, k));
		float fy = fract((h - 4.1) / floor_h);
		float upper = step(4.1, h) * wall;
		float win = box(bx, 0.22, 0.78) * box(fy, 0.25, 0.78) * upper;
		float sill = box(bx, 0.18, 0.82) * box(fy, 0.18, 0.25) * upper;
		c = base;
		c = mix(c, vec3(0.88, 0.87, 0.84), sill);
		c = mix(c, sign_col, sign_band);
		vec3 glass = glass_color * 1.2 + vec3(0.06) * k;
		c = mix(c, glass, max(shop, win));
		rough = mix(0.85, 0.12, max(shop, win));
		spec = mix(0.3, 0.7, max(shop, win));
		emit = shop * 0.6 * night_lights + win * step(0.6, k) * night_lights;
		if (v2 > 0.5) {
			// Not every shop is open at night; the open ones differ.
			float open_ = step(0.3, fract(k * 7.31)) * (0.3 + 0.35 * fract(k * 13.7));
			float ceiling = mix(0.45, 1.0, smoothstep(0.3, 2.9, h));
			emit = shop * open_ * ceiling * night_lights + win * step(0.6, k) * night_lights;
		}
		pane = max(shop, win);
		pane_t = shop > 0.5 ? clamp((h - 0.3) / 2.6, 0.0, 1.0) : clamp((fy - 0.25) / 0.53, 0.0, 1.0);
		lamp_k = k;
	} else if (style < 0.5) {
		// Panel block: seams every floor and every two bays, windows.
		float fy = fract(h / 2.8);
		float bx = fract(u / 3.2);
		float seam = (1.0 - smoothstep(0.0, 0.03, fy)) + (1.0 - smoothstep(0.0, 0.02, fract(u / 6.4)));
		float cell = hash(vec2(floor(u / 3.2), floor(h / 2.8)) + floor(wp.xz / 61.0));
		float win = box(bx, 0.2, 0.8) * box(fy, 0.32, 0.8) * wall * step(1.0, h);
		c = base * (1.0 - 0.1 * clamp(seam, 0.0, 1.0) * wall);
		vec3 glass = glass_color + vec3(0.08, 0.08, 0.06) * cell;
		c = mix(c, glass, win);
		rough = mix(0.88, 0.12, win);
		spec = mix(0.3, 0.65, win);
		emit = win * step(0.6, cell) * night_lights;
		pane = win;
		pane_t = clamp((fy - 0.32) / 0.48, 0.0, 1.0);
		lamp_k = cell;
	} else if (style < 0.6) {
		// Corrugated metal roof: ribs across the slope direction.
		float along = abs(wn.x) > abs(wn.z) ? wp.z : wp.x;
		float rib = smoothstep(0.3, 0.5, abs(fract(along / 0.2) - 0.5));
		float stain = hash(floor(wp.xz * 0.5)) * 0.08;
		c = base * (0.85 + 0.15 * rib) * (1.0 - stain);
		rough = 0.45;
		spec = 0.55;
		metal = 0.5;
	} else if (style < 0.7) {
		c = base;
	} else if (style < 0.8) {
		c = glass_color * 1.4 + base * 0.15;
		rough = 0.08;
		spec = 0.8;
	} else if (style < 0.9) {
		// Glazed tiles: a fine grid of grout lines.
		vec2 g = vec2(u, h) / 0.22;
		float grout = (1.0 - smoothstep(0.0, 0.08, abs(fract(g.x) - 0.5) * 2.0 - 0.9))
				+ (1.0 - smoothstep(0.0, 0.08, abs(fract(g.y) - 0.5) * 2.0 - 0.9));
		float k = hash(floor(g));
		c = base * (0.9 + 0.2 * k);
		c = mix(c, vec3(0.85), clamp(grout, 0.0, 1.0) * 0.35);
		rough = 0.25;
		spec = 0.6;
	} else {
		float stripe = step(0.5, fract(u / 0.6));
		c = mix(base, base * 0.75 + vec3(0.2), stripe * 0.6);
		rough = 0.95;
		spec = 0.15;
	}
	vec3 e = vec3(1.0, 0.85, 0.6) * emit * 1.6;
	if (v2 > 0.5) {
		// The foot of the walls: rain splash and the ground's occlusion.
		c *= mix(1.0, mix(0.74, 1.0, smoothstep(0.0, 1.3, h)), wall);
		// Panes by day: the sky's glint at their top (the shader samples no
		// reflection on a phone, and the glass read as flat blue-black).
		c += vec3(0.07, 0.1, 0.14) * pane * pane_t * pane_t * (1.0 - night_lights);
		// Lit rooms: warm or cool lamps, the ceiling lit more than the sill.
		float hk = fract(lamp_k * 5.17);
		ecol = mix(vec3(1.0, 0.78, 0.5), vec3(0.82, 0.88, 1.0), step(0.7, hk));
		ecol = mix(ecol, vec3(1.0, 0.62, 0.36), step(hk, 0.2));
		e = ecol * emit * mix(0.55, 1.25, pane_t) * (0.75 + 0.5 * fract(lamp_k * 3.7));
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	EMISSION = e;
}
