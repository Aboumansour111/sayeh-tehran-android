shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, shadows_disabled;
// Crossed alpha cards for the chenar crowns. Both faces get the same normal (half up, half toward
// the camera), so every card of a crown is lit alike from any view: no pale and dark halves.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_cut = 0.5;
uniform float rough = 0.9;
void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	vec3 up_v = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	NORMAL = normalize(up_v * 0.55 + vec3(0.0, 0.0, 1.0) * 0.45);
	ROUGHNESS = rough;
}
