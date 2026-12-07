extends Node2D
## Draws whatever it's given, every frame (a backdrop, a fence, sparks).

var paint: Callable


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	if paint.is_valid():
		paint.call(self)
