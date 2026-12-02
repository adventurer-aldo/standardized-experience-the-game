shader_type spatial;
render_mode cull_disabled;

// One A4 sheet of the desk quiz. The mesh is a flat strip from the spine (x = 0) to the free edge
// (x = width). Flipping bends it around the spine: the angle grows linearly from root_angle at the
// spine to tip_angle at the edge, and the points are integrated along that curve, so the sheet
// curls without stretching. 0 = lying on the right pile, PI = lying face down on the left pile.

uniform sampler2D page_tex : source_color, filter_linear, repeat_disable;
uniform float width = 0.21;
uniform float root_angle = 0.0;
uniform float tip_angle = 0.0;
// Height of the sheet on each pile, and how far it is between them (0 right, 1 left).
uniform float y_right = 0.0;
uniform float y_left = 0.0;
uniform float pile_blend = 0.0;
uniform vec3 paper : source_color = vec3(0.975, 0.965, 0.93);

void vertex() {
	float s = VERTEX.x;
	float bend = (tip_angle - root_angle) / width;
	float angle = root_angle + bend * s;
	vec2 p;
	if (abs(bend) < 0.0001) {
		p = vec2(cos(root_angle), sin(root_angle)) * s;
	} else {
		p = vec2(sin(angle) - sin(root_angle), cos(root_angle) - cos(angle)) / bend;
	}
	VERTEX = vec3(p.x, p.y + mix(y_right, y_left, pile_blend), VERTEX.z);
	NORMAL = vec3(-sin(angle), cos(angle), 0.0);
	TANGENT = vec3(cos(angle), sin(angle), 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	// A 4-tap box filter: the page texture has no mipmaps, so this keeps the small print calm.
	vec2 dx = dFdx(UV) * 0.33;
	vec2 dy = dFdy(UV) * 0.33;
	vec3 ink = (texture(page_tex, UV + dx + dy).rgb + texture(page_tex, UV + dx - dy).rgb
		+ texture(page_tex, UV - dx + dy).rgb + texture(page_tex, UV - dx - dy).rgb) * 0.25;
	// The back is blank paper with a little of the front showing through.
	vec3 color = FRONT_FACING ? ink : mix(paper, ink, 0.07);
	// Slightly darker edges, so the sheets of a pile read as separate sheets.
	vec2 edge = min(UV, 1.0 - UV) * vec2(1.0, 1.414);
	color *= mix(0.84, 1.0, smoothstep(0.0, 0.012, min(edge.x, edge.y)));
	ALBEDO = color;
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}
