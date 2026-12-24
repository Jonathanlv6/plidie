shader_type canvas_item;
// One orb on a flat quad: a ray-traced sphere, a base material and one of 16 finishes.
// All patterns are evaluated on the 3D surface point, so they roll without seams.
// Work is done in linear light and converted to sRGB at the end.
// The studio lighting matches the one in tools/art/lib.py, so orbs sit with the sprites.

uniform int base_material = 0;       // 0 brass, 1 steel, 2 glass
uniform int finish = 0;              // Same order as OrbFinishes.IDS
uniform int chase = 0;               // Variant for named pattern seeds, 0 = none
uniform vec3 seed_offset = vec3(0.0);
uniform vec4 seed_rand = vec4(0.5);  // Four seed values in 0..1
uniform float wear : hint_range(0.0, 1.0) = 0.05;
uniform vec4 roll = vec4(0.0, 0.0, 0.0, 1.0);
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform float quad_scale = 1.08;     // Quad size divided by orb size
uniform bool cracks = true;

struct Surf { vec3 col; float metal; float rough; vec3 emit; float h; float alpha; vec3 rim; };

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}
float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}
float noise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x),
			mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x),
			mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) {
	float v = 0.0, a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * noise(p); p = p * 2.03 + vec3(13.1, 7.7, 5.3); a *= 0.5; }
	return v / 0.9375;
}
// Distance to the nearest cell wall (x), and a random number for the cell (y).
vec2 cells(vec3 p) {
	vec3 n = floor(p), f = fract(p);
	float f1 = 8.0, f2 = 8.0, id = 0.0;
	for (int k = -1; k <= 1; k++) for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec3 g = vec3(float(i), float(j), float(k));
		vec3 r = g + hash33(n + g) - f;
		float d = dot(r, r);
		if (d < f1) { f2 = f1; f1 = d; id = hash13(n + g + 7.0); } else if (d < f2) { f2 = d; }
	}
	return vec2(sqrt(f2) - sqrt(f1), id);
}
vec3 qrot(vec3 v, vec4 q) { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
vec3 film(float path) { return 0.5 + 0.5 * cos(2.0 * PI * path / vec3(0.650, 0.530, 0.450)); }
vec3 ramp4(float t, vec3 a, vec3 b, vec3 c, vec3 d) {
	t = clamp(t, 0.0, 1.0) * 3.0;
	return mix(mix(a, b, smoothstep(0.0, 1.0, t)), mix(c, d, smoothstep(2.0, 3.0, t)), smoothstep(1.0, 2.0, t));
}

// Studio: warm lamp top left, cool fill right, furnace below.
vec3 studio(vec3 d, float rough) {
	float s = rough * 0.35;
	vec3 c = vec3(0.07, 0.075, 0.085) + vec3(0.10, 0.095, 0.085) * smoothstep(-0.2, 1.0, d.y);
	c += vec3(1.0, 0.86, 0.66) * 1.5 * smoothstep(0.60 - s, 0.97 + s, dot(d, normalize(vec3(-0.5, 0.7, 0.55))));
	c += vec3(1.0, 0.93, 0.82) * 0.35 * smoothstep(0.45, 1.0, d.z);
	c += vec3(0.62, 0.76, 1.0) * 0.75 * smoothstep(0.72 - s, 1.0 + s, dot(d, normalize(vec3(0.9, 0.1, 0.35))));
	c += vec3(1.0, 0.42, 0.16) * 0.75 * smoothstep(0.70 - s, 1.0 + s, dot(d, normalize(vec3(0.1, -0.95, 0.3))));
	// Crisp lamp window, only visible on polished surfaces.
	vec2 w = vec2(dot(d, normalize(vec3(0.82, 0.57, 0.0))), dot(d, normalize(vec3(0.32, -0.46, 0.83))) - 0.15);
	vec2 e = smoothstep(vec2(0.24 + s), vec2(0.18 - s * 0.5), abs(w - vec2(0.0, 0.05)));
	c += vec3(1.0, 0.94, 0.82) * 3.2 * e.x * e.y * step(0.0, d.y) * (1.0 - smoothstep(0.1, 0.55, rough));
	return c;
}

Surf base_surface(vec3 P) {
	Surf s;
	s.emit = vec3(0.0); s.h = 0.0; s.alpha = 1.0; s.rim = vec3(1.0, 0.80, 0.50);
	if (base_material == 0) {
		s.col = vec3(0.72, 0.45, 0.14); s.metal = 1.0; s.rough = 0.22;
	} else if (base_material == 1) {
		s.col = vec3(0.56, 0.59, 0.64); s.metal = 1.0; s.rough = 0.12; s.rim = vec3(0.75, 0.86, 1.0);
	} else {
		s.col = vec3(0.05, 0.17, 0.18); s.metal = 0.0; s.rough = 0.05; s.alpha = 0.50; s.rim = vec3(0.62, 1.0, 0.95);
	}
	return s;
}

void apply_finish(inout Surf s, vec3 P, vec3 N, vec3 Vo, float px) {
	vec3 S = P + seed_offset;
	float ndv = N.z;
	if (finish != 0) s.alpha = max(s.alpha, 0.94);
	if (finish == 0) { // Mill-scale raw: lathe lines, or etched rings on glass
		float a = dot(P, normalize(seed_rand.xyz - 0.5 + vec3(0.001)));
		if (base_material == 2) {
			float ring = smoothstep(0.035, 0.015, abs(abs(a) - 0.42)) + smoothstep(0.03, 0.012, abs(a));
			s.col += vec3(0.35, 0.55, 0.52) * ring * 0.8; s.alpha = min(1.0, s.alpha + ring * 0.3);
			float bub = cells(P * 3.0 + seed_offset).x;
			s.col += vec3(0.06, 0.12, 0.12) * bub;
		} else {
			float line = noise(vec3(a * 46.0, seed_offset.xy));
			s.h = line * 0.010;
			s.col *= 0.80 + 0.28 * line;
			float band = smoothstep(0.05, 0.035, abs(a));
			s.col = mix(s.col, s.col * 0.35, band * 0.75);
			s.h -= band * 0.03;
			s.rough += 0.08 * line;
		}
	} else if (finish == 1) { // Thermal burn
		float t = 0.5 + 0.5 * dot(P, normalize(seed_rand.xyz - 0.5)) + 0.16 * (fbm(S * 2.0) - 0.5);
		if (chase == 1) t = 0.70 + 0.10 * (fbm(S * 2.0) - 0.5);
		vec3 c = mix(lin(vec3(0.80, 0.80, 0.78)), lin(vec3(0.93, 0.80, 0.45)), smoothstep(0.10, 0.32, t));
		c = mix(c, lin(vec3(0.78, 0.45, 0.22)), smoothstep(0.32, 0.46, t));
		c = mix(c, lin(vec3(0.52, 0.20, 0.55)), smoothstep(0.44, 0.58, t));
		c = mix(c, lin(vec3(0.13, 0.32, 0.88)), smoothstep(0.56, 0.70, t));
		c = mix(c, lin(vec3(0.38, 0.55, 0.66)), smoothstep(0.80, 0.98, t));
		s.col = c; s.metal = 1.0; s.rough = 0.20;
	} else if (finish == 2) { // Oxide verdigris: more wear, more green
		float n = fbm(S * 3.2);
		float m = smoothstep(0.62 - wear * 0.55, 0.74 - wear * 0.45, n);
		vec3 g = mix(lin(vec3(0.16, 0.42, 0.36)), lin(vec3(0.42, 0.80, 0.66)), smoothstep(0.35, 0.75, fbm(S * 7.0)));
		s.col = mix(lin(vec3(0.72, 0.43, 0.26)), g, m);
		s.metal = 1.0 - m; s.rough = mix(0.28, 0.78, m); s.h = m * 0.05 + 0.02 * n * m;
	} else if (finish == 3) { // Anodized patina: the seed is the voltage
		float path = mix(0.20, 1.25, seed_rand.w) + 0.10 * (fbm(S * 1.4) - 0.5) + 0.07 * P.y;
		s.col = mix(vec3(0.42), film(path * (0.75 + 0.25 * ndv)), 0.85) * 0.75;
		s.metal = 1.0; s.rough = 0.30;
	} else if (finish == 4) { // Damascus
		float f = fbm(S * 2.2);
		float w = chase == 1 ? length(P.xy) * 15.0 + f : dot(P, normalize(seed_rand.xyz - 0.5)) * 11.0 + f * 9.0;
		float b = smoothstep(-0.25, 0.25, sin(w * 2.0));
		s.col = mix(vec3(0.045, 0.048, 0.055), vec3(0.60, 0.62, 0.65), b);
		s.metal = 1.0; s.rough = mix(0.48, 0.20, b); s.h = b * 0.022;
	} else if (finish == 5) { // Widmanstatten: crossing crystal lamellae
		float best = 0.0, tone = 0.0;
		for (int i = 0; i < 4; i++) {
			float a = float(i) * 2.0944;
			vec3 d = i == 3 ? vec3(0.0, 1.0, 0.0) : vec3(0.943 * cos(a), -0.333, 0.943 * sin(a));
			float u = dot(P, d) * 9.0 + seed_offset[i % 3] + float(i) * 1.7;
			float id = floor(u);
			float k = hash13(vec3(id, float(i) * 3.0, seed_offset.x));
			float along = noise(P * 2.6 + vec3(id * 3.1, float(i) * 5.0, 0.0));
			if (along * k > best) { best = along * k; tone = fract(k * 7.0) * 0.75 + 0.25 * smoothstep(0.0, 0.15, fract(u)); 
				tone *= 0.6 + 0.6 * abs(dot(Vo, normalize(cross(d, vec3(0.3, 0.5, 0.8))))); }
		}
		s.col = mix(vec3(0.14, 0.145, 0.16), vec3(0.72, 0.73, 0.76), tone);
		s.metal = 1.0; s.rough = 0.26; s.h = tone * 0.02;
	} else if (finish == 6) { // Obsidian: shell ripples, embers open with wear
		vec2 c = cells(P * 1.7 + seed_offset);
		float rip = sin(c.x * 34.0 + c.y * 20.0);
		s.col = vec3(0.012, 0.011, 0.016); s.metal = 0.0; s.rough = 0.06; s.h = rip * 0.012 * (0.4 + wear);
		float open = smoothstep(0.03 + 0.10 * wear, 0.0, c.x) * smoothstep(0.15, 0.6, wear);
		s.emit = mix(vec3(1.0, 0.22, 0.03), vec3(1.0, 0.65, 0.25), open) * open * 1.3;
		s.rim = lin(vec3(0.90, 0.73, 0.31));
	} else if (finish == 7) { // Case hardened
		float n = fbm(S * 1.9) + 0.35 * (fbm(S * 5.5) - 0.5);
		float bias = (seed_rand.w - 0.5) * 0.16;
		if (chase == 1) bias = 0.42; else if (chase == 2) bias = 0.24; else if (chase == 3) bias = -0.02;
		n += bias;
		vec3 silver = lin(vec3(0.70, 0.70, 0.68)), gold = lin(vec3(0.90, 0.72, 0.36));
		vec3 plum = lin(vec3(0.47, 0.22, 0.50)), blue = lin(vec3(0.10, 0.42, 0.90)), cyan = lin(vec3(0.30, 0.72, 0.95));
		vec3 c = mix(silver, gold, smoothstep(0.26, 0.38, n));
		if (chase != 3) {
			c = mix(c, plum, smoothstep(0.46, 0.53, n));
			c = mix(c, blue, smoothstep(0.52, 0.59, n));
			c = mix(c, cyan, smoothstep(0.72, 0.95, n) * 0.7);
		}
		s.col = c; s.metal = 1.0; s.rough = 0.20;
	} else if (finish == 8) { // Anodized fade
		vec3 ax = normalize(vec3(cos(seed_rand.x * 6.283), 0.6 + seed_rand.y, sin(seed_rand.x * 6.283)));
		float cover = chase == 1 ? 0.24 : (chase == 2 ? 0.0 : mix(-0.10, 0.16, seed_rand.w));
		float t = dot(P, ax) * 0.5 + 0.5 + cover;
		vec3 c = mix(lin(vec3(0.82, 0.84, 0.88)), lin(vec3(0.42, 0.22, 0.88)), smoothstep(0.10, 0.28, t));
		c = mix(c, lin(vec3(0.91, 0.25, 0.60)), smoothstep(0.34, 0.60, t));
		if (chase != 2) c = mix(c, lin(vec3(1.0, 0.76, 0.24)), smoothstep(0.66, 0.92, t));
		s.col = c; s.metal = 1.0; s.rough = 0.09;
	} else if (finish == 9) { // Marble swirl
		vec3 q = vec3(fbm(S * 1.3), fbm(S * 1.3 + 4.1), fbm(S * 1.3 + 8.7));
		float m = fbm(P * 1.2 + seed_offset + 3.4 * q);
		float y = fbm(P * 1.4 + seed_offset * 0.7 + 2.6 * q.zxy);
		vec3 c = mix(lin(vec3(0.10, 0.30, 0.92)), lin(vec3(0.93, 0.12, 0.10)), smoothstep(0.44, 0.53, m));
		if (chase != 1) c = mix(c, lin(vec3(0.98, 0.78, 0.16)), smoothstep(0.55, 0.62, y));
		s.col = c; s.metal = 0.85; s.rough = 0.08;
	} else if (finish == 10) { // Kintsugi: veins widen with wear
		float d = cells(P * (chase == 1 ? 2.8 : 1.9) + seed_offset + 0.18 * fbm(S * 4.0)).x;
		float w = mix(0.025, 0.26, wear * wear);
		float g = smoothstep(w + 0.02, w, d);
		s.col = mix(vec3(0.020, 0.018, 0.020) * (0.7 + 0.8 * fbm(S * 6.0)), vec3(1.0, 0.62, 0.16), g);
		s.metal = g; s.rough = mix(0.55, 0.14, g); s.h = g * 0.045; s.rim = lin(vec3(0.90, 0.73, 0.31));
	} else if (finish == 11) { // Slag gilded: the crust chips off with wear
		float n = fbm(S * 3.0) * 0.7 + cells(P * 3.4 + seed_offset).y * 0.3;
		float g = smoothstep(0.0, 0.04, wear * 0.80 + 0.33 - n * 0.98);
		float ham = noise(S * 6.0);
		s.col = mix(vec3(0.016, 0.014, 0.013) * (0.4 + 1.6 * fbm(S * 9.0)), vec3(1.0, 0.63, 0.17), g);
		s.metal = g; s.rough = mix(0.80, 0.18, g); s.h = mix(0.07 + 0.05 * fbm(S * 9.0), ham * 0.05, g);
		s.rim = lin(vec3(0.90, 0.73, 0.31));
	} else if (finish == 12) { // Holofoil
		vec3 g = P * 7.0 + seed_offset;
		vec2 c = cells(g * 0.6);
		float ph = dot(P, vec3(1.7, 2.3, 1.1)) + 1.6 * dot(N.xy, vec2(0.8, 0.6)) + c.y * 0.9 + seed_rand.x;
		vec3 rb = 0.5 + 0.5 * cos(6.283 * (ph + vec3(0.0, 0.33, 0.67)));
		s.col = mix(vec3(0.55), rb, 0.72) * 0.85; s.emit = rb * rb * 0.08; s.metal = 1.0; s.rough = 0.16; s.h = c.y * 0.02;
	} else if (finish == 13) { // Bismuth hopper: square terraces
		vec3 g = P * 1.25 + seed_offset;
		vec3 id = floor(g);
		vec3 f = abs(fract(g) - 0.5) * 2.0;
		vec3 a = abs(P);
		float sq = a.x > a.y && a.x > a.z ? max(f.y, f.z) : (a.y > a.z ? max(f.x, f.z) : max(f.x, f.y));
		float st = floor(sq * 5.0);
		float edge = smoothstep(0.0, 0.18, fract(sq * 5.0));
		float path = 0.35 + 0.13 * st + 0.45 * hash13(id) + 0.12 * (1.0 - ndv);
		s.col = mix(vec3(0.34), film(path), 0.88) * mix(0.30, 1.0, edge);
		s.metal = 1.0; s.rough = 0.20; s.h = st * 0.035;
	} else if (finish == 14) { // Doppler: smoke inside a jewel
		vec3 D = P - Vo * 0.30;
		vec3 q = vec3(fbm(D * 1.6 + seed_offset), fbm(D * 1.6 + seed_offset + 3.7), fbm(D * 1.6 + seed_offset + 9.2));
		float m = smoothstep(0.34, 0.68, fbm(D * 1.5 + seed_offset + 2.4 * q));
		vec3 a = lin(vec3(0.05, 0.05, 0.10)), b = mix(lin(vec3(0.92, 0.18, 0.62)), lin(vec3(0.12, 0.45, 0.98)), smoothstep(0.35, 0.65, seed_rand.w));
		if (chase == 1) { a = vec3(0.006, 0.005, 0.012); b = lin(vec3(0.24, 0.16, 0.44)); }
		else if (chase == 2) { a = lin(vec3(0.45, 0.0, 0.05)); b = lin(vec3(0.95, 0.06, 0.14)); }
		else if (chase == 3) { a = lin(vec3(0.0, 0.12, 0.50)); b = lin(vec3(0.08, 0.38, 1.0)); }
		else if (chase == 4) { a = lin(vec3(0.0, 0.32, 0.16)); b = lin(vec3(0.06, 0.82, 0.42)); }
		s.col = mix(a, b, m); s.emit = s.col * 0.22 * ndv; s.metal = 0.55; s.rough = 0.05;
		s.rim = lin(vec3(0.70, 0.62, 1.0));
	} else { // Void glass
		float r = 1.0 - ndv;
		s.col = vec3(0.003, 0.002, 0.006); s.metal = 0.0; s.rough = 0.04;
		float star = chase == 1 ? 0.0 : smoothstep(0.965, 0.99, noise(S * 24.0)) * 0.6;
		vec3 lens = 0.5 + 0.5 * cos(6.283 * (r * 3.2 + vec3(0.0, 0.33, 0.67)));
		s.emit = (lens * 0.55 + vec3(0.25, 0.18, 0.55)) * smoothstep(0.26, 0.42, r) * smoothstep(0.66, 0.44, r) + star * vec3(0.7, 0.7, 1.0);
		s.rim = lin(vec3(0.70, 0.62, 1.0));
	}
}

// 0 peels, 1 tarnishes, 2 clouds, 3 looks better worn
int wear_class() {
	if (finish == 3 || finish == 8 || finish == 9 || finish == 12) return 0;
	if (finish == 13 || finish == 14 || finish == 15) return 2;
	if (finish == 2 || finish == 6 || finish == 10 || finish == 11) return 3;
	return 1;
}

void apply_wear(inout Surf s, vec3 P, Surf base) {
	vec3 S = P + seed_offset;
	int wc = wear_class();
	if (wear > 0.02 && wc != 3) {
		// Fine scuffs along two directions
		float sc = noise(vec3(dot(P, vec3(0.8, 0.6, 0.0)) * 60.0, dot(P, vec3(-0.6, 0.8, 0.0)) * 3.0, P.z * 3.0) + seed_offset);
		sc = max(sc, noise(vec3(dot(P, vec3(0.1, 0.5, 0.86)) * 70.0, P.x * 3.0, P.y * 3.0) + seed_offset.yzx));
		float amt = smoothstep(0.02, 0.6, wear);
		float line = smoothstep(0.90 - 0.18 * amt, 1.0 - 0.08 * amt, sc) * amt;
		s.rough = mix(s.rough, max(s.rough, 0.62), smoothstep(0.05, 1.0, wear));
		s.col = mix(s.col, s.col * 1.5 + 0.02, line * 0.5);
		s.h -= line * 0.012;
		float n = fbm(S * 4.3);
		if (wc == 0) {
			float peel = smoothstep(0.80 - wear * 0.50, 0.83 - wear * 0.50, n) * step(0.05, wear);
			s.col = mix(s.col, base.col * 0.7, peel); s.metal = mix(s.metal, base.metal, peel); s.h -= peel * 0.02;
		} else if (wc == 1) {
			float t = smoothstep(0.78 - wear * 0.62, 0.95 - wear * 0.45, n) * smoothstep(0.08, 0.8, wear);
			s.col = mix(s.col, s.col * 0.22 + vec3(0.012, 0.010, 0.008), t * 0.85);
			s.rough = mix(s.rough, 0.7, t);
		} else {
			float milk = smoothstep(0.45, 0.8, n) * wear;
			s.col = mix(s.col, vec3(0.35, 0.34, 0.40), milk); s.rough = mix(s.rough, 0.5, milk);
		}
	}
	if (cracks && wear > 0.35 && finish != 10 && finish != 6) {
		float k = smoothstep(0.35, 1.0, wear);
		float d = cells(P * 2.3 + seed_offset + 0.22 * noise(S * 5.0)).x;
		float w = mix(0.010, 0.050, k);
		float c = smoothstep(w + 0.02, w * 0.4, d) * mix(0.45, 1.0, k);
		bool glassy = base_material == 2 && finish == 0;
		s.col = mix(s.col, glassy ? vec3(0.55, 0.75, 0.74) : vec3(0.006), c);
		s.metal *= 1.0 - c; s.h -= c * 0.05;
		s.alpha = max(s.alpha, c * 0.9);
		s.emit += vec3(1.0, 0.30, 0.06) * c * smoothstep(0.80, 1.0, wear) * 0.9;
	}
}

Surf surface_at(vec2 q, vec4 inv, vec3 Vo, float px) {
	float r2 = min(dot(q, q), 0.999);
	vec3 N = vec3(q.x, -q.y, sqrt(1.0 - r2));
	vec3 P = qrot(N, inv);
	Surf base = base_surface(P);
	Surf s = base;
	apply_finish(s, P, N, Vo, px);
	apply_wear(s, P, base);
	return s;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * quad_scale;
	float r = length(p);
	float px = max(fwidth(p.x), 0.0001);            // One pixel, in orb radii
	float cover = clamp((1.0 - r) / px + 0.5, 0.0, 1.0);
	r = min(r, 0.9995);
	vec2 pc = p * (r / max(length(p), 0.0001));
	vec3 N = vec3(pc.x, -pc.y, sqrt(1.0 - r * r));
	vec4 inv = vec4(-roll.xyz, roll.w);
	vec3 Vo = qrot(vec3(0.0, 0.0, 1.0), inv);

	// Three samples a pixel apart give clean relief and also smooth the pattern edges.
	// The step points inward, so it never leaves the sphere.
	vec2 st = vec2(pc.x > 0.0 ? -px : px, pc.y > 0.0 ? -px : px) * 0.7;
	Surf s = surface_at(pc, inv, Vo, px);
	Surf sx = surface_at(pc + vec2(st.x, 0.0), inv, Vo, px);
	Surf sy = surface_at(pc + vec2(0.0, st.y), inv, Vo, px);
	vec2 g = vec2((sx.h - s.h) / st.x, -(sy.h - s.h) / st.y);
	g = clamp(g, vec2(-0.9), vec2(0.9)) * smoothstep(0.0, 0.45, N.z);
	s.col = (s.col + sx.col + sy.col) / 3.0;
	s.emit = (s.emit + sx.emit + sy.emit) / 3.0;
	s.metal = (s.metal + sx.metal + sy.metal) / 3.0;
	s.rough = (s.rough + sx.rough + sy.rough) / 3.0;
	s.alpha = (s.alpha + sx.alpha + sy.alpha) / 3.0;
	vec3 n = normalize(N - vec3(g, 0.0));

	vec3 L = normalize(vec3(-0.42, 0.58, 0.85));
	vec3 V = vec3(0.0, 0.0, 1.0);
	vec3 R = reflect(-V, n);
	float ndl = max(dot(n, L), 0.0);
	float fres = pow(1.0 - max(n.z, 0.0), 5.0);
	float rough = clamp(s.rough, 0.04, 0.95);
	vec3 f0 = mix(vec3(0.03), s.col, s.metal);
	vec3 F = f0 + (max(vec3(1.0 - rough), f0) - f0) * fres;
	vec3 env = studio(R, rough) * mix(1.75, 1.35, rough);
	env = mix(max(env - 0.55, vec3(0.0)) * 5.0 * (1.0 - rough), env, s.metal); // Glassy surfaces show only the lamps
	float gloss = 2.0 / (rough * rough * rough * rough + 0.0008) - 2.0;
	float spec = pow(max(dot(n, normalize(L + V)), 0.0), min(gloss, 900.0)) * mix(1.3, 0.12, sqrt(rough)) * (1.0 - 0.8 * rough);
	float hemi = 0.35 + 0.35 * n.y + 0.30 * n.z;
	vec3 diff = s.col * (1.0 - s.metal) * (ndl * vec3(1.0, 0.89, 0.72) * 1.25 + hemi * vec3(0.30, 0.32, 0.37));
	// Rough metal still needs a body tone, or it goes black at the edges
	diff += s.col * s.metal * (0.05 + 0.40 * ndl * rough);
	vec3 col = diff + F * env + vec3(1.0, 0.92, 0.78) * spec * mix(vec3(1.0), f0 * 1.4, s.metal) + s.emit;

	if (base_material == 2 && finish == 0) { // Light focused through the glass, opposite the lamp
		float ca = smoothstep(0.55, 1.0, dot(N, normalize(vec3(0.45, -0.60, 0.62))));
		col += vec3(0.55, 1.0, 0.92) * ca * 0.42;
		s.alpha = mix(s.alpha, 1.0, smoothstep(0.55, 1.0, r));
	}
	col *= mix(1.0, 0.62, smoothstep(0.72, 1.0, r));
	// Rim guard: a bright line about 1.5 px wide so dark orbs never vanish
	float edge = smoothstep(2.6, 0.8, (1.0 - r) / px);
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(col, s.rim * 0.62, edge * mix(0.95, 0.35, smoothstep(0.05, 0.4, lum)));
	col += vec3(1.0, 0.30, 0.05) * heat * (0.25 + 0.9 * (1.0 - N.z));
	col = mix(col, vec3(1.6, 1.45, 1.2), flash);
	if (wear < 0.001 && finish != 15) { // Triple-zero sparkle
		float sp = max(0.0, 1.0 - 14.0 * abs((p.x + 0.36))) * max(0.0, 1.0 - 2.6 * abs(p.y + 0.42)) + max(0.0, 1.0 - 14.0 * abs((p.y + 0.42))) * max(0.0, 1.0 - 2.6 * abs(p.x + 0.36));
		col += sp * 0.9 * (0.75 + 0.25 * sin(TIME * 2.6));
	}
	col = col / (1.0 + max(vec3(0.0), col - 0.75) * 0.55); // Soft shoulder
	COLOR = vec4(pow(clamp(col, 0.0, 1.0), vec3(1.0 / 2.2)), cover * s.alpha) * vec4(1.0, 1.0, 1.0, COLOR.a);
}
