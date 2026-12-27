extends CharacterBody3D

const FieldMaterials = preload("res://scripts/field_materials.gd")
const Visuals = preload("res://scripts/visuals.gd")
const ENEMY_MODEL_PATH := "res://assets/models/enemy_raider.glb"
const MAX_HEALTH_SCALE := 1.135

var game
var health := 90.0
var max_health := 90.0
var health_label: Label3D
var health_bar_time := 0.0
var hit_flash_time := 0.0
var flashing := false
var hit_material: StandardMaterial3D
var speed := 2.65
var damage := 14.0
var attack_wait := 0.0
var path: Array[Vector3] = []
var path_index := 0
var heavy := false
var runner := false
var is_tank := false
var is_sniper := false
var is_helicopter := false
var tank_turret: Node3D
var tank_wheels: Array[Node3D] = []
var helicopter_rotor: Node3D
var helicopter_tail_rotor: Node3D
var hover_height := 7.0
var walk_clock := 0.0
var rig: Node3D
var character_model: Node3D
var character_animator: AnimationPlayer
var shoot_animation_time := 0.0
var objective: Node3D
var path_goal := Vector3.INF
var flank_side: float = [-1.0, 0.0, 1.0].pick_random()
var cover_time := 0.0
var cover_wait := 0.0
var target_refresh_wait := 0.0
var wire_slow_time := 0.0
var wire_damage_wait := 0.0
var no_shot_time := 0.0
var melee_target: Node3D
var melee_target_is_unit := false
var melee_scan_wait := 0.0
var camera_quality_active := true
var camera_quality_check_wait := 0.0

func configure(owner_game: Node3D, kind: int, wave_number: int) -> void:
	game = owner_game
	heavy = kind == 2
	runner = kind == 1
	is_tank = kind == 3
	is_sniper = kind == 4
	is_helicopter = kind == 5
	if is_tank:
		health = 720.0
		speed = 1.45
		damage = 55.0
	elif is_sniper:
		health = 145.0
		speed = 2.2
		damage = 38.0
	elif is_helicopter:
		health = 460.0
		speed = 5.2
		damage = 30.0
	elif heavy:
		health = 185.0
		speed = 1.8
		damage = 26.0
	elif runner:
		health = 62.0
		speed = 4.1
		damage = 9.0
	# Enemy durability rises gently through wave 10, then stays capped; later
	# difficulty comes from enemy mix, numbers, damage, and movement.
	var health_levels := mini(maxi(0, wave_number - 1), 9)
	var scaling := minf(1.0 + float(health_levels) * 0.015, MAX_HEALTH_SCALE)
	health *= scaling
	damage *= 1.0 + float(maxi(0, wave_number - 1)) * 0.055
	speed *= 1.0 + minf(0.18, float(maxi(0, wave_number - 1)) * 0.012)

func _ready() -> void:
	add_to_group("enemies")
	camera_quality_check_wait = randf_range(0.0, 0.28)
	if is_tank:
		var tank_shape := BoxShape3D.new()
		tank_shape.size = Vector3(2.8, 1.85, 4.2)
		var tank_collider := CollisionShape3D.new()
		tank_collider.shape = tank_shape
		tank_collider.position.y = 1.0
		add_child(tank_collider)
		_create_tank_visual()
		tank_wheels = Visuals.detail_tank(self, tank_turret)
		game.fx.engine_loop(self)
		max_health = health
		_create_health_display()
		return
	if is_helicopter:
		var helicopter_shape := BoxShape3D.new()
		helicopter_shape.size = Vector3(2.9, 1.8, 4.7)
		var helicopter_collider := CollisionShape3D.new()
		helicopter_collider.shape = helicopter_shape
		helicopter_collider.position.y = 0.0
		add_child(helicopter_collider)
		_create_helicopter_visual()
		Visuals.detail_helicopter(self, helicopter_rotor)
		max_health = health
		_create_health_display()
		return
	var shape := CapsuleShape3D.new()
	shape.radius = 0.48 if heavy else (0.27 if runner else 0.34)
	shape.height = 1.65 if heavy else (1.2 if runner else 1.35)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 0.82
	add_child(collider)
	var model_resource := load(ENEMY_MODEL_PATH)
	if model_resource is PackedScene:
		character_model = (model_resource as PackedScene).instantiate() as Node3D
		if character_model:
			character_model.name = "RaiderModel"
			character_model.scale = Vector3.ONE * (0.78 if heavy else (0.72 if runner else 0.76))
			# The shared GLB is authored facing +Z; Node3D.look_at aims along -Z.
			character_model.rotation.y = PI
			add_child(character_model)
			_hide_model_weapons(character_model)
			var kind := "heavy" if heavy else ("runner" if runner else ("sniper" if is_sniper else "raider"))
			var held: String = {"heavy": "Shotgun", "runner": "SMG", "sniper": "Sniper", "raider": "AK"}[kind]
			Visuals.dress_character(character_model, kind, held)
			var animation_nodes := character_model.find_children("*", "AnimationPlayer", true, false)
			if not animation_nodes.is_empty(): character_animator = animation_nodes[0] as AnimationPlayer
			_play_character_animation("Idle")
			max_health = health
			_create_health_display()
			return
	var uniform_color := Color(0.34, 0.21, 0.17) if heavy else (Color(0.58, 0.43, 0.18) if runner else Color(0.46, 0.25, 0.19))
	var uniform := FieldMaterials.textured_material(Color.WHITE, 201 + int(heavy) * 12 + int(runner) * 31, [uniform_color.darkened(0.25), uniform_color, uniform_color.lightened(0.1)], 0.95)
	var armor := FieldMaterials.textured_material(Color.WHITE, 311 + int(heavy) * 7 + int(runner) * 19, [uniform_color.darkened(0.4), uniform_color.darkened(0.1), uniform_color.lightened(0.14)], 0.84)
	rig = Node3D.new()
	add_child(rig)
	var chest_mesh := BoxMesh.new()
	chest_mesh.size = Vector3(0.66 if heavy else (0.4 if runner else 0.48), 0.66 if not runner else 0.52, 0.36)
	var chest := MeshInstance3D.new()
	chest.mesh = chest_mesh
	chest.material_override = uniform
	chest.position.y = 0.92
	rig.add_child(chest)
	var armor_plate := BoxMesh.new()
	armor_plate.size = Vector3(0.42 if not heavy else 0.57, 0.43, 0.12)
	var chest_plate := MeshInstance3D.new()
	chest_plate.mesh = armor_plate
	chest_plate.material_override = armor
	chest_plate.position = Vector3(0, 0.93, -0.22)
	rig.add_child(chest_plate)
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.23
	head_mesh.height = 0.42
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.material_override = uniform
	head.position.y = 1.47
	rig.add_child(head)
	var helmet_mesh := BoxMesh.new()
	helmet_mesh.size = Vector3(0.47, 0.2, 0.43)
	var helmet := MeshInstance3D.new()
	helmet.mesh = helmet_mesh
	helmet.material_override = armor
	helmet.position = Vector3(0, 1.68, 0.0)
	rig.add_child(helmet)
	var visor_mesh := BoxMesh.new()
	visor_mesh.size = Vector3(0.32, 0.08, 0.08)
	var visor := MeshInstance3D.new()
	visor.mesh = visor_mesh
	visor.material_override = _mat(Color(0.08, 0.1, 0.09))
	visor.position = Vector3(0, 1.48, -0.22)
	rig.add_child(visor)
	for side in [-1.0, 1.0]:
		var leg_mesh := BoxMesh.new()
		leg_mesh.size = Vector3(0.18, 0.62, 0.2)
		var leg := MeshInstance3D.new()
		leg.mesh = leg_mesh
		leg.material_override = uniform
		leg.position = Vector3(side * 0.14, 0.4, 0)
		rig.add_child(leg)
		var knee_mesh := BoxMesh.new()
		knee_mesh.size = Vector3(0.2, 0.17, 0.24)
		var knee_pad := MeshInstance3D.new()
		knee_pad.mesh = knee_mesh
		knee_pad.material_override = _mat(Color(0.16, 0.17, 0.14))
		knee_pad.position = Vector3(side * 0.14, 0.49, -0.11)
		rig.add_child(knee_pad)
		var boot_mesh := BoxMesh.new()
		boot_mesh.size = Vector3(0.2, 0.16, 0.3)
		var boot := MeshInstance3D.new()
		boot.mesh = boot_mesh
		boot.material_override = _mat(Color(0.12, 0.12, 0.1))
		boot.position = Vector3(side * 0.14, 0.11, -0.06)
		rig.add_child(boot)
	var strap_mesh := BoxMesh.new()
	strap_mesh.size = Vector3(0.12, 0.28, 0.42)
	var strap := MeshInstance3D.new()
	strap.mesh = strap_mesh
	strap.material_override = _mat(Color(0.15, 0.16, 0.14))
	strap.position = Vector3(0.38, 1.02, 0)
	rig.add_child(strap)
	var backpack_mesh := BoxMesh.new()
	backpack_mesh.size = Vector3(0.42, 0.48, 0.22)
	var backpack := MeshInstance3D.new()
	backpack.mesh = backpack_mesh
	backpack.material_override = armor
	backpack.position = Vector3(0, 1.0, 0.27)
	rig.add_child(backpack)
	for pouch_x in [-0.23, 0.0, 0.23]:
		var pouch_mesh := BoxMesh.new()
		pouch_mesh.size = Vector3(0.14, 0.18, 0.1)
		var pouch := MeshInstance3D.new()
		pouch.mesh = pouch_mesh
		pouch.material_override = _mat(Color(0.23, 0.22, 0.16))
		pouch.position = Vector3(pouch_x, 0.94, -0.27)
		rig.add_child(pouch)
	_build_weapon(uniform)
	max_health = health
	_create_health_display()

func _create_tank_visual() -> void:
	var hull_material := _mat(Color(0.25, 0.31, 0.22))
	var edge_material := _mat(Color(0.15, 0.19, 0.14))
	var metal_material := _mat(Color(0.12, 0.14, 0.12))
	_add_vehicle_box(self, Vector3(0, 0.88, 0), Vector3(2.5, 1.05, 3.8), hull_material)
	_add_vehicle_box(self, Vector3(0, 1.44, 0.12), Vector3(1.95, 0.3, 2.5), _mat(Color(0.32, 0.38, 0.26)))
	for side in [-1.0, 1.0]:
		_add_vehicle_box(self, Vector3(side * 1.37, 0.52, 0), Vector3(0.42, 0.86, 4.35), edge_material)
		for track_z in [-1.5, -0.75, 0.0, 0.75, 1.5]:
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = 0.28
			wheel_mesh.bottom_radius = 0.28
			wheel_mesh.height = 0.13
			var wheel := MeshInstance3D.new()
			wheel.mesh = wheel_mesh
			wheel.material_override = metal_material
			wheel.position = Vector3(side * 1.61, 0.47, track_z)
			wheel.rotation.z = PI * 0.5
			add_child(wheel)
		_add_vehicle_box(self, Vector3(side * 0.88, 1.12, -1.6), Vector3(0.32, 0.32, 0.35), _mat(Color(0.92, 0.56, 0.14)))
		_add_vehicle_box(self, Vector3(side * 0.82, 1.15, 1.82), Vector3(0.35, 0.32, 0.16), _mat(Color(0.62, 0.08, 0.045)))
	tank_turret = Node3D.new()
	tank_turret.position = Vector3(0, 1.68, -0.12)
	add_child(tank_turret)
	_add_vehicle_box(tank_turret, Vector3(0, 0.12, 0), Vector3(1.58, 0.56, 1.75), hull_material)
	_add_vehicle_box(tank_turret, Vector3(0, 0.18, -1.2), Vector3(0.26, 0.24, 2.25), metal_material)
	_add_vehicle_box(tank_turret, Vector3(0, 0.22, -2.2), Vector3(0.34, 0.32, 0.42), edge_material)
	_add_vehicle_box(tank_turret, Vector3(-0.5, 0.48, 0.32), Vector3(0.52, 0.16, 0.58), _mat(Color(0.22, 0.28, 0.2)))
	_add_vehicle_box(self, Vector3(0, 1.68, 1.75), Vector3(0.24, 0.72, 0.3), edge_material)

func _create_helicopter_visual() -> void:
	var hull := _mat(Color(0.24, 0.29, 0.24))
	var trim := _mat(Color(0.12, 0.15, 0.14))
	var glass := _mat(Color(0.24, 0.43, 0.48))
	glass.roughness = 0.24
	_add_vehicle_box(self, Vector3(0, 0, 0.05), Vector3(1.55, 1.15, 2.7), hull)
	_add_vehicle_box(self, Vector3(0, -0.02, -1.28), Vector3(1.28, 0.85, 1.0), glass)
	_add_vehicle_box(self, Vector3(0, 0.12, 2.05), Vector3(0.28, 0.32, 3.45), hull)
	_add_vehicle_box(self, Vector3(0, 0.12, 3.72), Vector3(1.0, 0.16, 0.5), trim)
	_add_vehicle_box(self, Vector3(0.18, -0.24, -1.55), Vector3(0.34, 0.18, 0.72), _mat(Color(0.09, 0.12, 0.13)))
	_add_vehicle_box(self, Vector3(-0.18, -0.24, -1.55), Vector3(0.34, 0.18, 0.72), _mat(Color(0.09, 0.12, 0.13)))
	for side in [-1.0, 1.0]:
		_add_vehicle_box(self, Vector3(side * 1.15, -0.05, -0.05), Vector3(1.0, 0.16, 0.38), trim)
		_add_vehicle_box(self, Vector3(side * 1.58, -0.34, -0.08), Vector3(0.18, 0.14, 0.18), _mat(Color(0.74, 0.12, 0.08)))
	helicopter_rotor = Node3D.new()
	helicopter_rotor.position = Vector3(0, 0.72, 0.0)
	add_child(helicopter_rotor)
	_add_vehicle_box(helicopter_rotor, Vector3(0, 0, 0), Vector3(0.18, 0.62, 0.18), trim)
	_add_vehicle_box(helicopter_rotor, Vector3(0, 0.38, 0), Vector3(8.2, 0.12, 0.24), trim)
	_add_vehicle_box(helicopter_rotor, Vector3(0, 0.38, 0), Vector3(0.24, 0.12, 8.2), trim)
	helicopter_tail_rotor = Node3D.new()
	helicopter_tail_rotor.position = Vector3(0.24, 0.18, 3.68)
	add_child(helicopter_tail_rotor)
	_add_vehicle_box(helicopter_tail_rotor, Vector3.ZERO, Vector3(0.12, 1.25, 0.12), trim)
	_add_vehicle_box(helicopter_tail_rotor, Vector3.ZERO, Vector3(0.82, 0.12, 0.12), trim)
	_add_vehicle_box(self, Vector3(0, -0.5, 0.0), Vector3(1.15, 0.13, 2.7), _mat(Color(0.12, 0.15, 0.13)))

func _add_vehicle_box(parent: Node3D, at: Vector3, dimensions: Vector3, material: Material) -> void:
	var box_mesh := BoxMesh.new()
	box_mesh.size = dimensions
	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = box_mesh
	mesh_node.material_override = material
	mesh_node.position = at
	parent.add_child(mesh_node)

func _create_health_display() -> void:
	health_label = Label3D.new()
	health_label.font = ThemeDB.fallback_font
	health_label.position = Vector3(0, 2.0, 0)
	health_label.font_size = 42
	health_label.pixel_size = 0.005
	health_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	health_label.outline_size = 8
	health_label.outline_modulate = Color(0.03, 0.02, 0.02, 0.95)
	health_label.modulate = Color(1.0, 0.4, 0.27)
	health_label.visible = false
	add_child(health_label)
	hit_material = StandardMaterial3D.new()
	hit_material.albedo_color = Color(1.0, 0.2, 0.1)
	hit_material.emission_enabled = true
	hit_material.emission = Color(0.8, 0.04, 0.01)
	_update_health_display()

func _build_weapon(material: Material) -> void:
	var rifle := Node3D.new()
	rifle.position = Vector3(0.2, 1.08, -0.3)
	rifle.scale = Vector3.ONE * 0.68
	var weapon_parent: Node3D = rig if is_instance_valid(rig) else self
	weapon_parent.add_child(rifle)
	var metal := _mat(Color(0.1, 0.11, 0.1))
	var olive := _mat(Color(0.23, 0.27, 0.19))
	_add_weapon_box(rifle, Vector3(0, 0, 0), Vector3(0.17, 0.18, 0.48), metal)
	_add_weapon_box(rifle, Vector3(0, -0.02, -0.37), Vector3(0.09, 0.09, 0.45), metal)
	_add_weapon_box(rifle, Vector3(0, 0.02, -0.67), Vector3(0.13, 0.13, 0.2), metal)
	_add_weapon_box(rifle, Vector3(0, 0.01, 0.27), Vector3(0.15, 0.13, 0.26), material)
	_add_weapon_box(rifle, Vector3(0, -0.16, 0.1), Vector3(0.14, 0.3, 0.17), metal)
	_add_weapon_box(rifle, Vector3(0, -0.04, -0.08), Vector3(0.18, 0.2, 0.2), olive)
	_add_weapon_box(rifle, Vector3(0.19, -0.16, -0.06), Vector3(0.18, 0.3, 0.22), olive)
	_add_weapon_box(rifle, Vector3(0, 0.16, -0.1), Vector3(0.2, 0.07, 0.6), metal)
	_add_weapon_box(rifle, Vector3(0, 0.25, -0.13), Vector3(0.18, 0.16, 0.3), olive)

func _hide_model_weapons(model: Node3D) -> void:
	for weapon_name in ["AK", "Pistol", "SMG", "Shotgun", "Sniper", "Sniper_2", "Revolver", "Revolver_Small", "RocketLauncher", "GrenadeLauncher", "ShortCannon", "Knife_1", "Knife_2", "Shovel"]:
		var weapon_node := model.find_child(weapon_name, true, false)
		if weapon_node:
			weapon_node.visible = false

func _add_weapon_box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	piece.position = at
	parent.add_child(piece)

func _process(delta: float) -> void:
	_update_camera_quality(delta)
	if camera_quality_active:
		if is_instance_valid(helicopter_rotor): helicopter_rotor.rotation.y += delta * 24.0
		if is_instance_valid(helicopter_tail_rotor): helicopter_tail_rotor.rotation.x += delta * 26.0
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if camera_quality_active and horizontal_speed > 0.3:
		walk_clock += delta * horizontal_speed * 2.2
	if camera_quality_active and rig:
		rig.position.y = sin(walk_clock * 2.0) * 0.045 if horizontal_speed > 0.3 else 0.0
	health_bar_time = maxf(0.0, health_bar_time - delta)
	hit_flash_time = maxf(0.0, hit_flash_time - delta)
	shoot_animation_time = maxf(0.0, shoot_animation_time - delta)
	if not camera_quality_active:
		if is_instance_valid(health_label): health_label.visible = false
		return
	if is_instance_valid(health_label): health_label.visible = health_bar_time > 0.0
	if (hit_flash_time > 0.0) != flashing:
		flashing = hit_flash_time > 0.0
		for mesh in find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).material_overlay = hit_material if flashing else null
	for wheel in tank_wheels:
		wheel.rotation.x -= delta * horizontal_speed / 0.34
	if is_instance_valid(character_model):
		if health_bar_time > 2.6:
			_play_character_animation("HitReact")
		elif shoot_animation_time > 0.0:
			_play_character_animation("Idle_Shoot" if horizontal_speed < 0.3 else "Run_Shoot")
		elif horizontal_speed > 0.3:
			_play_character_animation("Run_Gun")
		else:
			_play_character_animation("Idle")

func _update_camera_quality(delta: float) -> void:
	if not is_instance_valid(game):
		camera_quality_active = true
		return
	camera_quality_check_wait -= delta
	if camera_quality_check_wait > 0.0:
		return
	camera_quality_check_wait = randf_range(0.2, 0.32)
	var detailed_now: bool = game.call("is_actor_in_quality_view", self)
	if detailed_now == camera_quality_active:
		return
	camera_quality_active = detailed_now
	if is_instance_valid(character_animator):
		if camera_quality_active:
			character_animator.play()
		else:
			character_animator.pause()
	if camera_quality_active:
		target_refresh_wait = minf(target_refresh_wait, 0.18)
		melee_scan_wait = minf(melee_scan_wait, 0.1)

func set_path(points: Array[Vector3]) -> void:
	path = points
	path_index = 0

func _physics_process(delta: float) -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.hq):
		return
	attack_wait = maxf(0.0, attack_wait - delta)
	no_shot_time += delta
	wire_damage_wait = maxf(0.0, wire_damage_wait - delta)
	wire_slow_time = maxf(0.0, wire_slow_time - delta)
	var decision_rate := 1.0 if camera_quality_active else 0.45
	target_refresh_wait -= delta * decision_rate
	cover_wait -= delta
	if cover_time > 0.0:
		cover_time -= delta
		if cover_time <= 0.0:
			path_goal = Vector3.INF
			target_refresh_wait = 0.0
	elif flank_side != 0.0 and not path.is_empty() and path_index >= path.size():
		flank_side = 0.0
		path_goal = Vector3.INF
		target_refresh_wait = 0.0
	if cover_time <= 0.0 and (target_refresh_wait <= 0.0 or not is_instance_valid(objective)):
		var previous_target := objective
		objective = _choose_objective()
		target_refresh_wait = 1.1 if runner else 1.6
		if is_instance_valid(objective) and (objective != previous_target or objective.global_position.distance_to(path_goal) > 2.0):
			path_goal = objective.global_position
			if not is_helicopter:
				var destination := objective.global_position
				if not (heavy or is_tank or is_sniper) and global_position.distance_to(destination) > 20.0:
					var away := (global_position - destination).normalized()
					if flank_side != 0.0:
						destination += away.rotated(Vector3.UP, flank_side * 1.2) * 14.0
						destination.x = clampf(destination.x, -44.0, 44.0)
						destination.z = clampf(destination.z, -44.0, 44.0)
				else:
					flank_side = 0.0
				path = game.call("_find_path", global_position, destination)
			path_index = 0
	var goal: Vector3 = objective.global_position if is_instance_valid(objective) else game.hq.global_position
	if not is_helicopter and path_index < path.size():
		var waypoint := path[path_index]
		if global_position.distance_to(waypoint) < 0.8:
			path_index += 1
		else:
			goal = waypoint
	var direction := global_position.direction_to(Vector3(goal.x, global_position.y, goal.z))
	if is_helicopter:
		var air_direction := Vector3(goal.x, global_position.y, goal.z) - global_position
		if air_direction.length() > 17.0:
			velocity.x = air_direction.normalized().x * speed
			velocity.z = air_direction.normalized().z * speed
		else:
			velocity.x = 0.0
			velocity.z = 0.0
		velocity.y = clampf((hover_height - global_position.y) * 2.2, -3.0, 3.0)
	elif is_sniper and global_position.distance_to(game.hq.global_position) < (28.0 if no_shot_time < 8.0 else 8.0):
		velocity.x = 0.0
		velocity.z = 0.0
	else:
		var ground_speed := speed * (0.38 if wire_slow_time > 0.0 else 1.0)
		velocity.x = direction.x * ground_speed
		velocity.z = direction.z * ground_speed
	if not is_sniper and direction.length_squared() > 0.01 and shoot_animation_time <= 0.0:
		look_at(Vector3(global_position.x + direction.x, global_position.y, global_position.z + direction.z), Vector3.UP)
	if is_helicopter:
		pass
	elif not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = 0.0
	if cover_time > 0.0 and path_index >= path.size():
		velocity.x = 0.0
		velocity.z = 0.0
	if is_helicopter or not is_on_floor() or velocity.length_squared() > 0.0001:
		move_and_slide()
	if not is_helicopter:
		for structure in game.buildings:
			if not is_instance_valid(structure) or structure.get_meta("building_id", "") != "barbed_wire": continue
			var wire_local: Vector3 = structure.to_local(global_position)
			var wire_footprint: Vector2 = structure.get_meta("model_footprint", structure.get_meta("footprint"))
			if absf(wire_local.x) <= wire_footprint.x * 0.5 and absf(wire_local.z) <= wire_footprint.y * 0.5:
				wire_slow_time = 0.8
				if wire_damage_wait <= 0.0:
					health = maxf(1.0, health - 8.0)
					health_bar_time = 1.0
					_update_health_display()
					wire_damage_wait = 0.8
				break
	var ranged_target := objective
	var ranged_limit := 78.0 if is_helicopter else (92.0 if is_sniper else (34.0 if is_tank else (23.0 if heavy else 19.0)))
	if is_instance_valid(ranged_target) and global_position.distance_to(ranged_target.global_position) < ranged_limit and attack_wait <= 0.0:
		var target_point := ranged_target.global_position + Vector3.UP * 1.0
		var muzzle: Vector3
		if is_helicopter:
			look_at(Vector3(target_point.x, global_position.y, target_point.z), Vector3.UP)
			muzzle = global_transform * Vector3(0.0, -0.25, -2.1)
		elif is_tank and is_instance_valid(tank_turret):
			tank_turret.look_at(target_point, Vector3.UP)
			muzzle = tank_turret.to_global(Vector3(0.0, 0.18, -2.38))
		else:
			look_at(Vector3(target_point.x, global_position.y, target_point.z), Vector3.UP)
			muzzle = global_transform * Vector3(0.2, 1.08, -0.9)
		var ray := PhysicsRayQueryParameters3D.create(muzzle, target_point)
		ray.exclude = [get_rid()]
		var sight := get_world_3d().direct_space_state.intersect_ray(ray)
		if not sight.is_empty() and sight.collider == ranged_target:
			var aim_direction := (target_point - muzzle).normalized()
			if is_tank:
				game.call("spawn_bullet", self, muzzle, aim_direction, 32.0, damage, "enemy_explosive", Color(1.0, 0.32, 0.08))
				game.call("spawn_muzzle_flash", muzzle, Color(1.0, 0.58, 0.18))
			else:
				game.call("spawn_bullet", self, muzzle, aim_direction, 95.0 if is_sniper else (58.0 if is_helicopter else (38.0 if not heavy else 44.0)), damage * (1.0 if is_sniper or is_helicopter else 0.48), "enemy", Color(1.0, 0.22, 0.11))
				game.call("spawn_muzzle_flash", muzzle, Color(1.0, 0.28, 0.12))
			game.call("play_sfx", "enemy", muzzle)
			no_shot_time = 0.0
			shoot_animation_time = 0.34
			attack_wait = 0.52 if is_helicopter else (2.6 if is_sniper else (2.3 if is_tank else (0.24 if not heavy else 0.34)))
			velocity.x *= 0.3
			velocity.z *= 0.3
			return
	melee_scan_wait -= delta * decision_rate
	var melee_target_lost := is_instance_valid(melee_target) and melee_target.is_queued_for_deletion()
	if not is_instance_valid(melee_target) or melee_target_lost:
		melee_target = null
	if melee_scan_wait <= 0.0 or melee_target_lost:
		melee_target = null
		melee_target_is_unit = false
		var target_dist := 2.35
		for building in game.buildings:
			if not is_instance_valid(building) or building.is_queued_for_deletion():
				continue
			var local_position: Vector3 = building.to_local(global_position)
			var footprint: Vector2 = building.get_meta("model_footprint", building.get_meta("footprint"))
			var edge_x := maxf(0.0, absf(local_position.x) - footprint.x * 0.5)
			var edge_z := maxf(0.0, absf(local_position.z) - footprint.y * 0.5)
			var dist_squared := edge_x * edge_x + edge_z * edge_z
			if dist_squared < target_dist * target_dist:
				target_dist = sqrt(dist_squared)
				melee_target = building
		for defender in game.call("get_cached_defender_actors"):
			if not is_instance_valid(defender) or defender.is_queued_for_deletion():
				continue
			var defender_distance_squared: float = global_position.distance_squared_to(defender.global_position)
			if defender_distance_squared < target_dist * target_dist:
				target_dist = sqrt(defender_distance_squared)
				melee_target = defender
				melee_target_is_unit = true
		melee_scan_wait = float(game.call("get_melee_scan_interval")) + randf_range(0.0, 0.06)
	if is_instance_valid(melee_target) and attack_wait <= 0.0:
		if melee_target_is_unit:
			melee_target.call("take_damage", damage * 0.7)
		else:
			melee_target.call("damage_building", damage)
		game.call("play_sfx", "hurt", global_position)
		attack_wait = 0.9
		velocity.x = 0.0
		velocity.z = 0.0

func _choose_objective() -> Node3D:
	var candidates: Array[Node3D] = []
	for defender in game.call("get_cached_defender_actors"):
		if is_instance_valid(defender) and float(defender.get("health")) > 0.0:
			candidates.append(defender)
	for building in game.buildings:
		if is_instance_valid(building): candidates.append(building)
	if is_instance_valid(game.hq) and not candidates.has(game.hq): candidates.append(game.hq)
	var best: Node3D = game.hq
	var best_score := INF
	for candidate in candidates:
		var distance := global_position.distance_to(candidate.global_position)
		var weight := 1.0
		var is_structure := candidate.is_in_group("buildings")
		var is_hq: bool = candidate == game.hq
		if is_sniper:
			weight = 0.22 if candidate == game.commander else (0.38 if not is_structure else (0.48 if candidate.get_meta("building_id", "") in ["turret", "sniper"] else (0.85 if is_hq else 1.35)))
		elif runner:
			weight = 0.48 if candidate == game.commander else (0.62 if not is_structure else (1.45 if not is_hq else 1.6))
		elif heavy:
			weight = 0.58 if is_hq else (0.82 if is_structure else 1.25)
		elif is_helicopter:
			weight = 0.38 if candidate == game.commander else (0.62 if not is_structure else (0.68 if candidate.get_meta("building_id", "") in ["turret", "sniper"] else (0.82 if is_hq else 1.0)))
		elif is_tank:
			weight = 0.52 if is_hq else (0.9 if is_structure else 1.18)
		else:
			weight = 0.72 if candidate.get_meta("building_id", "") in ["turret", "sniper"] else (1.0 if is_structure else 0.88)
		var score := distance * weight
		if score < best_score:
			best_score = score
			best = candidate
	return best

func take_damage(amount: float, score_points: int = 25) -> void:
	if health <= 0.0: return
	health = maxf(0.0, health - amount)
	health_bar_time = 3.0
	hit_flash_time = 0.14
	_update_health_display()
	if is_instance_valid(game): game.call("spawn_muzzle_flash", global_position + Vector3.UP * 0.95, Color(1.0, 0.22, 0.12))
	if health <= 0.0:
		game.enemy_destroyed(self, score_points)
	elif cover_wait <= 0.0 and not (heavy or is_tank or is_sniper or is_helicopter):
		_take_cover()

func _take_cover() -> void:
	if not is_instance_valid(objective): return
	var best := Vector3.INF
	var best_distance := 10.0
	for structure in game.buildings:
		if not is_instance_valid(structure) or structure == objective: continue
		if structure.get_meta("building_id") in ["barbed_wire", "gate"]: continue
		var footprint: Vector2 = structure.get_meta("footprint")
		var away: Vector3 = (structure.global_position - objective.global_position).normalized()
		var spot: Vector3 = structure.global_position + away * (maxf(footprint.x, footprint.y) * 0.5 + 1.2)
		var distance := global_position.distance_to(spot)
		if distance < best_distance:
			best_distance = distance
			best = spot
	if best == Vector3.INF: return
	path = game.call("_find_path", global_position, best)
	path_index = 0
	cover_time = 3.0
	cover_wait = 8.0

func _play_character_animation(requested: String) -> void:
	Visuals.play(character_animator, requested, Vector2(velocity.x, velocity.z).length())

func _update_health_display() -> void:
	if not is_instance_valid(health_label): return
	var filled := clampi(ceili((health / maxf(1.0, max_health)) * 8.0), 0, 8)
	health_label.text = "[%s%s] %d" % ["■".repeat(filled), "□".repeat(8 - filled), ceili(health)]

func _mat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material
