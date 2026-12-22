shader_type spatial;
// Each face of the patty shows its own doneness: 0 raw, 1 cooked, 2 or more burnt.
uniform float up_done = 0.0;
uniform float down_done = 0.0;
uniform vec3 raw : source_color = vec3(0.80, 0.36, 0.36);
uniform vec3 cooked : source_color = vec3(0.47, 0.25, 0.13);
uniform vec3 burnt : source_color = vec3(0.09, 0.07, 0.06);
varying vec3 local_n;
varying vec3 local_p;

float hash(vec3 p) {
	p = fract(p * 0.3183 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Smooth random blobs, for the grain of minced meat.
float blobs(vec3 p) {
	vec3 i = floor(p);
	vec3 f = smoothstep(0.0, 1.0, fract(p));
	return mix(
		mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

void vertex() {
	local_n = NORMAL;
	local_p = VERTEX;
}

void fragment() {
	float d = mix(down_done, up_done, smoothstep(-0.4, 0.4, local_n.y));
	vec3 col = mix(raw, cooked, smoothstep(0.1, 1.0, d));
	col = mix(col, burnt, smoothstep(1.4, 2.4, d));
	// Bars of the grill leave dark lines on a cooked face.
	float line = smoothstep(0.55, 0.9, sin(local_p.x * 13.0));
	col *= 1.0 - 0.6 * line * smoothstep(0.6, 1.1, d) * smoothstep(0.5, 0.9, abs(local_n.y));
	ALBEDO = col * (0.6 + 0.8 * blobs(local_p * 9.0 + 20.0));
	ROUGHNESS = mix(0.45, 0.75, smoothstep(0.0, 1.0, d));
	SPECULAR = 0.45;
}
