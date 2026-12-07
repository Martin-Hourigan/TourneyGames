extends RefCounted
## Drawing shared by the screens and the puppets: coats of arms.


## A coat of arms on a heater shield (centre c, half-width w, height h), drawn on ci.
static func arms(ci: CanvasItem, c: Vector2, w: float, h: float, a: Dictionary) -> void:
	var shield := PackedVector2Array([c + Vector2(-w, -h * 0.5), c + Vector2(w, -h * 0.5), c + Vector2(w, h * 0.05),
		c + Vector2(w * 0.6, h * 0.35), c + Vector2(0, h * 0.55), c + Vector2(-w * 0.6, h * 0.35), c + Vector2(-w, h * 0.05)])
	var f := Color(a.field)
	var s2 := Color(a.second)
	ci.draw_colored_polygon(shield, f)
	var shapes := []
	var t := h * 0.18
	match a.division:
		"pale":
			shapes.append(rect_pts(c + Vector2(0, -h), Vector2(w * 2, h * 2)))
		"fess":
			shapes.append(rect_pts(c + Vector2(-w * 2, 0), Vector2(w * 4, h * 2)))
		"bend":
			shapes.append(PackedVector2Array([c + Vector2(-w - t, -h * 0.5 - t), c + Vector2(-w + t, -h * 0.5 - t), c + Vector2(w + t, h * 0.6), c + Vector2(w - t, h * 0.6)]))
		"chevron":
			shapes.append(PackedVector2Array([c + Vector2(-w * 1.2, h * 0.4), c + Vector2(0, -h * 0.1), c + Vector2(w * 1.2, h * 0.4), c + Vector2(w * 1.2, h * 0.4 - t * 1.6), c + Vector2(0, -h * 0.1 - t * 1.6), c + Vector2(-w * 1.2, h * 0.4 - t * 1.6)]))
		"quarterly":
			shapes.append(rect_pts(c + Vector2(0, -h), Vector2(w * 2, h)))
			shapes.append(rect_pts(c + Vector2(-w * 2, 0), Vector2(w * 2, h)))
		"cross":
			shapes.append(rect_pts(c + Vector2(-t * 0.6, -h), Vector2(t * 1.2, h * 2)))
			shapes.append(rect_pts(c + Vector2(-w * 2, -t * 0.6 - h * 0.05), Vector2(w * 4, t * 1.2)))
		"saltire":
			shapes.append(PackedVector2Array([c + Vector2(-w - t, -h * 0.5), c + Vector2(-w + t, -h * 0.5), c + Vector2(w + t, h * 0.6), c + Vector2(w - t, h * 0.6)]))
			shapes.append(PackedVector2Array([c + Vector2(w - t, -h * 0.5), c + Vector2(w + t, -h * 0.5), c + Vector2(-w + t, h * 0.6), c + Vector2(-w - t, h * 0.6)]))
	for sh in shapes:
		for piece in Geometry2D.intersect_polygons(shield, sh):
			if piece.size() >= 3:
				ci.draw_colored_polygon(piece, s2)
	var cc := c + Vector2(0, -h * 0.05)
	var cr := minf(w, h) * 0.32
	var charge_col := s2 if a.division in ["plain", "bend", "chevron", "saltire"] else f.lerp(s2, 0.5).darkened(0.3)
	match a.charge:
		"roundel":
			ci.draw_circle(cc, cr, charge_col)
		"lozenge":
			ci.draw_colored_polygon(PackedVector2Array([cc + Vector2(0, -cr * 1.3), cc + Vector2(cr, 0), cc + Vector2(0, cr * 1.3), cc + Vector2(-cr, 0)]), charge_col)
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var ang := -PI * 0.5 + TAU * i / 10.0
				pts.append(cc + Vector2(cos(ang), sin(ang)) * (cr * 1.2 if i % 2 == 0 else cr * 0.5))
			ci.draw_colored_polygon(pts, charge_col)
	var closed := shield.duplicate()
	closed.append(shield[0])
	ci.draw_polyline(closed, Color(0.15, 0.12, 0.1), 1.0)


static func rect_pts(p: Vector2, sz: Vector2) -> PackedVector2Array:
	return PackedVector2Array([p, p + Vector2(sz.x, 0), p + sz, p + Vector2(0, sz.y)])


## A box's corners about its middle.
static func box_pts(w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-w / 2, -h / 2), Vector2(w / 2, -h / 2), Vector2(w / 2, h / 2), Vector2(-w / 2, h / 2)])
