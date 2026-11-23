shader_type spatial;

uniform vec4 stone : source_color = vec4(0.53, 0.55, 0.53, 1.0);
uniform vec4 grout : source_color = vec4(0.34, 0.37, 0.37, 1.0);
varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 course = ground / vec2(1.08, 0.58);
	course.x += 0.5 * mod(floor(course.y), 2.0);
	vec2 slab = floor(course);
	vec2 edge = min(fract(course), 1.0 - fract(course)) * vec2(1.08, 0.58);
	// Keep narrow joints legible close to the entrance and quiet at a distance.
	vec2 aa = max(fwidth(ground), vec2(0.001));
	vec2 body = smoothstep(vec2(0.006) - aa, vec2(0.010) + aa, edge);
	float tone = fract(sin(dot(slab, vec2(13.7, 23.1))) * 719.7);
	float show_detail = 1.0 - smoothstep(0.08, 0.30, max(aa.x, aa.y));
	vec3 paving = stone.rgb * (0.94 + 0.12 * tone * show_detail);
	float border = 1.0 - smoothstep(0.05, 0.05 + aa.y, abs(ground.y + 1.05));
	paving *= 1.0 - border * 0.23;
	ALBEDO = mix(paving, grout.rgb, (1.0 - body.x * body.y) * show_detail);
	ROUGHNESS = 0.9;
}
