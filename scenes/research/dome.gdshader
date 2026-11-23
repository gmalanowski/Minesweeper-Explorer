shader_type spatial;

uniform vec4 enamel : source_color = vec4(0.49, 0.69, 0.72, 1.0);
uniform vec4 brass : source_color = vec4(0.80, 0.62, 0.36, 1.0);
varying vec3 shell_normal;

void vertex() {
	shell_normal = NORMAL;
}

void fragment() {
	vec3 n = normalize(shell_normal);
	float opening = abs(n.x);
	if (opening < 0.17 && n.z > -0.35) {
		discard;
	}
	float longitude = atan(n.x, n.z);
	float sectors = abs(sin(longitude * 8.0));
	float rib = 1.0 - smoothstep(0.035, 0.09 + fwidth(sectors), sectors);
	float band = 1.0 - smoothstep(0.009, 0.015 + fwidth(n.y), abs(n.y - 0.52));
	float lip = (1.0 - smoothstep(0.18, 0.21, opening)) * step(-0.35, n.z);
	ALBEDO = mix(enamel.rgb * (0.92 + 0.08 * cos(longitude * 16.0)), brass.rgb, max(max(rib, band) * 0.75, lip));
	METALLIC = 0.34;
	ROUGHNESS = 0.45;
}
