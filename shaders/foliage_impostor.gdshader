shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, shadows_disabled, skip_vertex_transform;
// v9.3 far chenars (beyond 60 m): one card per tree that turns about its own up axis to face the
// camera, alpha scissor (no blending), a 256 px copy of the crown texture so far cards sample little.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_cut = 0.5;
uniform float rough = 0.9;
void vertex() {
	vec3 up = MODEL_MATRIX[1].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(normalize(up), to_cam)) * s;
	vec3 world = MODEL_MATRIX[3].xyz + side * VERTEX.x + up * VERTEX.y;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
}
void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = rough;
	// lit like the near cards (foliage_card.gdshader): half up, half toward the camera
	vec3 up_v = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	NORMAL = normalize(up_v * 0.55 + vec3(0.0, 0.0, 1.0) * 0.45);
}
