extends CanvasLayer

const ORDERS := {KEY_Z: "ATTACK", KEY_X: "DEFEND", KEY_B: "FOLLOW", KEY_N: "HOLD", KEY_M: "RETREAT"}
const ORDER_KEYS := ["ATTACK", "DEFEND", "FOLLOW", "HOLD", "RETREAT"]
var game
var is_open := false
var selected := -1
var order := "DEFEND"
var panel: PanelContainer
var list: VBoxContainer
var order_buttons: Dictionary = {}
var flag: Node3D
var flag_mat := StandardMaterial3D.new()
var flag_valid := false
var flag_at := Vector3.ZERO

func _ready() -> void:
	layer = 5
	panel = PanelContainer.new()
	panel.position = Vector2(24, 90)
	panel.size = Vector2(390, 620)
	panel.add_theme_stylebox_override("panel", _panel_style())
	add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	margin.add_child(layout)
	var title := Label.new()
	title.text = "SQUAD COMMAND"
	title.add_theme_font_size_override("font_size", 24)
	layout.add_child(title)
	var help := Label.new()
	help.text = "Choose a squad and an order, then click the map to confirm."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(help)
	var orders := HBoxContainer.new()
	orders.add_theme_constant_override("separation", 5)
	for item in ORDER_KEYS:
		var button := Button.new()
		button.text = item
		button.custom_minimum_size = Vector2(66, 40)
		button.pressed.connect(_set_order.bind(item))
		orders.add_child(button)
		order_buttons[item] = button
	layout.add_child(orders)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	scroll.add_child(list)
	var footer := Label.new()
	footer.text = "1–8 select squad  ·  Tab next  ·  C close\nZ Attack  X Defend  B Follow  N Hold  M Retreat"
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(footer)
	flag_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flag = Node3D.new()
	game.add_child.call_deferred(flag)
	for part in [[Vector3(0, 1.5, 0), Vector3(0.12, 3.0, 0.12)], [Vector3(0.55, 2.6, 0), Vector3(1.0, 0.65, 0.06)]]:
		var mesh := BoxMesh.new()
		mesh.size = part[1]
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = flag_mat
		node.position = part[0]
		flag.add_child(node)
	_close()

func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.065, 0.055, 0.96)
	style.border_color = Color(0.38, 0.53, 0.27)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	return style

func _living() -> Array[int]:
	var result: Array[int] = []
	for i in range(game.squads.size()):
		if not game._alive_squad(i).is_empty(): result.append(i)
	return result

func _close() -> void:
	is_open = false
	panel.hide()
	flag.hide()

func _process(_delta: float) -> void:
	if not is_open: return
	var living := _living()
	if game.mode == "game_over" or living.is_empty():
		_close()
		return
	if not living.has(selected): selected = living[0]
	for child in list.get_children(): child.queue_free()
	for slot in range(living.size()):
		var index: int = living[slot]
		var troops: Array = game._alive_squad(index)
		var health := 0.0
		for troop in troops: health += troop.health / troop.max_health
		var button := Button.new()
		button.text = "%s  %02d  %s    %d/3    %d%% HP    %s" % ["▶" if index == selected else "", slot + 1, game.squads[index]["name"], troops.size(), roundi(health / troops.size() * 100.0), game.squads[index].get("order", "IDLE")]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 42
		button.pressed.connect(_select_squad.bind(index))
		list.add_child(button)
	for key in order_buttons:
		var b: Button = order_buttons[key]
		b.button_pressed = key == order
		b.toggle_mode = true
	_update_flag()

func _select_squad(index: int) -> void:
	selected = index

func _set_order(next_order: String) -> void:
	order = next_order

func _update_flag() -> void:
	var camera: Camera3D = game.camera
	var point: Vector2 = game.get_viewport().get_mouse_position()
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and is_instance_valid(game.soldier_player):
		camera = game.soldier_player.view_camera
		point = game.get_viewport().get_visible_rect().size * 0.5
	var hit: Dictionary = game._screen_hit(camera, point, 250.0)
	flag.visible = order in ["ATTACK", "DEFEND"] and not hit.is_empty()
	flag_valid = false
	if hit.is_empty(): return
	flag_at = hit["position"]
	flag.position = flag_at
	var cell := Vector2i(roundi(flag_at.x / 2.0), roundi(flag_at.z / 2.0))
	flag_valid = hit["collider"].is_in_group("terrain") and absf(flag_at.x) < 46.0 and absf(flag_at.z) < 46.0 and not game._path_cell_blocked(cell)
	flag_mat.albedo_color = Color(0.3, 1.0, 0.3) if flag_valid else Color(1.0, 0.2, 0.15)

func _issue() -> void:
	if order in ["ATTACK", "DEFEND"] and not flag_valid: return
	var troops: Array = game._alive_squad(selected)
	for i in range(troops.size()):
		var troop = troops[i]
		if troop.is_player: continue
		var side := float(i - 1)
		match order:
			"ATTACK": troop.set_command(flag_at + Vector3(side * 3.0, 0, absf(side) * 1.5))
			"DEFEND": troop.set_command(flag_at + Vector3(side * 1.4, 0, 0))
			"FOLLOW": troop.follow_player_commander()
			"HOLD": troop.hold_position()
			"RETREAT": troop.set_command(Vector3(side * 1.4 + float(selected % 3 - 1) * 4.5, 0, 7.0 + float(selected) / 3.0 * 2.0))
	game.squads[selected]["order"] = order
	game.play_sfx("radio")

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_C:
			if is_open: _close()
			elif not _living().is_empty():
				is_open = true
				panel.show()
		elif is_open and ORDERS.has(event.keycode):
			_set_order(ORDERS[event.keycode])
		elif is_open and event.keycode == KEY_TAB:
			var all := _living()
			if not all.is_empty(): selected = all[(all.find(selected) + 1) % all.size()]
			get_viewport().set_input_as_handled()
		elif is_open and event.keycode >= KEY_1 and event.keycode <= KEY_8:
			var living := _living()
			if event.keycode - KEY_1 < living.size(): selected = living[event.keycode - KEY_1]
	elif is_open and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if get_viewport().gui_get_hovered_control() != null: return
		_issue()
		get_viewport().set_input_as_handled()
