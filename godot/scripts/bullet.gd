extends Node3D

var shooter: Node3D
var direction := Vector3.FORWARD
var speed := 42.0
var damage := 20.0
var team := "friendly"
var tint := Color(1.0, 0.76, 0.28)
var travelled := 0.0
var max_distance := 95.0

func setup(owner: Node3D, start: Vector3, travel_direction: Vector3, travel_speed: float, hit_damage: float, faction: String, color: Color) -> void:
	shooter = owner
	position = start
	direction = travel_direction.normalized()
	speed = travel_speed
	damage = hit_damage
	team = faction
	tint = color

func _ready() -> void:
	var projectile_mesh := BoxMesh.new()
	projectile_mesh.size = Vector3(0.045, 0.045, 0.34)
	var visual := MeshInstance3D.new()
	visual.mesh = projectile_mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.emission_enabled = true
	material.emission = tint
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	visual.material_override = material
	add_child(visual)
	look_at(global_position + direction, Vector3.UP)

func _physics_process(delta: float) -> void:
	var step_distance := speed * delta
	var next_position := global_position + direction * step_distance
	var query := PhysicsRayQueryParameters3D.create(global_position, next_position)
	if is_instance_valid(shooter):
		query.exclude = [shooter.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		_apply_hit(hit["collider"])
		global_position = hit["position"]
		queue_free()
		return
	global_position = next_position
	travelled += step_distance
	if travelled >= max_distance:
		queue_free()

func _apply_hit(target: Object) -> void:
	if not is_instance_valid(target): return
	if not target is Node:
		return
	var hit_node := target as Node
	if team == "friendly" and hit_node.is_in_group("enemies"):
		target.call("take_damage", damage)
	elif team == "enemy" and hit_node.is_in_group("defenders"):
		target.call("take_damage", damage)
	elif team == "enemy" and hit_node.is_in_group("buildings"):
		target.call("damage_building", damage)
