class_name TwinkleStars
extends SpaceLayer
## Single-pixel stars that switch on and off. A SpaceLayer, so they drift with the parallax too.

@export var count: int = 90
## Area the stars are scattered over, centred on this node.
@export var area: Vector2 = Vector2(1600, 320)
## Size of one star, in the same units as the art around it.
@export var pixel: float = 2.0
@export var tints: PackedColorArray = [Color.WHITE, Color("6fe3ff")]
@export var random_seed: int = 9

var _clock: float = 0.0
var _last_step: int = -1


func scroll(time: float) -> void:
	super.scroll(time)
	_clock = time
	# Stars toggle on a 10-per-second beat, so there is no need to redraw in between.
	var step: int = int(time * 10.0)
	if step != _last_step:
		_last_step = step
		queue_redraw()


func _draw() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = random_seed
	for i: int in count:
		var at: Vector2 = (Vector2(rng.randf(), rng.randf()) - Vector2(0.5, 0.5)) * area
		var period: float = rng.randf_range(1.2, 4.5)
		var phase: float = rng.randf() * period
		var tint: Color = tints[rng.randi() % tints.size()]
		if fmod(_clock + phase, period) < period * 0.62:
			draw_rect(Rect2(at.snappedf(pixel), Vector2(pixel, pixel)), tint)
