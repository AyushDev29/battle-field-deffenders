extends Node3D

var shooter: Node3D
var direction := Vector3.FORWARD
var speed := 42.0
var damage := 20.0
var team := "friendly"
var tint := Color(1.0, 0.76, 0.28)
var travelled := 0.0
var max_distance := 95.0
var in_use := false
var bullet_visual: MeshInstance3D
var tracer_mesh: BoxMesh
var shell_mesh: SphereMesh
var bullet_material: StandardMaterial3D

func setup(shooter_node: Node3D, start: Vector3, travel_direction: Vector3, travel_speed: float, hit_damage: float, faction: String, color: Color) -> void:
	shooter = shooter_node
	position = start
	direction = travel_direction.normalized()
	speed = travel_speed
	damage = hit_damage
	team = faction
	tint = color
	travelled = 0.0
	in_use = true
	visible = true
	set_physics_process(true)
	if is_instance_valid(bullet_visual):
		_refresh_visual()

func deactivate() -> void:
	in_use = false
	visible = false
	set_physics_process(false)
	shooter = null
	travelled = 0.0

func _ready() -> void:
	bullet_visual = MeshInstance3D.new()
	tracer_mesh = BoxMesh.new()
	tracer_mesh.size = Vector3(0.05, 0.05, 1.1)
	shell_mesh = SphereMesh.new()
	shell_mesh.radius = 0.24
	shell_mesh.height = 0.42
	bullet_material = StandardMaterial3D.new()
	bullet_material.emission_enabled = true
	bullet_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bullet_visual.material_override = bullet_material
	add_child(bullet_visual)
	_refresh_visual()
	visible = in_use
	set_physics_process(in_use)

func _refresh_visual() -> void:
	if not is_instance_valid(bullet_visual):
		return
	bullet_visual.mesh = shell_mesh if team == "enemy_explosive" else tracer_mesh
	bullet_material.albedo_color = tint
	bullet_material.emission = tint
	look_at(global_position + direction, Vector3.UP)

func _physics_process(delta: float) -> void:
	if not in_use:
		return
	var step_distance := speed * delta
	var next_position := global_position + direction * step_distance
	var query := PhysicsRayQueryParameters3D.create(global_position, next_position)
	if is_instance_valid(shooter):
		query.exclude = [shooter.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		if team == "enemy_explosive":
			get_parent().call("enemy_shell_exploded", hit["position"], damage)
		else:
			_apply_hit(hit["collider"], hit["position"])
		global_position = hit["position"]
		(get_parent() as Node).call("recycle_bullet", self)
		return
	global_position = next_position
	travelled += step_distance
	if travelled >= max_distance:
		if team == "enemy_explosive": get_parent().call("enemy_shell_exploded", global_position, damage)
		(get_parent() as Node).call("recycle_bullet", self)

func _apply_hit(target: Object, at: Vector3) -> void:
	var game = get_parent()
	if not is_instance_valid(target) or not target is Node: return
	var hit_node := target as Node
	var by_player: bool = is_instance_valid(shooter) and shooter.get("is_player") == true
	if team == "friendly" and hit_node.is_in_group("enemies"):
		var headshot: bool = by_player and not target.is_tank and not target.is_helicopter and at.y - target.global_position.y > 1.12
		game.fx.impact(at, not target.is_tank and not target.is_helicopter)
		if by_player:
			game.extras.hit_marker(headshot)
			var number := Label3D.new()
			number.font = ThemeDB.fallback_font
			number.text = str(roundi(damage * (2.0 if headshot else 1.0)))
			number.modulate = Color(1.0, 0.25, 0.15) if headshot else Color(1.0, 0.9, 0.5)
			number.font_size = 72 if headshot else 48
			number.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			number.no_depth_test = true
			game.add_child(number)
			number.global_position = at + Vector3.UP * 0.3
			var rise := number.create_tween()
			rise.tween_property(number, "position", number.position + Vector3.UP * 1.1, 0.6)
			rise.tween_callback(number.queue_free)
		var score_points := 50 if by_player else 25
		target.take_damage(damage * (2.0 if headshot else 1.0), score_points)
		return
	game.fx.impact(at, false)
	if team == "enemy" and hit_node.is_in_group("defenders"):
		if target.is_player and is_instance_valid(shooter): game.extras.damaged(shooter.global_position)
		target.take_damage(damage)
	elif team == "enemy" and hit_node.is_in_group("buildings"):
		target.damage_building(damage)
