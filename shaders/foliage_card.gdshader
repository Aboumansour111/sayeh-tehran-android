shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, shadows_disabled;
// Crossed alpha cards for the chenar crowns. Both faces get the same normal (half up, half toward
// the camera), so every card of a crown is lit alike from any view: no pale and dark halves.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_cut = 0.5;
uniform float rough = 0.9;
// Phase 8: per-tree variety from the MultiMesh instance colour (City.tree_variant): r tint, g brightness.
varying vec3 tint;
void vertex() {
	vec3 yellow = vec3(1.06, 1.03, 0.80);
	vec3 blue = vec3(0.84, 0.98, 0.93);
	tint = mix(yellow, blue, COLOR.r) * (0.80 + 0.34 * COLOR.g);
}
void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = c.rgb * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	vec3 up_v = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	NORMAL = normalize(up_v * 0.55 + vec3(0.0, 0.0, 1.0) * 0.45);
	ROUGHNESS = rough;
}
