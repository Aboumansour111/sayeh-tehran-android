shader_type spatial;
// Lifts the Azadi Tower model's grey-brown stone toward white travertine.
// Low-saturation texels are pulled to a warm white; coloured texels (turquoise tiles) are kept.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_normal = false;
uniform vec4 base_color : source_color = vec4(1.0);
uniform vec3 stone = vec3(0.96, 0.94, 0.89);
uniform float strength = 0.6;
uniform float rough = 0.65;
void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * base_color.rgb;
	float hi = max(c.r, max(c.g, c.b));
	float lo = min(c.r, min(c.g, c.b));
	float grey = 1.0 - smoothstep(0.08, 0.22, hi - lo);
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	// keep the stone's own shading detail, but around a brighter level
	vec3 white = stone * clamp(0.55 + lum * 0.6, 0.0, 1.0);
	ALBEDO = mix(c, white, grey * strength);
	ROUGHNESS = rough;
	if (use_normal) { NORMAL_MAP = texture(normal_tex, UV).rgb; }
}
