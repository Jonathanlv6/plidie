shader_type canvas_item;
render_mode blend_add;
// Flames for the kill floor. UV (0,0) is the top left of the quad.
uniform float aspect = 3.6;                          // Width divided by height
uniform float level : hint_range(0.0, 1.0) = 0.45;   // Height of the coal bed, from the bottom
uniform float heat : hint_range(0.0, 1.0) = 0.3;     // 0 banked coals, 1 roaring

float h21(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fb(vec2 p) { return vn(p) * 0.55 + vn(p * 2.1 + 5.0) * 0.28 + vn(p * 4.3 + 9.0) * 0.17; }

void fragment() {
	vec2 q = vec2(UV.x * aspect, 1.0 - UV.y);
	float t = mod(TIME, 600.0);
	float speed = 0.45 + 0.9 * heat;
	vec2 fp = vec2(q.x * 4.2 + 0.35 * sin(q.y * 7.0 + t * 1.3), q.y * 2.6 - t * speed);
	float n = fb(fp + 0.8 * fb(fp * 0.7 - vec2(0.0, t * 0.3)));
	float above = (q.y - level * 0.62) / (0.14 + 0.36 * heat);
	float flame = smoothstep(0.0, 0.42, n * 1.25 - max(above, 0.0) - 0.22) * step(0.0, q.y);
	// Coal bed: glowing cracks between dark lumps
	vec2 cp = q * vec2(5.0, 6.5);
	float lump = fb(cp * 1.4);
	float pulse = 0.75 + 0.25 * sin(t * 0.9 + lump * 14.0);
	float bed = smoothstep(level * 0.62 + 0.05, level * 0.62 - 0.12, q.y + 0.08 * (lump - 0.5));
	float coal = bed * smoothstep(0.50, 0.32, abs(lump - 0.5) * 3.2) * pulse;
	vec3 col = mix(vec3(0.85, 0.10, 0.01), vec3(1.0, 0.46, 0.07), smoothstep(0.15, 0.6, flame));
	col = mix(col, vec3(1.0, 0.86, 0.45), smoothstep(0.80, 1.0, flame) * smoothstep(0.55, 0.85, n) * (0.3 + 0.6 * heat));
	vec3 o = col * flame * (0.32 + 0.38 * heat) * mix(0.45, 1.0, n) + vec3(1.0, 0.25, 0.03) * coal * (0.45 + 0.55 * heat);
	// Embers
	vec2 ep = vec2(q.x * 9.0, q.y * 5.0 - t * (0.9 + heat));
	vec2 ei = floor(ep);
	float er = h21(ei);
	vec2 ec = fract(ep) - vec2(0.5 + 0.3 * sin(t * 2.0 + er * 30.0), 0.5);
	o += vec3(1.0, 0.55, 0.15) * smoothstep(0.07, 0.0, length(ec * vec2(1.0, 1.7))) * step(0.90 - 0.25 * heat, er) * (1.0 - q.y);
	o += vec3(1.0, 0.24, 0.04) * 0.22 * (0.4 + heat) * pow(1.0 - q.y, 2.0);
	float side = smoothstep(0.0, 0.03, UV.x) * smoothstep(1.0, 0.97, UV.x);
	COLOR = vec4(o * smoothstep(1.0, 0.75, q.y) * side, 1.0) * COLOR.a;
}
