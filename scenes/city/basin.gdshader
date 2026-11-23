shader_type spatial;
varying vec2 basin_position;
void vertex() {
	basin_position = VERTEX.xz;
}
void fragment() {
	float radius = length(basin_position);
	float ripple = sin(radius * 20.0 - TIME * 2.2 + 0.4 * sin(basin_position.x * 4.0 + TIME));
	float crest = smoothstep(0.68, 0.99, ripple) * (1.0 - smoothstep(0.03, 0.17, fwidth(radius)));
	ALBEDO = mix(vec3(0.027, 0.16, 0.18), vec3(0.18, 0.45, 0.42), crest * 0.65);
	ROUGHNESS = 0.26;
	METALLIC = 0.28;
}
