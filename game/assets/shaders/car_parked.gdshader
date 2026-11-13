// Parked cars in the car park and the other participants' cars on the
// avtodrom (pipeline/blender/build_parked_car.py), and the traffic's far
// models (pipeline/vehicles/build_npc.py): one surface per car model, the
// look baked into the vertex colour.
//   COLOR.rgb = surface colour (linear; the paint is white), COLOR.a = kind:
//   1 paint, 0.5 glass, 0 trim
//   UV (look_uv, build_npc.py): x = paint weight, y = glass weight, set per
//   face corner, so a triangle across a border (paint / glass / trim) blends
//   all three exactly. Those files also mark the white lamps (alpha 0.25,
//   flat per face): with `lamps` they glow, and so does red glass (the
//   evening, night and rain: the far cars' head and tail lamps). Without it (older files) the weights come from the
//   alpha, which cannot tell a paint / trim border from glass: such borders
//   showed as untinted white blotches.
//   INSTANCE_CUSTOM.rgb = this car's paint colour (linear) for MultiMeshes;
//   `paint_color` for single cars (use_instance = false). The instance colour
//   must be white (it multiplies COLOR).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform bool use_instance = true;
uniform bool look_uv = false;
uniform float lamps = 0.0;
uniform vec3 paint_color : source_color = vec3(0.9);
// 1 = solid; below 1 the car dissolves in a screen-space dither (the other
// participants appearing and leaving the route) without alpha blending.
uniform float fade = 1.0;

varying vec3 paint;

void vertex() {
	paint = use_instance ? INSTANCE_CUSTOM.rgb : paint_color;
}

void fragment() {
	if (fade < 0.999) {
		float d = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
		if (d > fade) {
			discard;
		}
	}
	float is_paint;
	float is_glass;
	if (look_uv) {
		is_paint = clamp(UV.x, 0.0, 1.0);
		is_glass = clamp(UV.y, 0.0, 1.0);
	} else {
		is_paint = clamp(COLOR.a * 2.0 - 1.0, 0.0, 1.0);
		is_glass = clamp(1.0 - abs(COLOR.a - 0.5) * 4.0, 0.0, 1.0);
	}
	// The paint's white share of the colour takes the paint colour.
	vec3 base = max(COLOR.rgb - is_paint * (vec3(1.0) - paint), vec3(0.0));
	// Windows (the dark "glass"; the lamps' glass is light and keeps its
	// colour): the sky reflection held down at every angle (a mirror-smooth
	// dark surface reflects the bright sky almost white at a grazing view:
	// the bus's side windows read white): rougher, little specular, and the
	// ambient / reflected light cut by the occlusion.
	float win = is_glass * (1.0 - smoothstep(0.12, 0.3, max(base.r, max(base.g, base.b))));
	ALBEDO = base;
	ROUGHNESS = mix(mix(0.6, 0.06, is_glass), 0.3, is_paint) + 0.16 * win;
	METALLIC = 0.04 * is_paint;
	SPECULAR = mix(0.4, 0.5, max(is_glass, is_paint)) - 0.25 * win;
	AO = 1.0 - 0.6 * win;
	AO_LIGHT_AFFECT = 0.0;
	if (look_uv && lamps > 0.0) {
		float white = 1.0 - clamp(abs(COLOR.a - 0.25) * 8.0, 0.0, 1.0);
		float red = is_glass * step(COLOR.g * 3.0 + 0.02, COLOR.r);
		EMISSION = lamps * (white * vec3(1.0, 0.95, 0.85) * 2.5 + red * vec3(1.0, 0.04, 0.03) * 2.0);
	}
	CLEARCOAT = 0.85 * is_paint;
	CLEARCOAT_ROUGHNESS = 0.1;
}
