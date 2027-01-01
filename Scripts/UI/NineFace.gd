extends Control
## 34 x 36 pixel monitor, drawn at integral scale.
const INK: Color = Color("101426")
const LIGHT: Color = Color("76ffe4")
const SHELL: Color = Color("afb6ce")
const SHADE: Color = Color("616984")
var energy: float = 0.0
var clock: float = 0.0

func _pixel(x: int, y: int, w: int, h: int, color: Color) -> void:
	draw_rect(Rect2(x * 4, y * 4, w * 4, h * 4), color)

func _draw() -> void:
	_pixel(0, 0, 34, 36, Color("30394f"))
	_pixel(1, 1, 32, 27, Color("465571"))
	_pixel(5, 23, 24, 5, SHADE)
	_pixel(8, 22, 18, 3, SHELL)
	_pixel(13, 19, 8, 5, INK)
	_pixel(11, 24, 12, 4, INK)
	draw_string(ShardsMenuStyle.BODY_FONT, Vector2(46, 109), "NINE", HORIZONTAL_ALIGNMENT_CENTER, 44, 14, LIGHT)
	var y: int = 2 + int(sin(clock * 2.4) > 0)
	_pixel(4, y + 5, 26, 9, INK)
	_pixel(5, y + 6, 24, 6, SHADE)
	_pixel(7, y, 20, 18, SHADE)
	_pixel(6, y + 1, 22, 15, SHELL)
	_pixel(8, y, 18, 1, Color("ebedff"))
	_pixel(8, y + 3, 18, 11, INK)
	_pixel(9, y + 2, 16, 13, INK)
	_pixel(10, y + 3, 5, 1, Color("343a56"))
	_pixel(21, y + 16, 2, 1, LIGHT)
	var blink: bool = fmod(clock, 3.7) > 3.54
	for x: int in [11, 20]:
		_pixel(x, y + (8 if blink else 5), 3, 1 if blink else 5, LIGHT)
	_pixel(14, y + 11, 6, 1 + roundi(energy * 2.0), LIGHT)
	_pixel(0, 29, 34, 7, INK)
	for i: int in range(1, 33):
		var wave: float = sin(i * 1.2 + clock * 28.0) * cos(i * 0.28 - clock * 9.0)
		var height: int = roundi(wave * energy * 3.0)
		_pixel(i, 32 + mini(height, 0), 1, 1 + absi(height), LIGHT)
