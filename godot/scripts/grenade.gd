extends RigidBody3D

var game
var fuse_seconds := 2.25
var blink_clock := 0.0
var indicator: MeshInstance3D
var detonated := false

func _ready() -> void:
	name = "ThrownGrenade"
	mass = 0.65
	gravity_scale = 1.0
	linear_damp = 0.06
	angular_damp = 0.15
	var shape := SphereShape3D.new()
	shape.radius = 0.16
	var collider := CollisionShape3D.new()
	collider.shape = shape
	add_child(collider)
	var shell := SphereMesh.new()
	shell.radius = 0.15
	shell.height = 0.3
	var body := MeshInstance3D.new()
	body.mesh = shell
	var shell_material := StandardMaterial3D.new()
	shell_material.albedo_color = Color(0.19, 0.25, 0.16)
	shell_material.roughness = 0.74
	body.material_override = shell_material
	add_child(body)
	var pin := BoxMesh.new()
	pin.size = Vector3(0.1, 0.045, 0.045)
	var pin_visual := MeshInstance3D.new()
	pin_visual.mesh = pin
	pin_visual.position = Vector3(0.0, 0.14, 0.0)
	var pin_material := StandardMaterial3D.new()
	pin_material.albedo_color = Color(0.8, 0.75, 0.48)
	pin_visual.material_override = pin_material
	add_child(pin_visual)
	var light_mesh := SphereMesh.new()
	light_mesh.radius = 0.035
	light_mesh.height = 0.07
	indicator = MeshInstance3D.new()
	indicator.mesh = light_mesh
	indicator.position = Vector3(0.0, 0.17, 0.0)
	var indicator_material := StandardMaterial3D.new()
	indicator_material.albedo_color = Color(1.0, 0.14, 0.05)
	indicator_material.emission_enabled = true
	indicator_material.emission = Color(1.0, 0.08, 0.025)
	indicator.material_override = indicator_material
	add_child(indicator)

func launch(owner_game: Node, _owner: Node3D, origin: Vector3, throw_velocity: Vector3) -> void:
	game = owner_game
	global_position = origin
	linear_velocity = throw_velocity

func _physics_process(delta: float) -> void:
	if detonated: return
	fuse_seconds -= delta
	blink_clock += delta
	if is_instance_valid(indicator):
		indicator.visible = fmod(blink_clock, 0.28) < 0.17
	if fuse_seconds <= 0.0:
		_explode()

func _explode() -> void:
	if detonated: return
	detonated = true
	set_physics_process(false)
	if is_instance_valid(game):
		game.call("grenade_exploded", global_position)
	queue_free()
