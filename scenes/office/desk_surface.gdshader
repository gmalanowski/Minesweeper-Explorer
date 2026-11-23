shader_type spatial;

uniform vec2 grid_half = vec2(2.16);
uniform vec4 walnut : source_color = vec4(0.38, 0.235, 0.15, 1.0);
uniform vec4 leather : source_color = vec4(0.115, 0.245, 0.235, 1.0);
uniform vec4 ink : source_color = vec4(0.66, 0.55, 0.36, 1.0);
varying vec3 local_pos;
varying vec3 face;

void vertex() {
	local_pos = VERTEX;
	face = NORMAL;
}

float rounded_rect(vec2 point, vec2 half_size, float radius) {
	vec2 d = abs(point) - half_size + radius;
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - radius;
}

void fragment() {
	vec2 p = local_pos.xz;
	float plank = floor(p.y / 0.53);
	float wave = sin(p.x * 1.6 + sin(p.y * 4.1) + plank * 2.4);
	float fibre = sin(p.y * 103.0 + 2.2 * wave + sin(p.x * 0.7 + p.y * 8.0));
	float grain = 0.82 + 0.09 * wave + 0.09 * fibre / (1.0 + fwidth(p.y) * 120.0);
	float seam = smoothstep(0.0, max(fwidth(p.y) * 2.0, 0.004), abs(fract(p.y / 0.53 + 0.5) - 0.5) * 0.53);
	vec3 wood = walnut.rgb * grain * mix(0.64, 1.0, seam);
	vec2 mat_half = grid_half + vec2(0.39);
	float edge = rounded_rect(p, mat_half, 0.13);
	float aa = max(fwidth(edge), 0.001);
	float top = step(0.5, face.y);
	float mat = (1.0 - smoothstep(-aa, aa, edge)) * top;
	float tooling = 1.0 - smoothstep(0.006, 0.006 + aa, min(abs(edge + 0.047), abs(edge + 0.075)));
	vec2 from_grid = abs(p) - grid_half;
	bool side = from_grid.x > from_grid.y;
	float along = side ? p.y : p.x;
	float reach = max(from_grid.x, from_grid.y);
	float at_tick = abs(fract(along / 0.36 + 0.5) - 0.5) * 0.36;
	float tick = (1.0 - smoothstep(0.006, 0.006 + max(fwidth(along), 0.001), at_tick))
	           * smoothstep(0.067, 0.078, reach) * (1.0 - smoothstep(0.13, 0.145, reach));
	vec3 felt = mix(leather.rgb, ink.rgb, max(tooling * 0.76, tick * 0.65));
	ALBEDO = mix(wood, felt, mat);
	ROUGHNESS = mix(0.57, 0.88, mat);
}
