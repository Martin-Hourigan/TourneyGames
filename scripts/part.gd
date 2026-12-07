extends RigidBody2D
## One piece of a puppet (a horse's leg, a knight's helm, a lance...): a
## physical body that draws its own shape, and anything painted on it.

var pts := PackedVector2Array()
var fill := Color.WHITE
var edge := Color(0, 0, 0, 0.6)
var paint: Callable  # more drawn on top (a coat of arms, a face...)


func _draw() -> void:
	if pts.size() >= 3:
		draw_colored_polygon(pts, fill)
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, edge, 1.0)
	if paint.is_valid():
		paint.call(self)
