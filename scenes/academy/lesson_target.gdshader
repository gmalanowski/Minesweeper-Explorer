shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

void fragment() {
	// Four open corners leave the number and the flag readable from above.
	vec2 p = abs(UV - vec2(0.5));
	float outside = max(p.x, p.y);
	float arm = min(p.x, p.y);
	float aa = max(fwidth(outside), 0.003);
	float edge = smoothstep(0.37 - aa, 0.37 + aa, outside)
	           * (1.0 - smoothstep(0.46 - aa, 0.46 + aa, outside));
	ALPHA = edge * smoothstep(0.16 - aa, 0.16 + aa, arm);
	ALBEDO = vec3(0.10, 0.95, 0.91);
}
