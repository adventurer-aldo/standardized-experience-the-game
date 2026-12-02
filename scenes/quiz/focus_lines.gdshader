shader_type canvas_item;

// Manga focus lines: thin wedges pointing at the center from the screen's edges, redrawn a
// few times a second like hand-drawn frames. The middle stays clear so the sheet reads.

uniform vec4 line_color : source_color = vec4(0.0, 0.0, 0.0, 0.28);
// How many directions a line can come from.
uniform float rays = 110.0;
// Share of the directions that get a line in each frame.
uniform float density : hint_range(0.0, 1.0) = 0.5;
// Where lines may start (0 = center, 1 = the corners); each line starts at random past it.
uniform float inner : hint_range(0.0, 1.0) = 0.55;
uniform float spread : hint_range(0.0, 1.0) = 0.25;
// Widest a line gets at the edge, as a share of its direction's slice.
uniform float thickness : hint_range(0.0, 1.0) = 0.45;
// Frames per second the lines are redrawn.
uniform float fps = 12.0;
// 0 hidden, 1 fully shown (faded by the script).
uniform float intensity : hint_range(0.0, 1.0) = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 p = (SCREEN_UV - 0.5) * vec2(aspect, 1.0);
	float r = length(p) / length(vec2(aspect * 0.5, 0.5));
	float a = atan(p.y, p.x) / 6.2831853 + 0.5;
	float cell = a * rays;
	float id = floor(cell);
	float f = fract(cell);
	float frame = floor(TIME * fps);
	float shown = step(hash(vec2(id, frame)), density);
	float start = inner + hash(vec2(id + 17.0, frame)) * spread;
	float width = thickness * (0.3 + 0.7 * hash(vec2(id, frame + 31.0)));
	// Thin to a point where it starts, widest at the edge.
	float taper = clamp((r - start) / max(1.0 - start, 0.001), 0.0, 1.0);
	float line = step(abs(f - 0.5), width * 0.5 * taper) * step(start, r);
	COLOR = vec4(line_color.rgb, line_color.a * line * shown * intensity);
}
