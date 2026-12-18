shader_type spatial;
render_mode cull_disabled;
// Alborz: brown rock on the slopes, snow on high, flatter ground. Rock texture from Poly Haven (CC0).
uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float t1 = texture(rock, wpos.xz / 350.0).r;
	float t2 = texture(rock, wpos.xz / 1900.0 + 0.3).r;
	float detail = mix(t1, t2, 0.5);
	vec3 brown = mix(vec3(0.36, 0.25, 0.17), vec3(0.52, 0.40, 0.29), detail * 1.4);
	vec3 low = mix(brown, vec3(0.45, 0.42, 0.36), smoothstep(400.0, 1600.0, wpos.y) * 0.5);
	float n = (t2 - 0.4) * 900.0;
	float flatness = smoothstep(0.55, 0.85, abs(wnrm.y));
	float snow = smoothstep(2500.0, 2900.0, wpos.y + n) * mix(0.4, 1.0, flatness);
	snow = max(snow, smoothstep(3050.0, 3300.0, wpos.y + n * 0.5));
	ALBEDO = mix(low, vec3(0.93, 0.94, 0.98), clamp(snow, 0.0, 1.0));
	ROUGHNESS = mix(0.95, 0.6, snow);
}
