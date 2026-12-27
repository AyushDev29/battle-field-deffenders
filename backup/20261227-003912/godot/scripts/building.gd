extends StaticBody3D

signal destroyed

func toggle_gate() -> void:
	if get_meta("building_id", "") != "gate":
		return
	var is_open := not bool(get_meta("gate_open", true))
	set_meta("gate_open", is_open)
	var blocker := get_node_or_null("GateBlocker") as CollisionShape3D
	var closed_visual := get_node_or_null("GateClosedVisual") as MeshInstance3D
	if blocker:
		blocker.set_deferred("disabled", is_open)
	if closed_visual:
		closed_visual.visible = not is_open

func damage_building(amount: float) -> void:
	var hp := float(get_meta("hp")) - amount
	set_meta("hp", hp)
	if hp <= 0.0:
		var game := get_parent()
		if game and game.has_method("building_destroyed"):
			game.call("building_destroyed", self)
		queue_free()
