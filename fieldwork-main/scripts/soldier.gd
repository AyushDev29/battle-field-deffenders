extends CharacterBody3D

const FieldMaterials = preload("res://scripts/field_materials.gd")
const Visuals = preload("res://scripts/visuals.gd")
const SOLDIER_MODEL_PATH := "res://assets/models/enemy_raider.glb"

var game
var is_player := false
var is_commander := false
var command_position := Vector3.ZERO
var guard_anchor := Vector3.ZERO
var micro_target := Vector3.ZERO
var micro_wait := 0.0
var has_command := false
var wall_post := false
var command_path: Array[Vector3] = []
var command_path_index := 0
var follow_commander := false
var follow_refresh_wait := 0.0
var health := 100.0
var max_health := 100.0
var level := 1
var health_label: Label3D
var health_bar_time := 0.0
var hit_flash_time := 0.0
var flashing := false
var hit_material: StandardMaterial3D
var character_model: Node3D
var character_animator: AnimationPlayer
var uses_character_model := false
var shoot_animation_time := 0.0
var is_dead := false
var fire_timer := 0.0
var walk_clock := 0.0
var recoil := 0.0
var guard_range := 17.0
var guard_damage := 12.0
var guard_delay := 0.22
var guard_target: Node3D
var guard_scan_wait := 0.0
var camera_quality_active := true
var camera_quality_check_wait := 0.0
const CLASSES := [["RIFLEMAN", 17.0, 12.0, 0.22, 1.0], ["SNIPER", 34.0, 55.0, 1.6, 0.8]]
var kick := Vector3.ZERO
var flash_sprite: Sprite3D
var muzzle_flash_timer := 0.0
var camera_pivot: Node3D
var view_camera: Camera3D
var weapon_root: Node3D
var left_leg: MeshInstance3D
var right_leg: MeshInstance3D
var left_arm: MeshInstance3D
var right_arm: MeshInstance3D
var muzzle_flash: MeshInstance3D
var look_pitch := -0.12
var is_aiming := false
var has_scope := true
var magazine_size := 60
var ammo := 60
var reserve_ammo := 180
var current_weapon := "machinegun"
var sniper_ammo := 8
var sniper_reserve := 32
var scope_zoom := 3
var machinegun_ammo := 60
var machinegun_reserve := 180
var pistol_ammo := 12
var pistol_reserve := 48
var machinegun_visual: Node3D
var pistol_visual: Node3D
var sniper_visual: Node3D
var is_reloading := false
var reload_remaining := 0.0
var grenades_left := 3
var grenade_cooldown := 0.0
var weapon_default_position := Vector3(0.2, 1.12, -0.4)
var weapon_default_rotation := Vector3.ZERO
var jump_requested := false
const SPEED := 5.2
const GRAVITY := 18.0

func _ready() -> void:
	guard_anchor = global_position
	micro_target = guard_anchor
	micro_wait = randf_range(0.5, 1.8)
	# Stagger inexpensive target scans across the squad instead of making every
	# soldier walk the full enemy list on every physics frame.
	guard_scan_wait = randf_range(0.0, 0.24)
	camera_quality_check_wait = randf_range(0.0, 0.24)
	add_to_group("defenders")
	var body_shape := CapsuleShape3D.new()
	body_shape.radius = 0.32
	body_shape.height = 1.55
	var collision := CollisionShape3D.new()
	collision.shape = body_shape
	collision.position.y = 0.82
	add_child(collision)
	_make_visuals()
	max_health = health
	_create_health_display()
	if is_player:
		_create_player_camera()

func _create_player_camera() -> void:
	if is_instance_valid(camera_pivot):
		return
	camera_pivot = Node3D.new()
	camera_pivot.position = Vector3(0, 1.58, 0)
	add_child(camera_pivot)
	view_camera = Camera3D.new()
	view_camera.position = Vector3.ZERO
	view_camera.fov = 82.0
	view_camera.current = true
	camera_pivot.add_child(view_camera)
	camera_pivot.rotation.x = look_pitch
	if is_instance_valid(weapon_root):
		weapon_root.reparent(view_camera)
		weapon_root.visible = true
		weapon_root.position = Vector3(0.32, -0.31, -0.62)
		weapon_root.rotation = Vector3.ZERO
		if is_instance_valid(machinegun_visual): machinegun_visual.scale = Vector3.ONE
		if is_instance_valid(pistol_visual): pistol_visual.scale = Vector3.ONE
		weapon_root.set_meta("base_position", weapon_root.position)
		weapon_root.set_meta("base_z", weapon_root.position.z)
	for child in get_children():
		if child is MeshInstance3D:
			child.visible = false
	if is_instance_valid(character_model): character_model.visible = false

func enter_player_mode() -> void:
	is_player = true
	_create_player_camera()
	set_process_unhandled_input(true)

func exit_player_mode() -> void:
	is_player = false
	is_aiming = false
	if is_instance_valid(weapon_root) and is_instance_valid(camera_pivot):
		weapon_root.reparent(self)
		weapon_root.visible = not uses_character_model
		weapon_root.position = weapon_default_position
		weapon_root.rotation = weapon_default_rotation
		if is_instance_valid(machinegun_visual): machinegun_visual.scale = Vector3.ONE * 0.68
		if is_instance_valid(pistol_visual): pistol_visual.scale = Vector3.ONE * 0.76
		weapon_root.set_meta("base_z", weapon_default_position.z)
	for child in get_children():
		if child is MeshInstance3D:
			child.visible = true
	if is_instance_valid(character_model): character_model.visible = true
	if is_instance_valid(camera_pivot):
		camera_pivot.queue_free()
	view_camera = null
	camera_pivot = null
	set_process_unhandled_input(false)

func _make_visuals() -> void:
	var model_resource := load(SOLDIER_MODEL_PATH)
	if model_resource is PackedScene:
		character_model = (model_resource as PackedScene).instantiate() as Node3D
		if character_model:
			uses_character_model = true
			character_model.name = "SoldierModel"
			character_model.scale = Vector3.ONE * (0.84 if not is_commander else 0.86)
			# The shared GLB is authored facing +Z; Node3D.look_at aims along -Z.
			character_model.rotation.y = PI
			add_child(character_model)
			_hide_model_weapons(character_model)
			Visuals.dress_character(character_model, "commander" if is_commander else "soldier", _weapon_model_for_troop())
			var animation_nodes := character_model.find_children("*", "AnimationPlayer", true, false)
			if not animation_nodes.is_empty(): character_animator = animation_nodes[0] as AnimationPlayer
			_play_character_animation("Idle")
			# The character asset already carries the squad's third-person weapon.
			# Keep the procedural gun only for the first-person view; otherwise it
			# sits over the detailed weapon and appears as a black block on the rig.
			_build_weapon(_mat(Color(0.12, 0.15, 0.12)))
			weapon_root.visible = false
			var sleeve: Color = Visuals.PALETTES["commander" if is_commander else "soldier"]["uniform"]
			sniper_visual = Node3D.new()
			sniper_visual.name = "SniperView"
			sniper_visual.visible = false
			weapon_root.add_child(sniper_visual)
			Visuals.view_gun(machinegun_visual, muzzle_flash, character_model, "AK", 0.26, Vector3(0, -0.02, -0.32), sleeve)
			Visuals.view_gun(pistol_visual, null, character_model, "Pistol", 0.052, Vector3(0, -0.02, -0.04), sleeve)
			Visuals.view_gun(sniper_visual, null, character_model, "Sniper", 0.2, Vector3(0, -0.02, -0.36), sleeve)
			# The rifle in the model's hand is shown instead of the floating box gun.
			weapon_root.visible = false
			_update_weapon_visuals()
			return
	_make_procedural_visuals()

func _make_procedural_visuals() -> void:
	var uniform := FieldMaterials.textured_material(Color.WHITE, 17 if is_commander else 8, [Color(0.15, 0.2, 0.15), Color(0.28, 0.34, 0.22), Color(0.4, 0.36, 0.24), Color(0.49, 0.47, 0.35)], 0.94)
	var vest := FieldMaterials.textured_material(Color.WHITE, 34 if is_commander else 21, [Color(0.13, 0.17, 0.14), Color(0.25, 0.29, 0.22), Color(0.36, 0.35, 0.27)], 0.88)
	var dark := _mat(Color(0.12, 0.15, 0.13))
	_add_box(Vector3(0, 1.02, 0), Vector3(0.62, 0.72, 0.34), uniform)
	_add_box(Vector3(0, 1.0, -0.2), Vector3(0.68, 0.48, 0.19), vest)
	_add_box(Vector3(0, 0.65, -0.23), Vector3(0.58, 0.16, 0.2), dark)
	for pouch_x in [-0.24, 0.0, 0.24]:
		_add_box(Vector3(pouch_x, 1.0, -0.32), Vector3(0.16, 0.2, 0.12), _mat(Color(0.31, 0.34, 0.26)))
	_add_box(Vector3(0, 1.47, 0), Vector3(0.39, 0.36, 0.36), uniform)
	_add_box(Vector3(0.05, 1.5, -0.19), Vector3(0.43, 0.1, 0.4), dark)
	_add_box(Vector3(0, 1.68, 0.02), Vector3(0.44, 0.14, 0.4), _mat(Color(0.19, 0.24, 0.17)))
	_add_box(Vector3(0.0, 1.47, -0.21), Vector3(0.26, 0.08, 0.1), _mat(Color(0.12, 0.14, 0.13)))
	left_leg = _add_box(Vector3(-0.16, 0.39, 0), Vector3(0.2, 0.66, 0.22), dark)
	right_leg = _add_box(Vector3(0.16, 0.39, 0), Vector3(0.2, 0.66, 0.22), dark)
	_add_box(Vector3(-0.16, 0.55, -0.13), Vector3(0.23, 0.19, 0.1), _mat(Color(0.34, 0.35, 0.29)))
	_add_box(Vector3(0.16, 0.55, -0.13), Vector3(0.23, 0.19, 0.1), _mat(Color(0.34, 0.35, 0.29)))
	_add_box(Vector3(-0.16, 0.1, -0.02), Vector3(0.24, 0.16, 0.34), _mat(Color(0.1, 0.12, 0.1)))
	_add_box(Vector3(0.16, 0.1, -0.02), Vector3(0.24, 0.16, 0.34), _mat(Color(0.1, 0.12, 0.1)))
	left_arm = _add_box(Vector3(-0.42, 1.05, -0.13), Vector3(0.18, 0.52, 0.18), uniform)
	right_arm = _add_box(Vector3(0.42, 1.05, -0.13), Vector3(0.18, 0.52, 0.18), uniform)
	_add_box(Vector3(-0.43, 1.28, -0.13), Vector3(0.21, 0.23, 0.22), vest)
	_add_box(Vector3(0.43, 1.28, -0.13), Vector3(0.21, 0.23, 0.22), vest)
	_add_box(Vector3(0.0, 1.0, 0.24), Vector3(0.48, 0.48, 0.2), _mat(Color(0.17, 0.21, 0.16)))
	if is_commander:
		_add_box(Vector3(0, 1.69, 0), Vector3(0.5, 0.17, 0.43), _mat(Color(0.19, 0.25, 0.17)))
		_add_box(Vector3(0, 1.77, -0.02), Vector3(0.42, 0.045, 0.35), _mat(Color(0.77, 0.61, 0.27)))
		_add_box(Vector3(0, 1.03, 0.27), Vector3(0.38, 0.45, 0.2), _mat(Color(0.15, 0.2, 0.15)))
		_add_box(Vector3(0.03, 1.45, 0.31), Vector3(0.045, 0.6, 0.045), _mat(Color(0.65, 0.66, 0.58)))
		_add_box(Vector3(-0.32, 1.22, -0.16), Vector3(0.1, 0.23, 0.23), _mat(Color(0.7, 0.59, 0.3)))
	_build_weapon(dark)

func _build_weapon(dark: Material) -> void:
	weapon_root = Node3D.new()
	weapon_root.position = Vector3(0.2, 1.12, -0.4)
	weapon_root.rotation_degrees.x = -2.0
	weapon_default_position = weapon_root.position
	weapon_default_rotation = weapon_root.rotation
	add_child(weapon_root)
	var metal := _mat(Color(0.12, 0.14, 0.13))
	var edge := _mat(Color(0.27, 0.3, 0.26))
	machinegun_visual = Node3D.new()
	machinegun_visual.name = "MachineGunView"
	weapon_root.add_child(machinegun_visual)
	_add_box_under(machinegun_visual, Vector3(-0.17, -0.1, -0.22), Vector3(0.2, 0.18, 0.32), dark)
	_add_box_under(machinegun_visual, Vector3(0.15, -0.13, -0.08), Vector3(0.18, 0.17, 0.28), dark)
	_add_box_under(machinegun_visual, Vector3(-0.16, -0.08, -0.25), Vector3(0.2, 0.17, 0.3), dark)
	_add_box_under(machinegun_visual, Vector3(0.13, -0.13, -0.06), Vector3(0.18, 0.16, 0.28), dark)
	_add_box_under(machinegun_visual, Vector3(0, 0, 0), Vector3(0.24, 0.22, 0.58), metal)
	_add_box_under(machinegun_visual, Vector3(0, 0.07, -0.03), Vector3(0.21, 0.065, 0.5), edge)
	_add_box_under(machinegun_visual, Vector3(0, 0.01, -0.47), Vector3(0.11, 0.11, 0.72), metal)
	_add_box_under(machinegun_visual, Vector3(0, 0.01, -0.88), Vector3(0.15, 0.14, 0.2), edge)
	_add_box_under(machinegun_visual, Vector3(0, -0.19, 0.13), Vector3(0.16, 0.31, 0.2), metal)
	_add_box_under(machinegun_visual, Vector3(0, -0.13, -0.12), Vector3(0.19, 0.24, 0.18), metal)
	_add_box_under(machinegun_visual, Vector3(0, 0.15, -0.14), Vector3(0.32, 0.16, 0.32), metal)
	_add_box_under(machinegun_visual, Vector3(0, 0.27, -0.14), Vector3(0.1, 0.11, 0.2), edge)
	_add_box_under(machinegun_visual, Vector3(0.2, -0.17, -0.1), Vector3(0.2, 0.3, 0.23), edge)
	_add_box_under(machinegun_visual, Vector3(0, 0.23, -0.24), Vector3(0.16, 0.06, 0.66), metal)
	_add_box_under(machinegun_visual, Vector3(0, 0.35, -0.28), Vector3(0.18, 0.17, 0.31), edge)
	_add_box_under(machinegun_visual, Vector3(0, 0.35, -0.28), Vector3(0.11, 0.11, 0.24), _mat(Color(0.08, 0.13, 0.11)))
	pistol_visual = Node3D.new()
	pistol_visual.name = "PistolView"
	pistol_visual.visible = false
	weapon_root.add_child(pistol_visual)
	_add_box_under(pistol_visual, Vector3(0, 0.0, -0.08), Vector3(0.18, 0.18, 0.38), metal)
	_add_box_under(pistol_visual, Vector3(0, 0.04, -0.29), Vector3(0.14, 0.12, 0.25), edge)
	_add_box_under(pistol_visual, Vector3(0, -0.17, 0.02), Vector3(0.13, 0.31, 0.16), dark)
	_add_box_under(pistol_visual, Vector3(0, 0.12, -0.08), Vector3(0.14, 0.055, 0.28), _mat(Color(0.29, 0.32, 0.27)))
	_add_box_under(pistol_visual, Vector3(0, 0.12, -0.31), Vector3(0.06, 0.07, 0.08), metal)
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.095
	flash_mesh.height = 0.17
	muzzle_flash = MeshInstance3D.new()
	muzzle_flash.mesh = flash_mesh
	var flash_mat := StandardMaterial3D.new()
	flash_mat.albedo_color = Color(1.0, 0.72, 0.24)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.48, 0.1)
	muzzle_flash.material_override = flash_mat
	muzzle_flash.position = Vector3(0, 0, -0.98)
	muzzle_flash.visible = false
	machinegun_visual.add_child(muzzle_flash)
	weapon_root.set_meta("base_z", weapon_root.position.z)
	_update_weapon_visuals()

func _hide_model_weapons(model: Node3D) -> void:
	for weapon_name in ["AK", "Pistol", "SMG", "Shotgun", "Sniper", "Sniper_2", "Revolver", "Revolver_Small", "RocketLauncher", "GrenadeLauncher", "ShortCannon", "Knife_1", "Knife_2", "Shovel"]:
		var weapon_node := model.find_child(weapon_name, true, false)
		if weapon_node:
			weapon_node.visible = false

func _weapon_model_for_troop() -> String:
	return "Sniper" if int(get_meta("class_index", 0)) == 1 else "AK"

func _update_weapon_visuals() -> void:
	if is_instance_valid(machinegun_visual): machinegun_visual.visible = current_weapon == "machinegun"
	if is_instance_valid(pistol_visual): pistol_visual.visible = current_weapon == "pistol"
	if is_instance_valid(sniper_visual): sniper_visual.visible = current_weapon == "sniper"
	if is_instance_valid(machinegun_visual) and not is_player:
		machinegun_visual.scale = Vector3.ONE * 0.68
	if is_instance_valid(pistol_visual) and not is_player:
		pistol_visual.scale = Vector3.ONE * 0.76

func _create_health_display() -> void:
	health_label = Label3D.new()
	health_label.font = ThemeDB.fallback_font
	health_label.position = Vector3(0, 2.05, 0)
	health_label.font_size = 42
	health_label.pixel_size = 0.005
	health_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	health_label.outline_size = 8
	health_label.outline_modulate = Color(0.03, 0.04, 0.03, 0.95)
	health_label.modulate = Color(0.55, 0.95, 0.48)
	health_label.visible = false
	add_child(health_label)
	hit_material = StandardMaterial3D.new()
	hit_material.albedo_color = Color(1.0, 0.2, 0.12)
	hit_material.emission_enabled = true
	hit_material.emission = Color(0.75, 0.04, 0.01)
	_update_health_display()

func _add_box(at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	return _add_box_under(self, at, size, material)

func _add_box_under(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.position = at
	parent.add_child(visual)
	return visual

func _process(delta: float) -> void:
	_update_camera_quality(delta)
	health_bar_time = maxf(0.0, health_bar_time - delta)
	hit_flash_time = maxf(0.0, hit_flash_time - delta)
	shoot_animation_time = maxf(0.0, shoot_animation_time - delta)
	if not camera_quality_active and not is_player:
		if is_instance_valid(health_label): health_label.visible = false
		return
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if horizontal_speed > 0.3:
		walk_clock += delta * horizontal_speed * 2.3
	var stride := clampf(horizontal_speed / SPEED, 0.0, 1.0) * 0.42
	if is_instance_valid(left_leg): left_leg.rotation.x = sin(walk_clock) * stride
	if is_instance_valid(right_leg): right_leg.rotation.x = sin(walk_clock + PI) * stride
	if is_instance_valid(left_arm): left_arm.rotation.x = sin(walk_clock + PI) * stride * 0.55
	if is_instance_valid(right_arm): right_arm.rotation.x = sin(walk_clock) * stride * 0.55
	recoil = move_toward(recoil, 0.0, delta * 1.4)
	kick = kick.lerp(Vector3.ZERO, 1.0 - exp(-11.0 * delta))
	if is_instance_valid(view_camera): view_camera.rotation = kick
	if is_instance_valid(flash_sprite): flash_sprite.visible = is_player and recoil > 0.14
	if is_instance_valid(weapon_root): weapon_root.position.z = float(weapon_root.get_meta("base_z")) + recoil
	if is_player and is_instance_valid(camera_pivot):
		camera_pivot.position.y = 1.58 + (sin(walk_clock * 2.0) * 0.025 if horizontal_speed > 0.4 else 0.0)
	if is_player and is_reloading and is_instance_valid(weapon_root):
		var reload_phase := 1.0 - clampf(reload_remaining / 1.55, 0.0, 1.0)
		var reload_curve := sin(reload_phase * PI)
		var weapon_base: Vector3 = weapon_root.get_meta("base_position", Vector3(0.32, -0.31, -0.62))
		weapon_root.position = weapon_base + Vector3(0.0, -0.34 * reload_curve, 0.09 * reload_curve)
		weapon_root.rotation.x = -0.32 * reload_curve
	elif is_player and is_instance_valid(weapon_root):
		weapon_root.rotation.x = 0.0
		weapon_root.visible = not scope_is_visible()
		var sway := 0.0 if is_aiming else clampf(horizontal_speed / SPEED, 0.0, 1.0)
		var rest: Vector3 = weapon_root.get_meta("base_position", Vector3(0.32, -0.31, -0.62))
		var held := Vector3(0.0, -0.17, -0.5) if is_aiming else rest
		weapon_root.position.x = lerpf(weapon_root.position.x, held.x + sin(walk_clock) * 0.018 * sway, 0.3)
		weapon_root.position.y = lerpf(weapon_root.position.y, held.y + absf(cos(walk_clock)) * 0.016 * sway, 0.3)
	if is_instance_valid(health_label): health_label.visible = health_bar_time > 0.0
	if (hit_flash_time > 0.0) != flashing:
		flashing = hit_flash_time > 0.0
		for mesh in find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).material_overlay = hit_material if flashing else null
	if is_instance_valid(character_model) and not is_dead:
		if health_bar_time > 2.6:
			_play_character_animation("HitReact")
		elif shoot_animation_time > 0.0:
			_play_character_animation("Idle_Shoot" if horizontal_speed < 0.3 else "Run_Shoot")
		elif horizontal_speed > 3.2:
			_play_character_animation("Run_Gun")
		elif horizontal_speed > 0.3:
			_play_character_animation("Walk")
		else:
			_play_character_animation("Idle")
	muzzle_flash_timer = maxf(0.0, muzzle_flash_timer - delta)
	if is_instance_valid(muzzle_flash): muzzle_flash.visible = muzzle_flash_timer > 0.0

func _update_camera_quality(delta: float) -> void:
	if is_player or not is_instance_valid(game):
		camera_quality_active = true
		return
	camera_quality_check_wait -= delta
	if camera_quality_check_wait > 0.0:
		return
	camera_quality_check_wait = randf_range(0.18, 0.3)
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
		guard_scan_wait = minf(guard_scan_wait, 0.05)

func _mat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.84
	return material

func set_command(at: Vector3, is_wall_post := false) -> void:
	command_position = at
	guard_anchor = at
	micro_target = at
	micro_wait = randf_range(0.5, 1.2)
	has_command = true
	wall_post = is_wall_post
	follow_commander = false
	command_path.clear()
	command_path_index = 0
	if not wall_post and is_instance_valid(game):
		command_path = game.call("_find_path", global_position, at)

func set_class(index: int) -> void:
	var data: Array = CLASSES[index % CLASSES.size()]
	set_meta("class_index", index % CLASSES.size())
	guard_range = data[1]
	guard_damage = data[2]
	guard_delay = data[3]
	max_health *= data[4]
	health = max_health

func follow_player_commander() -> void:
	follow_commander = true
	wall_post = false
	has_command = false
	command_path.clear()
	command_path_index = 0
	follow_refresh_wait = 0.0

func hold_position() -> void:
	follow_commander = false
	wall_post = false
	has_command = true
	command_position = global_position
	guard_anchor = global_position
	micro_target = guard_anchor
	micro_wait = randf_range(0.4, 1.0)
	command_path.clear()
	command_path_index = 0

func _unhandled_input(event: InputEvent) -> void:
	if not is_player:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * 0.0024)
		look_pitch = clampf(look_pitch - event.relative.y * 0.002, -0.72, 0.35)
		camera_pivot.rotation.x = look_pitch
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		is_aiming = event.pressed
		_apply_aim_view()
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if is_aiming and current_weapon in ["machinegun", "sniper"]:
			scope_zoom = clampi(scope_zoom + (1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1), 3, 6)
			_apply_aim_view()
		else:
			_switch_weapon()
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			_start_reload()
		elif event.keycode == KEY_V:
			has_scope = not has_scope
			_apply_aim_view()
			game.call("play_sfx", "radio")
		elif event.keycode == KEY_F:
			_throw_grenade()
	if event is InputEventKey and event.pressed and event.keycode == KEY_SPACE:
		jump_requested = true
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		game.return_to_command_view()
	if is_commander and event is InputEventKey and event.pressed and event.keycode == KEY_G:
		game.call("toggle_gate_near_commander")
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_shoot()

func _physics_process(delta: float) -> void:
	if not is_player:
		_update_guard(delta)
	else:
		_update_player(delta)
	var was_grounded := is_on_floor()
	if not was_grounded:
		if wall_post and not is_player:
			velocity.y = 0.0
		else:
			velocity.y -= GRAVITY * delta
	else:
		velocity.y = 5.4 if is_player and jump_requested else 0.0
		if velocity.y > 0.0: game.play_sfx("jump")
	jump_requested = false
	# Wall-post and idle defenders still scan/fire, but standing bodies no longer
	# run a full CharacterBody collision solve on every physics tick.
	if is_player or not was_grounded or velocity.length_squared() > 0.0001:
		move_and_slide()
	if is_player and not was_grounded and is_on_floor(): game.play_sfx("land")
	if is_player and was_grounded and is_on_wall() and Vector2(velocity.x, velocity.z).length() > 0.4:
		var step_transform := global_transform.translated(Vector3.UP * 0.36)
		var forward_motion := Vector3(velocity.x, 0.0, velocity.z) * delta
		if not test_move(step_transform, forward_motion):
			global_position.y += 0.36
	if health <= 0.0:
		game.defender_lost(self)

func _update_player(delta: float) -> void:
	grenade_cooldown = maxf(0.0, grenade_cooldown - delta)
	if is_reloading:
		reload_remaining -= delta
		if reload_remaining <= 0.0:
			var loaded := mini(magazine_size - ammo, reserve_ammo)
			ammo += loaded
			reserve_ammo -= loaded
			is_reloading = false
			game.call("play_sfx", "build")
	var input_vector := Vector2(
		float(Input.is_action_pressed("move_right")) - float(Input.is_action_pressed("move_left")),
		float(Input.is_action_pressed("move_back")) - float(Input.is_action_pressed("move_forward"))
	)
	var direction := (transform.basis * Vector3(input_vector.x, 0, input_vector.y)).normalized()
	var sprinting := Input.is_key_pressed(KEY_SHIFT) and not is_aiming
	var move_speed := 7.0 if sprinting else (SPEED * (0.68 if is_aiming else 1.0))
	velocity.x = move_toward(velocity.x, direction.x * move_speed, 30.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * move_speed, 30.0 * delta)
	if is_instance_valid(view_camera) and not is_aiming: view_camera.fov = 89.0 if sprinting else 82.0
	if Input.is_action_pressed("fire") and fire_timer <= 0.0 and not is_reloading:
		_shoot()
	fire_timer = maxf(0.0, fire_timer - delta)

func _update_guard(delta: float) -> void:
	fire_timer = maxf(0.0, fire_timer - delta)
	guard_scan_wait -= delta
	var target_enemy: Node3D = guard_target
	var target_lost := false
	if is_instance_valid(target_enemy):
		if target_enemy.is_queued_for_deletion() or global_position.distance_squared_to(target_enemy.global_position) > guard_range * guard_range:
			target_enemy = null
			guard_target = null
			target_lost = true
	else:
		target_enemy = null
		guard_target = null
	if target_lost:
		guard_scan_wait = minf(guard_scan_wait, 0.08)
	if guard_scan_wait <= 0.0:
		var nearest_squared := guard_range * guard_range
		target_enemy = null
		var active_enemies: Array = game.call("get_cached_enemy_actors")
		for enemy in active_enemies:
			if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
				continue
			var distance_squared := global_position.distance_squared_to(enemy.global_position)
			if distance_squared < nearest_squared:
				nearest_squared = distance_squared
				target_enemy = enemy
		guard_target = target_enemy
		var scan_scale := 1.0 if camera_quality_active else 2.25
		guard_scan_wait = float(game.call("get_guard_scan_interval")) * scan_scale + randf_range(0.0, 0.06 * scan_scale)
	if target_enemy and fire_timer <= 0.0:
		_look_at_flat(target_enemy.global_position)
		var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.62, target_enemy.global_position + Vector3.UP * 1.05)
		ray.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit and hit.collider == target_enemy:
			_look_at_flat(target_enemy.global_position)
			var muzzle := global_position + Vector3.UP * 1.62 + (-global_transform.basis.z * 0.62)
			game.call("spawn_bullet", self, muzzle, muzzle.direction_to(target_enemy.global_position + Vector3.UP * 1.05), 56.0, guard_damage, "friendly", Color(1.0, 0.76, 0.3))
			game.call("spawn_muzzle_flash", muzzle, Color(1.0, 0.72, 0.24))
			shoot_animation_time = 0.3
			fire_timer = guard_delay
	var move_to := command_position if has_command else global_position
	if follow_commander and is_instance_valid(game.commander):
		follow_refresh_wait -= delta
		var squad_number := maxi(0, int(get_meta("squad_number", 1)) - 1)
		var slot := float((squad_number % 3) - 1) * 2.7 + float((get_index() % 3) - 1) * 0.85
		var row := float(floori(float(squad_number) / 3.0)) * 0.9
		move_to = game.commander.global_position + game.commander.global_transform.basis * Vector3(slot, 0.0, 1.8 + row)
		if follow_refresh_wait <= 0.0:
			command_path = game.call("_find_path", global_position, move_to)
			command_path_index = 0
			follow_refresh_wait = 0.8
	if wall_post:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	while command_path_index < command_path.size() and global_position.distance_to(command_path[command_path_index]) < 0.8:
		command_path_index += 1
	if command_path_index < command_path.size():
		move_to = command_path[command_path_index]
	elif not command_path.is_empty() and command_path[-1].distance_to(command_position) > 1.5:
		move_to = command_path[-1]
	if follow_commander and command_path_index < command_path.size():
		move_to = command_path[command_path_index]
	var micro_patrolling := false
	if not follow_commander:
		var home := command_position if has_command else guard_anchor
		if global_position.distance_to(home) <= 1.05 and command_path_index >= command_path.size():
			micro_patrolling = true
			micro_wait -= delta
			if micro_wait <= 0.0 and global_position.distance_to(micro_target) < 0.28:
				var angle := randf_range(0.0, TAU)
				var radius := randf_range(0.35, 0.85)
				micro_target = home + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
				micro_wait = randf_range(1.5, 3.2)
			move_to = micro_target
	var move_threshold := 0.2 if micro_patrolling else 0.65
	if global_position.distance_to(move_to) > move_threshold:
		var dir := global_position.direction_to(move_to)
		var guard_speed := 0.82 if not follow_commander and global_position.distance_to(guard_anchor) < 1.8 else 2.8
		velocity.x = dir.x * guard_speed
		velocity.z = dir.z * guard_speed
		if not target_enemy and shoot_animation_time <= 0.0:
			_look_at_flat(move_to)
	else:
		velocity.x = move_toward(velocity.x, 0, 18 * delta)
		velocity.z = move_toward(velocity.z, 0, 18 * delta)

func _look_at_flat(target: Vector3) -> void:
	var flat_target := Vector3(target.x, global_position.y, target.z)
	if global_position.distance_squared_to(flat_target) > 0.0001:
		look_at(flat_target, Vector3.UP)

func _shoot() -> void:
	if not is_player or fire_timer > 0.0 or is_reloading:
		return
	if ammo <= 0:
		_start_reload()
		return
	fire_timer = 0.095 if current_weapon == "machinegun" else (0.85 if current_weapon == "sniper" else 0.3)
	ammo -= 1
	var muzzle_offset := -1.2 if current_weapon == "sniper" else (-1.0 if current_weapon == "machinegun" else -0.43)
	var muzzle := weapon_root.to_global(Vector3(0.0, 0.28, muzzle_offset))
	var eye := view_camera.global_position
	var forward := -view_camera.global_transform.basis.z
	var spread := 0.0 if is_aiming else (0.008 + Vector2(velocity.x, velocity.z).length() * 0.0022)
	forward = (forward + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spread).normalized()
	var query := PhysicsRayQueryParameters3D.create(eye, eye + forward * 95.0)
	query.exclude = [get_rid()]
	var seen := get_world_3d().direct_space_state.intersect_ray(query)
	var aim_point: Vector3 = seen["position"] if seen else eye + forward * 95.0
	var direction := muzzle.direction_to(aim_point) if eye.distance_to(aim_point) > 2.5 else forward
	look_pitch = clampf(look_pitch + (0.004 if is_aiming else 0.007), -0.72, 0.35)
	camera_pivot.rotation.x = look_pitch
	game.call("spawn_bullet", self, muzzle, direction, 105.0 if current_weapon == "sniper" else (72.0 if current_weapon == "machinegun" else 58.0), 88.0 if current_weapon == "sniper" else (16.0 if current_weapon == "machinegun" else 31.0), "friendly", Color(1.0, 0.78, 0.34))
	game.call("spawn_muzzle_flash", muzzle, Color(1.0, 0.72, 0.24))
	shoot_animation_time = 0.22
	recoil = 0.2
	var power := 1.7 if current_weapon == "sniper" else (0.6 if current_weapon == "machinegun" else 1.0)
	if is_aiming: power *= 0.55
	kick += Vector3(0.035, randf_range(-0.012, 0.012), randf_range(-0.03, 0.03)) * power
	rotate_y(randf_range(-0.006, 0.006) * power)
	if not is_instance_valid(flash_sprite):
		flash_sprite = Sprite3D.new()
		flash_sprite.texture = load("res://assets/kenney/sprites/burst.png")
		flash_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		flash_sprite.modulate = Color(2.5, 1.6, 0.6)
		add_child(flash_sprite)
	flash_sprite.global_position = muzzle
	flash_sprite.pixel_size = 0.35 / float(flash_sprite.texture.get_width())
	flash_sprite.rotation.z = randf() * TAU
	muzzle_flash_timer = 0.045
	game.call("play_sfx", "rifle")

func _switch_weapon() -> void:
	if is_reloading: return
	_save_current_ammo()
	match current_weapon:
		"machinegun": current_weapon = "pistol"
		"pistol": current_weapon = "sniper"
		_: current_weapon = "machinegun"
	_load_current_ammo()
	_update_weapon_visuals()
	_apply_aim_view()
	game.call("play_sfx", "swap")

func _save_current_ammo() -> void:
	match current_weapon:
		"machinegun": machinegun_ammo = ammo; machinegun_reserve = reserve_ammo
		"pistol": pistol_ammo = ammo; pistol_reserve = reserve_ammo
		"sniper": sniper_ammo = ammo; sniper_reserve = reserve_ammo

func _load_current_ammo() -> void:
	match current_weapon:
		"machinegun": magazine_size = 60; ammo = machinegun_ammo; reserve_ammo = machinegun_reserve
		"pistol": magazine_size = 12; ammo = pistol_ammo; reserve_ammo = pistol_reserve
		"sniper": magazine_size = 8; ammo = sniper_ammo; reserve_ammo = sniper_reserve

func _start_reload() -> void:
	if not is_player or is_reloading or ammo >= magazine_size or reserve_ammo <= 0: return
	is_reloading = true
	reload_remaining = 1.55
	game.call("play_sfx", "radio")

func _throw_grenade() -> void:
	if not is_player or grenades_left <= 0 or grenade_cooldown > 0.0: return
	var direction := -view_camera.global_transform.basis.z
	var origin := view_camera.global_position + direction * 0.75 + Vector3.DOWN * 0.16
	game.call("spawn_grenade", self, origin, direction * 15.5 + Vector3.UP * 4.3)
	grenades_left -= 1
	grenade_cooldown = 0.55
	game.call("play_sfx", "radio")

func _apply_aim_view() -> void:
	if is_instance_valid(view_camera):
		if is_aiming and has_scope and current_weapon in ["machinegun", "sniper"]:
			view_camera.fov = 82.0 / float(scope_zoom)
		elif is_aiming:
			view_camera.fov = 52.0 if current_weapon == "pistol" else 58.0
		else:
			view_camera.fov = 82.0
	if is_instance_valid(game) and is_instance_valid(game.scope_overlay):
		var scoped := is_aiming and has_scope and current_weapon in ["machinegun", "sniper"]
		game.scope_overlay.set("active", scoped)
		game.crosshair.visible = not scoped
		game.call("_set_aim_effects_hidden", is_aiming)

func scope_is_visible() -> bool:
	return is_player and is_aiming and has_scope and current_weapon in ["machinegun", "sniper"]

func weapon_hud_text() -> String:
	var reload_text := "  ·  RELOADING" if is_reloading else ""
	var scope_text := "  ·  %dX SCOPE (WHEEL)" % scope_zoom if has_scope and current_weapon in ["machinegun", "sniper"] else ""
	var weapon_label := "MACHINE GUN" if current_weapon == "machinegun" else ("PISTOL" if current_weapon == "pistol" else "SNIPER RIFLE")
	return "%s  %02d/%02d  ·  RES %03d  ·  GRENADES %d%s%s" % [weapon_label, ammo, magazine_size, reserve_ammo, grenades_left, reload_text, scope_text]

func resupply() -> void:
	health = max_health
	ammo = magazine_size
	machinegun_ammo = 60
	machinegun_reserve = 180
	pistol_ammo = 12
	pistol_reserve = 48
	sniper_ammo = 8
	sniper_reserve = 32
	_load_current_ammo()
	grenades_left = 3
	is_reloading = false
	_update_health_display()

func upgrade_for_wave(new_level: int) -> void:
	var capped_level := mini(new_level, 10)
	while level < capped_level:
		level += 1
		var hp_gain := maxf(2.0, max_health * 0.025)
		max_health += hp_gain
		health = minf(max_health, health + hp_gain)
	_update_health_display()

func take_damage(amount: float) -> void:
	if is_dead: return
	health = maxf(0.0, health - amount)
	health_bar_time = 3.0
	hit_flash_time = 0.14
	_update_health_display()
	if is_instance_valid(game): game.call("spawn_muzzle_flash", global_position + Vector3.UP * 1.0, Color(1.0, 0.22, 0.12))
	if is_instance_valid(character_model): _play_character_animation("HitReact")

func die() -> void:
	if is_dead: return
	is_dead = true
	remove_from_group("defenders")
	set_physics_process(false)
	set_process_unhandled_input(false)
	velocity = Vector3.ZERO
	if is_instance_valid(character_model): _play_character_animation("Death")
	await get_tree().create_timer(1.25).timeout
	queue_free()

func _play_character_animation(requested: String) -> void:
	Visuals.play(character_animator, requested, Vector2(velocity.x, velocity.z).length())

func _update_health_display() -> void:
	if not is_instance_valid(health_label): return
	var filled := clampi(ceili((health / maxf(1.0, max_health)) * 8.0), 0, 8)
	health_label.text = "[%s%s] %d" % ["■".repeat(filled), "□".repeat(8 - filled), ceili(health)]
