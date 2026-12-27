extends Control
# Radar, hit marker, damage direction and wave announcements.

var game
var hit_time := 0.0
var head_hit := false
var hurt_time := 0.0
var hurt_from := Vector3.ZERO
var banner_time := 0.0
var banner_text := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func hit_marker(headshot: bool) -> void:
	hit_time = 0.18
	head_hit = headshot

func damaged(from: Vector3) -> void:
	hurt_time = 0.8
	hurt_from = from

func banner(text: String) -> void:
	banner_text = text
	banner_time = 2.6

func _process(delta: float) -> void:
	hit_time -= delta
	hurt_time -= delta
	banner_time -= delta
	queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var font := ThemeDB.fallback_font
	var player = game.soldier_player
	var in_body: bool = is_instance_valid(player) and player.is_player
	if banner_time > 0.0:
		var alpha := clampf(banner_time, 0.0, 1.0)
		draw_rect(Rect2(center.x - 260, 110, 520, 62), Color(0, 0, 0, 0.6 * alpha))
		draw_string(font, Vector2(center.x - 260, 152), banner_text, HORIZONTAL_ALIGNMENT_CENTER, 520, 30, Color(1.0, 0.85, 0.35, alpha))
	if game.mode != "raid": return
	var radar := Vector2(size.x - 100, 160) if in_body else Vector2(392, 160)
	var yaw: float = player.rotation.y if in_body else game.camera_yaw
	var origin: Vector3 = player.global_position if in_body else game.camera_focus
	draw_circle(radar, 82, Color(0.03, 0.06, 0.03, 0.72))
	draw_arc(radar, 82, 0, TAU, 48, Color(0.7, 0.85, 0.5, 0.9), 2.0)
	for group in [["buildings", Color(0.75, 0.75, 0.7)], ["defenders", Color(0.3, 0.65, 1.0)], ["enemies", Color(1.0, 0.25, 0.2)]]:
		for node in get_tree().get_nodes_in_group(group[0]):
			var offset: Vector3 = node.global_position - origin
			var dot := Vector2(offset.x, offset.z).rotated(yaw) * (76.0 / 60.0)
			draw_circle(radar + dot.limit_length(77), 3.5, group[1])
	draw_string(font, radar + Vector2(-82, 102), "HOSTILES  %d" % (get_tree().get_nodes_in_group("enemies").size() + game.spawn_left), HORIZONTAL_ALIGNMENT_CENTER, 164, 14, Color.WHITE)
	if not in_body: return
	if hit_time > 0.0:
		var color := Color(1.0, 0.25, 0.2) if head_hit else Color.WHITE
		for corner in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(center + corner * 8, center + corner * 17, color, 3.0)
		if head_hit:
			draw_string(font, center + Vector2(-60, -30), "HEADSHOT", HORIZONTAL_ALIGNMENT_CENTER, 120, 16, color)
	var low: bool = player.health < player.max_health * 0.35
	if hurt_time > 0.0 or low:
		var strength := maxf(clampf(hurt_time, 0.0, 0.8), 0.3 if low else 0.0)
		for i in 6:
			draw_rect(Rect2(Vector2.ZERO, size).grow(-i * 14.0), Color(0.8, 0.02, 0.0, strength * (0.5 - i * 0.075)), false, 14.0)
	if hurt_time > 0.0:
		var away: Vector3 = hurt_from - player.global_position
		var angle := Vector2(away.x, away.z).rotated(player.rotation.y).angle()
		draw_arc(center, 90, angle - 0.35, angle + 0.35, 16, Color(1.0, 0.15, 0.1, clampf(hurt_time * 2.0, 0.0, 1.0)), 7.0)
