extends Control

var active := false:
	set(value):
		active = value
		queue_redraw()

func _draw() -> void:
	if not active:
		return
	var screen := size
	var aperture := minf(screen.x, screen.y) * 0.72
	var left := (screen.x - aperture) * 0.5
	var top := (screen.y - aperture) * 0.5
	var shade := Color(0.015, 0.022, 0.018, 0.93)
	draw_rect(Rect2(0.0, 0.0, screen.x, top), shade)
	draw_rect(Rect2(0.0, top + aperture, screen.x, screen.y - top - aperture), shade)
	draw_rect(Rect2(0.0, top, left, aperture), shade)
	draw_rect(Rect2(left + aperture, top, screen.x - left - aperture, aperture), shade)
	var center := screen * 0.5
	var radius := aperture * 0.46
	_draw_scope_corner(Vector2(left, top), center, radius, -PI * 0.5, -PI, shade)
	_draw_scope_corner(Vector2(left + aperture, top), center, radius, -PI * 0.5, 0.0, shade)
	_draw_scope_corner(Vector2(left + aperture, top + aperture), center, radius, 0.0, PI * 0.5, shade)
	_draw_scope_corner(Vector2(left, top + aperture), center, radius, PI * 0.5, PI, shade)
	draw_arc(center, radius, 0.0, TAU, 96, Color(0.78, 0.82, 0.72, 0.95), 3.0, true)
	draw_arc(center, radius - 5.0, 0.0, TAU, 96, Color(0.03, 0.04, 0.035, 0.85), 2.0, true)
	var reticle := Color(0.92, 0.92, 0.78, 0.95)
	draw_line(center + Vector2(-radius * 0.78, 0), center + Vector2(-9, 0), reticle, 2.0, true)
	draw_line(center + Vector2(9, 0), center + Vector2(radius * 0.78, 0), reticle, 2.0, true)
	draw_line(center + Vector2(0, -radius * 0.78), center + Vector2(0, -9), reticle, 2.0, true)
	draw_line(center + Vector2(0, 9), center + Vector2(0, radius * 0.78), reticle, 2.0, true)
	draw_circle(center, 2.3, Color(0.95, 0.91, 0.72, 1.0), true, -1.0, true)
	for index in range(1, 5):
		var tick := float(index) * radius * 0.16
		draw_line(center + Vector2(tick, -3), center + Vector2(tick, 3), reticle, 1.0, true)
		draw_line(center + Vector2(-tick, -3), center + Vector2(-tick, 3), reticle, 1.0, true)
	var font := ThemeDB.fallback_font
	if font:
		draw_string(font, Vector2(left + 16.0, top + 25.0), "4X  ·  HOLD RMB TO AIM", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, reticle)

func _draw_scope_corner(square_corner: Vector2, center: Vector2, radius: float, from_angle: float, to_angle: float, color: Color) -> void:
	var points := PackedVector2Array([square_corner])
	for step in range(17):
		var ratio := float(step) / 16.0
		var angle := lerpf(from_angle, to_angle, ratio)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	draw_colored_polygon(points, color)
