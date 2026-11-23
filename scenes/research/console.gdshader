shader_type spatial;

uniform vec2 grid_half = vec2(3.6);
uniform vec4 housing : source_color = vec4(0.18, 0.25, 0.31, 1.0);
uniform vec4 enamel : source_color = vec4(0.11, 0.21, 0.25, 1.0);
uniform vec4 scale_ink : source_color = vec4(0.48, 0.83, 0.79, 1.0);
varying vec3 p;
varying float top_face;

void vertex() {
	p = VERTEX;
	top_face = NORMAL.y;
}

void fragment() {
	vec2 d = abs(p.xz) - grid_half;
	float edge = max(d.x, d.y);
	float along = d.x > d.y ? p.z : p.x;
	float tick = abs(fract(along / 0.36 + 0.5) - 0.5) * 0.36;
	float aa = max(fwidth(edge), 0.001);
	float ticks = (1.0 - smoothstep(0.007, 0.007 + fwidth(along), tick)) * step(0.10, edge) * step(edge, 0.21);
	float border = 1.0 - smoothstep(0.012, 0.012 + aa, abs(edge - 0.27));
	float trim = max(ticks, border) * step(0.5, top_face);
	vec3 surface = mix(enamel.rgb, housing.rgb, smoothstep(0.33, 0.35, edge));
	ALBEDO = mix(surface, scale_ink.rgb, trim);
	EMISSION = scale_ink.rgb * trim * 0.14;
	METALLIC = 0.25;
	ROUGHNESS = 0.58;
}
