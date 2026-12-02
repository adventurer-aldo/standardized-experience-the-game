shader_type canvas_item;

// Paints a texture in one flat color, keeping its shape (alpha). For icons that come in black
// or white but need to be the phone's tint color.
uniform vec4 tint : source_color = vec4(0.0, 0.478, 1.0, 1.0);

void fragment() {
	COLOR = vec4(tint.rgb, COLOR.a * tint.a);
}
