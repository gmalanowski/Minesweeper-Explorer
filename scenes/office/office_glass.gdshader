shader_type spatial;

uniform float occupied : hint_range(0.0, 1.0) = 0.0;
uniform float restored : hint_range(0.0, 1.0) = 0.0;
uniform vec4 pane : source_color = vec4(0.12, 0.28, 0.33, 1.0);
uniform vec4 reflection : source_color = vec4(0.33, 0.53, 0.55, 1.0);
uniform vec4 warm : source_color = vec4(0.91, 0.73, 0.44, 1.0);
uniform vec4 frame : source_color = vec4(0.16, 0.21, 0.22, 1.0);

varying vec3 local_pos;
varying vec3 face;

void vertex() {
	local_pos = VERTEX;
	face = NORMAL;
}

void fragment() {
	float around = abs(face.x) > 0.5 ? local_pos.z : local_pos.x;
	vec2 grid = vec2(around / 0.53 + 0.5, local_pos.y / 0.62 + 0.5);
	vec2 cell = floor(grid);
	vec2 uv = fract(grid);
	vec2 edge = min(uv, 1.0 - uv);
	vec2 aa = max(fwidth(grid), vec2(0.001));
	float glass = smoothstep(0.025, 0.025 + aa.x, edge.x)
	            * smoothstep(0.070, 0.070 + aa.y, edge.y);
	float lit = step(0.55, fract(sin(dot(cell + face.xz * 2.3, vec2(31.13, 19.71))) * 4375.3)) * occupied;
	lit = mix(lit, 1.0, restored * 0.93);
	float reflected = smoothstep(-0.5, 1.8, local_pos.y * 0.32 + around * 0.22 + uv.y * 0.45);
	vec3 cool = mix(pane.rgb, reflection.rgb, 0.20 + 0.66 * reflected);
	// A few office windows show a lowered blind and a warm ceiling light.
	float blind = smoothstep(0.61, 0.61 + aa.y, uv.y);
	vec3 interior = warm.rgb * (0.67 + 0.19 * uv.y - 0.25 * blind);
	ALBEDO = mix(frame.rgb, mix(cool, interior, lit), glass);
	ROUGHNESS = mix(0.56, 0.32, glass);
	METALLIC = 0.13;
	EMISSION = glass * lit * warm.rgb * (0.30 + restored * 1.05);
}
