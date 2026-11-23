shader_type spatial;
uniform vec4 masonry : source_color;
varying vec3 p;
varying vec3 face;
void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
void fragment() {
	vec2 grid = vec2(abs(face.x) > 0.5 ? p.z : p.x, p.y) / vec2(1.24, 1.46);
	vec2 uv = abs(fract(grid) - 0.5);
	vec2 inset = 1.0 - smoothstep(vec2(0.18, 0.21), vec2(0.18, 0.21) + fwidth(grid), uv);
	float window = inset.x * inset.y * (1.0 - step(0.5, abs(face.y))) * step(1.0, p.y);
	float lit = step(0.72, fract(sin(dot(floor(grid), vec2(28.3, 53.7))) * 481.73));
	ALBEDO = mix(masonry.rgb, mix(masonry.rgb * 0.32, vec3(0.7, 0.38, 0.17), lit), window);
	EMISSION = vec3(0.36, 0.18, 0.06) * lit * window;
	ROUGHNESS = 0.9;
}
