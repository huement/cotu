# res://Scripts/UI/Menus/menu_planet.gd
class_name MenuPlanet
extends ColorRect
## Fero Guardia, the planet from the new-game intro, turning at the right edge of the title screen.
## Most of it is off screen. Its look comes from the material it shares with the intro.

const LOOK: ShaderMaterial = preload("res://cutscenes/intro/guardia_planet.tres")
## Planet width in screen heights, and the most it may take of the screen width (tall phones).
const ACROSS: float = 1.0
const MAX_ACROSS: float = 0.9
## Share of the planet's width that is on screen.
const SHOWN: float = 0.36
## Height of its centre on screen (0 = top, 1 = bottom).
const CENTRE_Y: float = 0.48
## Turns per second. Slower than in the intro, where it is on screen for a few seconds only.
const SPIN: float = 0.04
## The rings lean toward the menu here; at the intro's angle only a cropped stump of them would show.
const RING_ANGLE: float = -0.6
const RING_OPEN: float = 0.3
## Planet pixels across the whole square.
const PIXELS: int = 240
## The shader shrinks the planet to this share of its square to make room for the rings.
const PLANET_IN_SQUARE: float = 0.55


func _init() -> void:
	name = "Planet"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A copy: the intro changes the pixel count of the shared one while it plays.
	var look: ShaderMaterial = LOOK.duplicate() as ShaderMaterial
	look.set_shader_parameter(&"spin", SPIN)
	look.set_shader_parameter(&"ring_angle", RING_ANGLE)
	look.set_shader_parameter(&"ring_open", RING_OPEN)
	look.set_shader_parameter(&"pixels", PIXELS)
	material = look


func _ready() -> void:
	(get_parent() as Control).resized.connect(_place)
	_place()


func _place() -> void:
	var view: Vector2 = (get_parent() as Control).size
	var across: float = minf(view.y * ACROSS, view.x * MAX_ACROSS)
	size = Vector2.ONE * across / PLANET_IN_SQUARE
	position = Vector2(view.x + across * (0.5 - SHOWN), view.y * CENTRE_Y) - size * 0.5
