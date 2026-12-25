shader_type canvas_item;
// Cartoon flames: flat orange, yellow and pale bands, solid at the bottom.
uniform float aspect = 12.0;   // Width divided by height
uniform float heat : hint_range(0.0, 1.0) = 0.0;   // 1 leaps higher, for a moment

float hash(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float band(float v, float edge) { float w = fwidth(v); return smoothstep(edge - w, edge + w, v); }

void fragment() {
	vec2 q = vec2(UV.x * aspect, 1.0 - UV.y);
	float t = mod(TIME, 600.0);
	float n = noise(vec2(q.x * 2.6, q.y * 1.6 - t * 1.7)) * 0.65 + noise(vec2(q.x * 5.4 + 7.0, q.y * 2.6 - t * 2.6)) * 0.35;
	float v = n * (0.85 + 0.5 * heat) + 0.62 - q.y * 1.35;
	vec3 col = mix(vec3(0.93, 0.24, 0.05), vec3(1.0, 0.50, 0.06), band(v, 0.56));
	col = mix(col, vec3(1.0, 0.78, 0.14), band(v, 0.80));
	col = mix(col, vec3(1.0, 0.95, 0.55), band(v, 1.04));
	COLOR = vec4(col, band(v, 0.36));
}
