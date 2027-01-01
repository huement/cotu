class_name SpaceLayer
extends Node2D
## One parallax layer of the intro. Everything inside drifts left at `speed`, so the camera
## seems to travel right. Far layers get a low speed, near layers a high one.
## The intro calls scroll() with its own clock, so a layer always matches the script timing.

## Units per second (the screen is 320 units tall).
@export var speed: float = 10.0
## Turns per second for the children (asteroids). Every second child turns the other way.
@export var tumble: float = 0.0

var _home: Vector2 = Vector2.INF


func scroll(time: float) -> void:
	if _home == Vector2.INF:
		_home = position
	position.x = _home.x - speed * time
	if tumble == 0.0:
		return
	for child: Node in get_children():
		var sprite: Sprite2D = child as Sprite2D
		if sprite != null:
			var way: float = 1.0 if sprite.get_index() % 2 == 0 else -1.0
			sprite.rotation = TAU * way * (tumble * time + sprite.get_index() * 0.37)
