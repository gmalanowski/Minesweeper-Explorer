shader_type spatial;
uniform int room = 0;
varying vec2 pos;
void vertex(){ pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
float stripe(float x, float period, float width) {
	float d = abs(fract(x / period + 0.5) - 0.5) * period;
	return 1.0 - smoothstep(width, width + max(fwidth(x), 0.004), d);
}
void fragment() {
	vec2 p = pos;
	vec3 base = vec3(0.105,0.075,0.050);
	float detail = 0.0;
	if (room == 0 || room == 2) {
		p = mat2(vec2(0.8,0.6),vec2(-0.6,0.8))*p;
		p.x += mod(floor(p.y/0.42),2.0) * 1.28;
		float joint = max(stripe(p.y,0.42,0.008),stripe(p.x,2.56,0.009));
		base *= 0.92 + 0.08*sin(floor(p.y/0.42)*17.0) + 0.04*sin(p.y*72.0+sin(p.x*2.4));
		base *= 1.0-0.42*joint;
		if(room==2) base *= vec3(0.85,0.91,0.95);
	} else if (room == 1) {
		base = vec3(0.055,0.106,0.092);
		detail = stripe(sin(p.x*0.66)+cos(p.y*0.82)+sin((p.x+p.y)*0.63),0.25,0.012)*0.14;
	} else if (room == 3) {
		base = vec3(0.087,0.103,0.106);
		base *= 1.0-0.32*max(stripe(p.x,2.8,0.017),stripe(p.y,2.8,0.017));
		float border = stripe(abs(p.y)-4.15,11.0,0.10);
		base = mix(base,vec3(0.38,0.236,0.071),border*step(0.45,fract((p.x+p.y)*1.45)));
	} else {
		base = vec3(0.039,0.067,0.105);
		detail = 0.17*stripe(length(p),1.52,0.012) + 0.09*max(stripe(p.x,2.8,0.008),stripe(p.y,2.8,0.008));
	}
	ALBEDO = base + detail*vec3(0.41,0.53,0.47);
	ROUGHNESS = 0.85;
}
