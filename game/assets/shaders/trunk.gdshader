// Tree trunks (TreeKit): bark, and on the trees along streets and roads the
// lime wash on the lower metre (instance colour red = 1), as the towns and
// villages paint them every spring.
shader_type spatial;
render_mode diffuse_burley;

varying float height;
varying float wash;

void vertex() {
	// The trunk mesh is 3 m tall round its middle; the instance scales it.
	height = (VERTEX.y + 1.5) * length(MODEL_MATRIX[1].xyz);
	wash = COLOR.r;
}

void fragment() {
	vec3 bark = vec3(0.33, 0.26, 0.19);
	float band = wash * (1.0 - smoothstep(1.08, 1.16, height));
	ALBEDO = mix(bark, vec3(0.88, 0.88, 0.85), band);
	ROUGHNESS = 0.95;
}
