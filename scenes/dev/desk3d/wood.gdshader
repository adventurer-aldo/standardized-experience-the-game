shader_type spatial;

// Procedural desk wood: planks running along x, with grain, in world space.

uniform vec3 light_wood : source_color = vec3(0.42, 0.26, 0.14);
uniform vec3 dark_wood : source_color = vec3(0.22, 0.12, 0.06);
uniform float plank_width = 0.16;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float plank = floor(p.y / plank_width);
	float across = fract(p.y / plank_width);
	// Each plank its own shade and grain offset.
	float shade = hash(vec2(plank, 3.7));
	vec2 q = p + vec2(shade * 13.0, 0.0);
	float warp = noise(q * vec2(4.0, 30.0)) * 0.7 + noise(q * vec2(11.0, 90.0)) * 0.3;
	float grain = pow(sin(q.y * 140.0 + warp * 7.0) * 0.5 + 0.5, 4.0);
	float fine = noise(q * vec2(60.0, 900.0));
	vec3 color = mix(light_wood, dark_wood, grain * 0.5 + fine * 0.2 + shade * 0.25);
	// A dark seam between planks.
	color *= mix(0.45, 1.0, smoothstep(0.0, 0.012, min(across, 1.0 - across)));
	ALBEDO = color;
	ROUGHNESS = 0.5 + fine * 0.2;
	SPECULAR = 0.35;
}
