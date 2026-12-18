shader_type spatial;
// Flat ground: one texture lookup mapped by world XZ (cheaper than triplanar on phones), tinted by vertex colour.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float metres = 4.0;
uniform bool use_normal = false;
uniform float rough = 0.9;
varying vec2 wuv;
void vertex() {
	wuv = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz / metres;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	ALBEDO = texture(albedo_tex, wuv).rgb * COLOR.rgb;
	if (use_normal) { NORMAL_MAP = texture(normal_tex, wuv).rgb; NORMAL_MAP_DEPTH = 0.8; }
	ROUGHNESS = rough;
}
