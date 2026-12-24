shader_type spatial;
// Flat ground: one texture lookup mapped by world XZ (cheaper than triplanar on phones), tinted by vertex colour.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float metres = 4.0;
uniform bool use_normal = false;
uniform float rough = 0.9;
// v9.5 A5: park grass lighter and patchy: two octaves of value noise in world space mix in dry,
// sunlit and darker patches (only where patchy is on).
uniform bool patchy = false;
uniform float lift = 1.0;
// 10bx: rain (kit 01b asphalt_wet idea): darker and glossy while wet, 0 dry .. 1 soaked
uniform float wet = 0.0;
varying vec2 wuv;
void vertex() {
	wuv = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz / metres;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}
float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	ALBEDO = texture(albedo_tex, wuv).rgb * COLOR.rgb * lift;
	if (patchy) {
		vec2 w = wuv * metres;
		float n = vnoise(w / 9.0) * 0.65 + vnoise(w / 2.3) * 0.35;
		vec3 dry = vec3(0.78, 0.74, 0.46);
		vec3 lush = vec3(0.80, 1.05, 0.72);
		ALBEDO *= mix(lush, vec3(1.0), smoothstep(0.25, 0.55, n));
		ALBEDO = mix(ALBEDO, ALBEDO * dry * 1.25, smoothstep(0.62, 0.85, n));
	}
	if (use_normal) { NORMAL_MAP = texture(normal_tex, wuv).rgb; NORMAL_MAP_DEPTH = 0.8; }
	ALBEDO *= 1.0 - 0.38 * wet;
	ROUGHNESS = mix(rough, 0.22, wet);
}
