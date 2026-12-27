extends Node3D

const SoldierScript = preload("res://scripts/soldier.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const FieldMaterials = preload("res://scripts/field_materials.gd")
const BulletScript = preload("res://scripts/bullet.gd")
const GrenadeScript = preload("res://scripts/grenade.gd")
const Visuals = preload("res://scripts/visuals.gd")
const BattlefieldScript = preload("res://scripts/battlefield.gd")
const EffectsScript = preload("res://scripts/effects.gd")
const HudExtrasScript = preload("res://scripts/hud_extras.gd")
const GRID := 2.0
const HALF_MAP := 48.0
const MAX_ACTIVE_ENEMIES := 72
const REGULAR_SQUAD_LIMIT := 10
const MAX_REINFORCEMENT_SQUADS := 5
const MAX_SQUADS := 15
const FREE_BUILD_MODE := false

var specs := {
	"wall": {"name": "Blast wall + stairs", "cost": 60, "size": Vector2(5.2, 3.6), "hp": 620.0},
	"gate": {"name": "Deployable gate", "cost": 50, "size": Vector2(3.8, 1.2), "hp": 420.0},
	"turret": {"name": "Auto turret", "cost": 150, "size": Vector2(2.4, 2.4), "hp": 240.0},
	"sniper": {"name": "Sniper tower", "cost": 200, "size": Vector2(3.0, 3.0), "hp": 280.0},
	"sandbag": {"name": "Sandbag cover", "cost": 30, "size": Vector2(4.0, 1.7), "hp": 340.0},
	"barbed_wire": {"name": "Concertina wire", "cost": 25, "size": Vector2(4.2, 1.5), "hp": 180.0},
	"barracks": {"name": "Recruit squad", "cost": 120, "size": Vector2(1.2, 1.2), "hp": 1.0},
	"generator": {"name": "Generator", "cost": 130, "size": Vector2(2.4, 2.4), "hp": 260.0}
}
var fx
var extras
var money := 900
var wave_kills := 0
var wave_reward_preview := 0
var kill_points_total := 0
var player_kill_score := 0
var wave_start_money := 0
var wave_start_points := 0
var wave_start_player_kills := 0
var wave := 1
var base_level := 1
var hq_level := 1
var defender_level := 1
var mode := "build"
var selected_building := ""
var selected_rotation := 0
var placement_tool := false
var erase_mode := false
var placement_grid_enabled := true
var placement_grid: MeshInstance3D
var grid_button: Button
var buildings: Array[Node3D] = []
var soldiers: Array[CharacterBody3D] = []
var enemies_left := 0
var spawn_left := 0
var spawn_timer := 0.0
var raid_time_remaining := 0.0
var spawn_interval := 2.5
var turret_clock := 0.0
var actor_cache_wait := 0.0
var cached_enemy_actors: Array[Node3D] = []
var cached_defender_actors: Array[Node3D] = []
var guard_scan_interval := 0.22
var melee_scan_interval := 0.14
var path_blocked_cells: Dictionary = {}
var path_blocked_cache_dirty := true
var available_bullets: Array[Node3D] = []
var muzzle_light_pool: Array[OmniLight3D] = []
var muzzle_light_time_left: Array[float] = []
var aim_effects_hidden := false
var hq: StaticBody3D
var commander
var camera: Camera3D
var camera_focus := Vector3.ZERO
var camera_distance := 58.0
var camera_yaw := 0.62
var camera_pitch := 0.62
var camera_drag := false
var camera_pan_drag := false
var command_view_active := false
var spectator_mode := false
var spectator_menu_hidden := false
var hud: CanvasLayer
var main_hud: Control
var top_bar: Panel
var spectator_menu_button: Button
var info_label: Label
var money_label: Label
var kill_score_label: Label
var phase_label: Label
var status_label: Label
var start_button: Button
var restart_wave_button: Button
var play_button: Button
var soldier_player
var preview: MeshInstance3D
var preview_material: StandardMaterial3D
var left_panel: Panel
var right_panel: Panel
var sfx_streams: Dictionary = {}
var crosshair: Control
var rotation_button: Button
var combat_help: Label
var combat_health_label: Label
var combat_ammo_label: Label
var scope_overlay: Control
var squad_picker: OptionButton
var next_class := 0
var class_picker: OptionButton
var squads: Array[Dictionary] = []
var selected_squad_index := -1

func _ready() -> void:
	fx = EffectsScript.new()
	fx.game = self
	add_child(fx)
	_make_world()
	_make_camera()
	_make_hq()
	_make_commander()
	_make_sounds()
	_make_hud()
	extras = HudExtrasScript.new()
	extras.game = self
	extras.z_index = 9
	main_hud.add_child(extras)
	_update_hud()
	var squad_command = load("res://scripts/commander.gd").new()
	squad_command.game = self
	add_child(squad_command)

func _process(delta: float) -> void:
	for light_index in range(muzzle_light_time_left.size()):
		if muzzle_light_time_left[light_index] > 0.0:
			muzzle_light_time_left[light_index] = maxf(0.0, muzzle_light_time_left[light_index] - delta)
			if muzzle_light_time_left[light_index] <= 0.0 and is_instance_valid(muzzle_light_pool[light_index]):
				muzzle_light_pool[light_index].visible = false
	actor_cache_wait -= delta
	if actor_cache_wait <= 0.0:
		_refresh_actor_caches()
		actor_cache_wait = 0.16
	if command_view_active or spectator_mode:
		_update_command_camera(delta)
	turret_clock += delta
	if turret_clock >= 0.55:
		turret_clock = 0.0
		_turret_fire()
	if mode == "raid":
		raid_time_remaining = maxf(0.0, raid_time_remaining - delta)
	if mode == "raid" and spawn_left > 0:
		spawn_timer -= delta
		if spawn_timer <= 0.0:
			if get_tree().get_node_count_in_group("enemies") < MAX_ACTIVE_ENEMIES:
				_spawn_enemy()
				spawn_left -= 1
				spawn_timer = spawn_interval
			else:
				spawn_timer = 0.25
	if mode == "raid":
		phase_label.text = "RAID WAVE %02d  ·  %02d SEC" % [wave, ceili(raid_time_remaining)]
		if is_instance_valid(soldier_player) and is_instance_valid(combat_health_label):
			combat_health_label.text = "HEALTH  %d / %d" % [ceili(soldier_player.health), ceili(soldier_player.max_health)]
			combat_ammo_label.text = soldier_player.call("weapon_hud_text")
			var scoped_now: bool = soldier_player.call("scope_is_visible")
			scope_overlay.set("active", scoped_now)
			crosshair.visible = not scoped_now
			if is_instance_valid(extras): extras.visible = not scoped_now
			_set_aim_effects_hidden(soldier_player.is_aiming)
		else:
			_set_aim_effects_hidden(false)
			if is_instance_valid(extras): extras.visible = true
		if is_instance_valid(restart_wave_button):
			restart_wave_button.visible = command_view_active and not spectator_menu_hidden
	else:
		_set_aim_effects_hidden(false)
		if is_instance_valid(extras): extras.visible = true
		if is_instance_valid(restart_wave_button):
			restart_wave_button.visible = false
	if mode == "raid" and spawn_left <= 0 and get_tree().get_node_count_in_group("enemies") == 0 and raid_time_remaining <= 0.0:
		_wave_cleared()
	if mode in ["build", "deploy"]:
		_update_preview()
	if is_instance_valid(placement_grid):
		placement_grid.visible = placement_grid_enabled and mode in ["build", "deploy"]

func _refresh_actor_caches() -> void:
	cached_enemy_actors.clear()
	for actor in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(actor) and not actor.is_queued_for_deletion() and actor is Node3D:
			cached_enemy_actors.append(actor as Node3D)
	cached_defender_actors.clear()
	for actor in get_tree().get_nodes_in_group("defenders"):
		if is_instance_valid(actor) and not actor.is_queued_for_deletion() and actor is Node3D:
			cached_defender_actors.append(actor as Node3D)
	# Keep the visual assets and animation quality unchanged. Only ease the
	# repeated target scans a little when the actor count grows.
	var actor_load := cached_enemy_actors.size() + cached_defender_actors.size()
	var excess_load := float(maxi(0, actor_load - 80))
	guard_scan_interval = clampf(0.22 + excess_load * 0.0003, 0.22, 0.35)
	melee_scan_interval = clampf(0.14 + excess_load * 0.0002, 0.14, 0.2)

func get_cached_enemy_actors() -> Array[Node3D]:
	return cached_enemy_actors

func get_cached_defender_actors() -> Array[Node3D]:
	return cached_defender_actors

func get_guard_scan_interval() -> float:
	return guard_scan_interval

func get_melee_scan_interval() -> float:
	return melee_scan_interval

func is_actor_in_quality_view(actor: Node3D) -> bool:
	if not is_instance_valid(actor):
		return false
	return is_point_in_quality_view(actor.global_position + Vector3.UP * 0.85, 112.0, 16.0)

func is_point_in_quality_view(world_point: Vector3, screen_margin := 96.0, near_distance := 14.0) -> bool:
	var active_camera := get_viewport().get_camera_3d()
	if not is_instance_valid(active_camera):
		return true
	if active_camera.global_position.distance_squared_to(world_point) <= near_distance * near_distance:
		return true
	if active_camera.is_position_behind(world_point):
		return false
	var screen_point := active_camera.unproject_position(world_point)
	return get_viewport().get_visible_rect().grow(screen_margin).has_point(screen_point)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F11:
		var current_mode := DisplayServer.window_get_mode()
		if current_mode == DisplayServer.WINDOW_MODE_FULLSCREEN or current_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	if event is InputEventKey and event.pressed and event.keycode == KEY_H and (spectator_mode or command_view_active):
		_toggle_spectator_menu()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and _is_command_camera_active():
		camera_drag = event.pressed
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and _is_command_camera_active():
		camera_pan_drag = event.pressed
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP and _is_command_camera_active():
		camera_distance = maxf(31.0, camera_distance - 3.0)
		_update_camera_transform()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN and _is_command_camera_active():
		camera_distance = minf(124.0, camera_distance + 3.0)
		_update_camera_transform()
	if event is InputEventMouseMotion and camera_drag:
		camera_yaw -= event.relative.x * 0.006
		camera_pitch = clampf(camera_pitch - event.relative.y * 0.004, 0.35, 0.92)
		_update_camera_transform()
	if event is InputEventMouseMotion and camera_pan_drag:
		var pan_scale := camera_distance * 0.0028
		var right := camera.global_transform.basis.x
		var forward := -camera.global_transform.basis.z
		camera_focus -= Vector3(right.x, 0.0, right.z) * event.relative.x * pan_scale
		camera_focus += Vector3(forward.x, 0.0, forward.z) * event.relative.y * pan_scale
		camera_focus.x = clampf(camera_focus.x, -HALF_MAP, HALF_MAP)
		camera_focus.z = clampf(camera_focus.z, -HALF_MAP, HALF_MAP)
		_update_camera_transform()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if mode in ["build", "deploy"] and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			if erase_mode:
				_erase_building_at_mouse()
			else:
				var point := _ground_point()
				if point != Vector3.INF:
					if mode == "build" and selected_building != "":
						_place_building(point)
					elif mode == "deploy" and placement_tool:
						var hit := _screen_hit(camera, get_viewport().get_mouse_position(), 100.0)
						var on_wall: bool = not hit.is_empty() and hit["collider"].is_in_group("buildings") and hit["collider"].get_meta("building_id") == "wall"
						var picked_squad: Array = []
						if selected_squad_index >= 0 and selected_squad_index < squads.size(): picked_squad = _alive_squad(selected_squad_index)
						_assign_squad(hit["position"] if not hit.is_empty() else point, on_wall, picked_squad)
	if event is InputEventKey and event.pressed and event.keycode == KEY_Q:
		if mode == "build" or mode == "deploy":
			_rotate_preview()
	if event is InputEventKey and event.pressed and event.keycode == KEY_X and mode in ["build", "deploy"]:
		_toggle_eraser()
	if event is InputEventKey and event.pressed and event.keycode == KEY_V and mode in ["build", "deploy"]:
		_toggle_placement_grid()
	if event is InputEventKey and event.pressed and event.keycode == KEY_G:
		if mode in ["build", "deploy"]:
			_toggle_nearest_gate()

func _is_command_camera_active() -> bool:
	return mode in ["build", "deploy"] or command_view_active or spectator_mode

func _update_command_camera(delta: float) -> void:
	if not _is_command_camera_active() or mode in ["build", "deploy"]:
		return
	var forward := Vector3(-sin(camera_yaw), 0.0, -cos(camera_yaw))
	var right := Vector3(cos(camera_yaw), 0.0, -sin(camera_yaw))
	var movement := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): movement += forward
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): movement -= forward
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): movement += right
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): movement -= right
	if movement.length_squared() > 0.0:
		var speed := 18.0 * maxf(0.6, camera_distance / 58.0)
		camera_focus += movement.normalized() * speed * delta
		camera_focus.x = clampf(camera_focus.x, -HALF_MAP, HALF_MAP)
		camera_focus.z = clampf(camera_focus.z, -HALF_MAP, HALF_MAP)
		_update_camera_transform()

func _toggle_spectator_menu() -> void:
	if not spectator_mode and not command_view_active:
		return
	spectator_menu_hidden = not spectator_menu_hidden
	left_panel.visible = not spectator_menu_hidden
	right_panel.visible = not spectator_menu_hidden
	top_bar.visible = not spectator_menu_hidden
	if is_instance_valid(spectator_menu_button):
		spectator_menu_button.text = "SHOW MENU  ·  H" if spectator_menu_hidden else "HIDE MENU  ·  H"

func _sync_command_menu_button() -> void:
	if not is_instance_valid(spectator_menu_button): return
	spectator_menu_button.visible = spectator_mode or command_view_active
	money_label.visible = not spectator_menu_button.visible
	if not spectator_menu_button.visible:
		spectator_menu_hidden = false
		left_panel.show()
		right_panel.show()
		top_bar.show()
	else:
		spectator_menu_button.text = "SHOW MENU  ·  H" if spectator_menu_hidden else "HIDE MENU  ·  H"
		left_panel.visible = not spectator_menu_hidden
		right_panel.visible = not spectator_menu_hidden
		top_bar.visible = not spectator_menu_hidden

func _make_world() -> void:
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.46, 0.76)
	sky_mat.sky_horizon_color = Color(0.8, 0.7, 0.58)
	sky_mat.ground_horizon_color = Color(0.8, 0.7, 0.58)
	sky_mat.ground_bottom_color = Color(0.3, 0.3, 0.2)
	sky.sky_material = sky_mat
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.62, 0.68, 0.82)
	environment.ambient_light_energy = 0.34
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.66, 0.64, 0.6)
	environment.fog_density = 0.0011
	environment.fog_sky_affect = 0.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.5
	environment.glow_bloom = 0.04
	environment.glow_hdr_threshold = 1.05
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.06
	environment.adjustment_saturation = 1.1
	env.environment = environment
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -34, 0)
	sun.light_color = Color(1.0, 0.9, 0.74)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	sun.shadow_blur = 1.3
	add_child(sun)
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var ground_mesh := BoxMesh.new()
	ground_mesh.size = Vector3(100, 0.6, 100)
	var floor_visual := MeshInstance3D.new()
	floor_visual.mesh = ground_mesh
	floor_visual.position.y = -0.3
	floor_visual.material_override = _textured_building_material(Color(0.24, 0.28, 0.22), 54)
	ground.add_child(floor_visual)
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100, 0.6, 100)
	floor_shape.shape = box
	floor_shape.position.y = -0.3
	ground.add_child(floor_shape)
	ground.add_to_group("terrain")
	add_child(ground)
	add_child(BattlefieldScript.new())
	add_child(load("res://scripts/atmosphere.gd").new())
	_create_placement_grid()

func _create_placement_grid() -> void:
	var grid_mesh := ImmediateMesh.new()
	var grid_material := StandardMaterial3D.new()
	grid_material.albedo_color = Color(0.64, 0.83, 0.48, 0.25)
	grid_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	grid_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grid_material.no_depth_test = false
	grid_mesh.surface_begin(Mesh.PRIMITIVE_LINES, grid_material)
	for index in range(-24, 25):
		var coordinate := float(index) * GRID
		grid_mesh.surface_add_vertex(Vector3(coordinate, 0.025, -HALF_MAP))
		grid_mesh.surface_add_vertex(Vector3(coordinate, 0.025, HALF_MAP))
		grid_mesh.surface_add_vertex(Vector3(-HALF_MAP, 0.025, coordinate))
		grid_mesh.surface_add_vertex(Vector3(HALF_MAP, 0.025, coordinate))
	grid_mesh.surface_end()
	placement_grid = MeshInstance3D.new()
	placement_grid.name = "PlacementGrid"
	placement_grid.mesh = grid_mesh
	placement_grid.visible = placement_grid_enabled
	add_child(placement_grid)

func _terrain_height(_x: float, _z: float) -> float:
	return 0.0

func _make_camera() -> void:
	camera = Camera3D.new()
	camera.current = true
	camera.fov = 48.0
	add_child(camera)
	_update_camera_transform()

func _update_camera_transform() -> void:
	if not is_instance_valid(camera): return
	var flat_distance := camera_distance * cos(camera_pitch)
	camera.position = camera_focus + Vector3(sin(camera_yaw) * flat_distance, sin(camera_pitch) * camera_distance, cos(camera_yaw) * flat_distance)
	camera.look_at(camera_focus, Vector3.UP)

func _make_hq() -> void:
	var data := {"id": "hq", "name": "Headquarters", "size": Vector2(5.2, 4.6), "hp": 1000.0}
	hq = _create_building("hq", Vector3(0.0, _terrain_height(0.0, 0.0), 0.0), data)
	hq.name = "Headquarters"
	hq.set_meta("level", hq_level)
	buildings.append(hq)

func _make_commander() -> void:
	commander = SoldierScript.new()
	commander.set("game", self)
	commander.set("is_commander", true)
	commander.set("health", 240.0)
	commander.name = "Field Commander"
	commander.position = Vector3(4.0, 0.1, 6.0)
	add_child(commander)
	commander.call("upgrade_for_wave", defender_level)

func _make_sounds() -> void:
	sfx_streams["rifle"] = _synth_sound("rifle")
	sfx_streams["turret"] = _synth_sound("turret")
	sfx_streams["radio"] = _synth_sound("radio")
	sfx_streams["build"] = _synth_sound("build")

func _synth_sound(kind: String) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.stereo = false
	var frames := 3600
	var pcm := PackedByteArray()
	pcm.resize(frames * 2)
	var tone := 155.0
	if kind == "turret": tone = 115.0
	if kind == "radio": tone = 720.0
	if kind == "build": tone = 520.0
	for i in range(frames):
		var t := float(i) / float(stream.mix_rate)
		var progress := float(i) / float(frames)
		var envelope := pow(1.0 - progress, 3.0)
		var sample := sin(TAU * tone * t) * 0.18
		if kind == "rifle" or kind == "turret":
			sample = (randf_range(-1.0, 1.0) * 0.72 + sin(TAU * tone * t) * 0.28) * envelope
			if kind == "turret": sample *= 0.75
		elif kind == "radio":
			envelope = 0.75 if progress < 0.18 else 0.0
			sample = sin(TAU * tone * t) * envelope * 0.28
		else:
			sample = sin(TAU * tone * t) * envelope * 0.25
		var value := clampi(roundi(sample * 19000.0), -32768, 32767)
		pcm[i * 2] = value & 0xff
		pcm[i * 2 + 1] = (value >> 8) & 0xff
	stream.data = pcm
	return stream

func play_sfx(kind: String, at := Vector3.INF) -> void:
	if fx.play(kind, at): return
	if not sfx_streams.has(kind): return
	var player := AudioStreamPlayer.new()
	player.stream = sfx_streams[kind]
	player.volume_db = -10.0 if kind == "rifle" else -13.0
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()

func spawn_bullet(shooter: Node3D, origin: Vector3, direction: Vector3, travel_speed: float, hit_damage: float, faction: String, color: Color) -> void:
	var projectile: Node3D
	while not available_bullets.is_empty() and not is_instance_valid(projectile):
		projectile = available_bullets.pop_back()
	if not is_instance_valid(projectile):
		projectile = BulletScript.new()
		projectile.call("setup", shooter, origin, direction, travel_speed, hit_damage, faction, color)
		add_child(projectile)
	else:
		projectile.call("setup", shooter, origin, direction, travel_speed, hit_damage, faction, color)

func recycle_bullet(projectile: Node3D) -> void:
	if is_instance_valid(projectile) and projectile.get("in_use") == true:
		projectile.call("deactivate")
		available_bullets.append(projectile)

func spawn_grenade(thrower: Node3D, origin: Vector3, throw_velocity: Vector3) -> void:
	var grenade: RigidBody3D = GrenadeScript.new()
	add_child(grenade)
	grenade.call("launch", self, thrower, origin, throw_velocity)

func grenade_exploded(at: Vector3) -> void:
	const BLAST_RADIUS := 7.0
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy): continue
		var distance: float = enemy.global_position.distance_to(at)
		if distance <= BLAST_RADIUS:
			enemy.call("take_damage", 150.0 * (1.0 - distance / (BLAST_RADIUS * 1.4)))
	for structure in buildings:
		if not is_instance_valid(structure): continue
		var distance: float = structure.global_position.distance_to(at)
		if distance <= BLAST_RADIUS + 2.5:
			structure.call("damage_building", 190.0 * (1.0 - distance / ((BLAST_RADIUS + 2.5) * 1.4)))
	spawn_explosion(at, 7.0, Color(1.0, 0.31, 0.055))

func enemy_shell_exploded(at: Vector3, shell_damage: float) -> void:
	var radius := 6.0
	for defender in get_tree().get_nodes_in_group("defenders"):
		if not is_instance_valid(defender): continue
		var distance: float = defender.global_position.distance_to(at)
		if distance <= radius: defender.take_damage(shell_damage * 1.5 * (1.0 - distance / (radius * 1.5)))
	for structure in buildings:
		if not is_instance_valid(structure): continue
		var distance: float = structure.global_position.distance_to(at)
		if distance <= radius + 1.5: structure.damage_building(shell_damage * (1.0 - distance / ((radius + 1.5) * 1.5)))
	spawn_explosion(at, radius, Color(1.0, 0.34, 0.06))

func spawn_explosion(at: Vector3, blast_radius: float, tint: Color) -> void:
	var detailed_effect: bool = is_point_in_quality_view(at, maxf(112.0, blast_radius * 12.0), 18.0)
	fx.explosion(at, blast_radius, detailed_effect)
	if not detailed_effect:
		return
	var blast := MeshInstance3D.new()
	var blast_mesh := SphereMesh.new()
	blast_mesh.radius = 0.5
	blast_mesh.height = 1.0
	blast.mesh = blast_mesh
	blast.add_to_group("aim_hidden_effects")
	var blast_material := StandardMaterial3D.new()
	blast_material.albedo_color = Color(tint.r, tint.g, tint.b, 0.58)
	blast_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blast_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blast_material.emission_enabled = true
	blast_material.emission = tint * 1.35
	blast.material_override = blast_material
	blast.position = at + Vector3.UP * 0.8
	blast.scale = Vector3.ONE * 0.4
	add_child(blast)
	var flash := OmniLight3D.new()
	flash.add_to_group("aim_hidden_effects")
	flash.position = at + Vector3.UP * 0.8
	flash.light_color = tint
	flash.light_energy = 4.8 if blast_radius > 9.0 else 3.4
	flash.omni_range = blast_radius * 1.8
	add_child(flash)
	var tween := create_tween()
	tween.tween_property(blast, "scale", Vector3.ONE * (blast_radius * 2.0), 0.3)
	tween.parallel().tween_property(blast_material, "albedo_color", Color(tint.r, tint.g, tint.b, 0.0), 0.3)
	tween.tween_callback(blast.queue_free)
	get_tree().create_timer(0.16).timeout.connect(flash.queue_free)
	for index in range(12):
		var spark := MeshInstance3D.new()
		spark.add_to_group("aim_hidden_effects")
		var spark_mesh := SphereMesh.new()
		spark_mesh.radius = randf_range(0.06, 0.12)
		spark_mesh.height = spark_mesh.radius * 2.0
		spark.mesh = spark_mesh
		var spark_material := StandardMaterial3D.new()
		spark_material.albedo_color = tint.lightened(randf_range(0.1, 0.55))
		spark_material.emission_enabled = true
		spark_material.emission = tint * 1.8
		spark.material_override = spark_material
		spark.position = at + Vector3.UP * randf_range(0.2, 1.3)
		add_child(spark)
		var direction := Vector3(randf_range(-1.0, 1.0), randf_range(0.2, 1.5), randf_range(-1.0, 1.0)).normalized()
		var spark_tween := create_tween()
		spark_tween.tween_property(spark, "position", spark.position + direction * randf_range(2.0, blast_radius * 1.2), 0.38)
		spark_tween.parallel().tween_property(spark, "scale", Vector3.ZERO, 0.38)
		spark_tween.tween_callback(spark.queue_free)

func spawn_muzzle_flash(at: Vector3, color: Color) -> void:
	if not is_point_in_quality_view(at, 112.0, 14.0):
		return
	fx.muzzle(at, color)
	# Reuse short-lived point lights to preserve the original muzzle lighting
	# without allocating and freeing an OmniLight for every shot.
	var light_index := -1
	for index in range(muzzle_light_time_left.size()):
		if muzzle_light_time_left[index] <= 0.0:
			light_index = index
			break
	if light_index < 0:
		if muzzle_light_pool.size() >= 32:
			return
		var new_light := OmniLight3D.new()
		add_child(new_light)
		muzzle_light_pool.append(new_light)
		muzzle_light_time_left.append(0.0)
		light_index = muzzle_light_pool.size() - 1
	var light := muzzle_light_pool[light_index]
	muzzle_light_time_left[light_index] = 0.07
	light.position = at
	light.light_color = color
	light.light_energy = 1.8
	light.omni_range = 3.0
	light.visible = not aim_effects_hidden

func _create_building(id: String, at: Vector3, data: Dictionary) -> StaticBody3D:
	var root := StaticBody3D.new()
	root.position = Vector3(at.x, at.y, at.z)
	root.set_meta("building_id", id)
	root.set_meta("hp", float(data["hp"]))
	root.set_meta("max_hp", float(data["hp"]))
	root.set_meta("footprint", data["size"])
	root.set_meta("model_footprint", data["size"])
	root.set_meta("display_name", data["name"])
	var size: Vector2 = data["size"]
	var height := 2.5
	if id == "hq": height = 3.5
	if id == "wall":
		height = 2.4
		root.set_meta("deck_height", height)
	if id == "sandbag": height = 1.2
	if id == "barbed_wire": height = 0.42
	if id == "gate":
		height = 2.35
		root.set_meta("gate_open", true)
		for side in [-1.0, 1.0]:
			_add_collision_box(root, Vector3(side * size.x * 0.38, height * 0.5, 0), Vector3(size.x * 0.19, height, size.y))
		var gate_blocker := CollisionShape3D.new()
		gate_blocker.name = "GateBlocker"
		var gate_shape := BoxShape3D.new()
		gate_shape.size = Vector3(size.x * 0.62, 1.55, size.y * 0.82)
		gate_blocker.shape = gate_shape
		gate_blocker.position.y = 0.82
		gate_blocker.disabled = true
		root.add_child(gate_blocker)
	elif id == "barbed_wire":
		pass
	else:
		if id == "wall":
			_add_collision_box(root, Vector3(0, height * 0.5, 0), Vector3(size.x, height, 0.82))
			for step_index in range(7):
				var stair_height := 0.34 * float(step_index + 1)
				var stair_z := 1.63 - float(step_index) * 0.34
				_add_collision_box(root, Vector3(1.85, stair_height * 0.5, stair_z), Vector3(1.05, stair_height, 0.34))
		else:
			var collider := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(size.x, height, size.y)
			collider.shape = box
			collider.position.y = height * 0.5
			root.add_child(collider)
	var base_color := Color(0.34, 0.38, 0.29)
	if id == "wall": base_color = Color(0.58, 0.55, 0.5)
	if id == "turret": base_color = Color(0.3, 0.46, 0.22)
	if id == "generator": base_color = Color(0.86, 0.52, 0.1)
	if id == "hq": base_color = Color(0.77, 0.6, 0.38)
	if id == "gate": base_color = Color(0.33, 0.47, 0.6)
	if id == "sniper": base_color = Color(0.45, 0.31, 0.18)
	if id == "sandbag": base_color = Color(0.52, 0.43, 0.29)
	if id == "barbed_wire": base_color = Color(0.28, 0.31, 0.28)
	if id == "bunker": base_color = Color(0.32, 0.34, 0.28)
	var surface := _textured_building_material(base_color, id.hash())
	if id == "sandbag":
		var sack_mat := _textured_building_material(base_color, 720)
		for row in range(2):
			var count := 5 if row == 0 else 4
			for i in range(count):
				var sack := SphereMesh.new()
				sack.radius = 0.48
				sack.height = 0.48
				var sack_node := MeshInstance3D.new()
				sack_node.mesh = sack
				sack_node.scale = Vector3(1.2, 0.72, 0.78)
				sack_node.position = Vector3((float(i) - float(count - 1) * 0.5) * 0.82, 0.19 + float(row) * 0.3, 0.0 if row == 0 else 0.06)
				sack_node.material_override = sack_mat
				root.add_child(sack_node)
	elif id == "barbed_wire":
		var wire_mat := _material(Color(0.19, 0.23, 0.2), 0.86)
		for x in [-1.8, 0.0, 1.8]:
			_add_building_box(root, Vector3(x, 0.46, 0), Vector3(0.12, 0.8, 0.12), wire_mat)
		for strand in [-0.22, 0.22]:
			_add_building_box(root, Vector3(0, 0.32 + strand, 0), Vector3(size.x, 0.055, 0.055), wire_mat)
		for x in [-1.4, -0.7, 0.7, 1.4]:
			_add_building_box(root, Vector3(x, 0.5, 0.1), Vector3(0.055, 0.34, 0.055), wire_mat)
	elif id == "sniper":
		_add_building_box(root, Vector3(0, 0.18, 0), Vector3(size.x, 0.36, size.y), surface)
		for x in [-1.05, 1.05]:
			for z in [-1.05, 1.05]:
				_add_building_box(root, Vector3(x, height * 0.47, z), Vector3(0.24, height * 0.84, 0.24), _material(Color(0.18, 0.23, 0.18)))
		_add_building_box(root, Vector3(0, height * 0.78, 0), Vector3(size.x * 0.92, 0.26, size.y * 0.92), surface)
		_add_building_box(root, Vector3(0, height - 0.05, 0), Vector3(1.5, 0.86, 1.3), _material(Color(0.22, 0.29, 0.23)))
		for x in [-1.0, 1.0]:
			_add_building_box(root, Vector3(x, height - 0.36, 0), Vector3(0.1, 0.64, 0.1), _material(Color(0.57, 0.6, 0.49)))
		_add_building_box(root, Vector3(-size.x * 0.39, 1.55, size.y * 0.55), Vector3(0.24, 2.8, 0.18), _material(Color(0.15, 0.19, 0.16)))
	else:
		var body_height := 0.22 if id == "gate" else height
		_add_building_box(root, Vector3(0, body_height * 0.5, 0), Vector3(size.x, body_height, size.y), surface)
		if id != "gate":
			_add_building_box(root, Vector3(0, height + 0.1, 0), Vector3(size.x * 1.06, 0.2, size.y * 1.06), _material(Color(0.12, 0.16, 0.13), 0.74))
	if id == "hq":
		_add_building_box(root, Vector3(0, 1.0, size.y * 0.5 + 0.03), Vector3(1.15, 1.5, 0.08), _material(Color(0.17, 0.21, 0.18)))
		_add_building_box(root, Vector3(-size.x * 0.27, 0.65, size.y * 0.5 + 0.04), Vector3(0.65, 0.55, 0.1), _material(Color(0.55, 0.47, 0.26)))
		_add_building_box(root, Vector3(size.x * 0.27, 0.65, size.y * 0.5 + 0.04), Vector3(0.65, 0.55, 0.1), _material(Color(0.55, 0.47, 0.26)))
	if id == "wall":
		_add_building_box(root, Vector3(0, height - 0.1, 0), Vector3(size.x, 0.2, 1.0), _material(Color(0.53, 0.56, 0.45)))
		for x in [-2.0, -0.7, 0.65, 2.0]:
			_add_building_box(root, Vector3(x, height + 0.18, 0), Vector3(0.46, 0.36, 0.92), _material(Color(0.58, 0.6, 0.5)))
		for step_index in range(7):
			var stair_height := 0.34 * float(step_index + 1)
			var stair_z := 1.63 - float(step_index) * 0.34
			_add_building_box(root, Vector3(1.85, stair_height * 0.5, stair_z), Vector3(1.05, stair_height, 0.34), _textured_building_material(Color(0.48, 0.5, 0.41), 300 + step_index))
	if id == "bunker":
		_add_building_box(root, Vector3(0, 1.54, size.y * 0.5 + 0.04), Vector3(1.35, 0.52, 0.1), _material(Color(0.075, 0.09, 0.075)))
		_add_building_box(root, Vector3(0, 1.54, size.y * 0.5 + 0.1), Vector3(1.0, 0.13, 0.08), _material(Color(0.38, 0.34, 0.25)))
		for bag_x in [-2.25, -1.55, 1.55, 2.25]:
			var sandbag_mesh := SphereMesh.new()
			sandbag_mesh.radius = 0.42
			sandbag_mesh.height = 0.48
			var sandbag := MeshInstance3D.new()
			sandbag.mesh = sandbag_mesh
			sandbag.position = Vector3(bag_x, 0.38, size.y * 0.5 + 0.32)
			sandbag.material_override = _textured_building_material(Color(0.49, 0.43, 0.3), int(bag_x * 100.0))
			root.add_child(sandbag)
	if id == "turret":
		var aim_head := Node3D.new()
		aim_head.name = "AimHead"
		aim_head.position.y = height + 0.5
		root.add_child(aim_head)
		_add_building_box(aim_head, Vector3.ZERO, Vector3(1.25, 0.8, 1.25), _material(Color(0.18, 0.25, 0.2)))
		_add_building_box(aim_head, Vector3(0, 0.05, -0.95), Vector3(0.16, 0.15, 1.25), _material(Color(0.11, 0.15, 0.12)))
		_add_building_box(aim_head, Vector3(0, 0.42, -0.1), Vector3(0.25, 0.1, 0.28), _material(Color(0.59, 0.57, 0.4)))
	if id == "sniper":
		var aim_head := Node3D.new()
		aim_head.name = "AimHead"
		aim_head.position.y = height + 0.66
		root.add_child(aim_head)
		var rifle_metal := _material(Color(0.1, 0.12, 0.11))
		_add_building_box(aim_head, Vector3(0, 0.06, 0.05), Vector3(0.17, 0.16, 0.82), rifle_metal)
		_add_building_box(aim_head, Vector3(0, 0.08, -0.95), Vector3(0.075, 0.075, 1.55), rifle_metal)
		_add_building_box(aim_head, Vector3(0, 0.2, -0.35), Vector3(0.1, 0.12, 0.62), _material(Color(0.16, 0.19, 0.16)))
		_add_building_box(aim_head, Vector3(0, 0.27, -0.34), Vector3(0.12, 0.12, 0.42), _material(Color(0.08, 0.1, 0.09)))
		_add_building_box(aim_head, Vector3(0, -0.13, -0.02), Vector3(0.1, 0.27, 0.18), rifle_metal)
		_add_building_box(aim_head, Vector3(0, 0.02, -1.74), Vector3(0.11, 0.11, 0.13), _material(Color(0.46, 0.48, 0.35)))
	if id == "gate":
		for side in [-1.0, 1.0]:
			_add_building_box(root, Vector3(side * size.x * 0.38, 1.18, 0), Vector3(size.x * 0.19, 2.35, size.y), _textured_building_material(Color(0.39, 0.42, 0.35), 81))
			_add_building_box(root, Vector3(side * size.x * 0.38, 2.48, 0), Vector3(0.82, 0.16, 1.25), _material(Color(0.66, 0.59, 0.37)))
		var closed_mesh := BoxMesh.new()
		closed_mesh.size = Vector3(size.x * 0.62, 1.55, size.y * 0.82)
		var closed_visual := MeshInstance3D.new()
		closed_visual.name = "GateClosedVisual"
		closed_visual.mesh = closed_mesh
		closed_visual.position.y = 0.82
		closed_visual.material_override = _material(Color(0.25, 0.31, 0.25))
		closed_visual.visible = false
		root.add_child(closed_visual)
	if id == "generator":
		for x in [-0.7, 0.7]:
			_add_building_box(root, Vector3(x, 1.8, 0), Vector3(0.35, 1.0, 0.35), _material(Color(0.64, 0.56, 0.28)))
	if id == "hq":
		_add_building_box(root, Vector3(0, height + 0.4, 0), Vector3(3.0, 0.6, 2.5), _material(Color(0.63, 0.67, 0.49)))
		_add_building_box(root, Vector3(-2.1, height + 0.72, 0), Vector3(0.08, 0.9, 0.08), _material(Color(0.77, 0.55, 0.18)))
	Visuals.detail_building(root, id, size)
	root.add_to_group("buildings")
	root.set_script(load("res://scripts/building.gd"))
	add_child(root)
	return root

func _add_building_box(root: Node3D, at: Vector3, size: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.position = at
	root.add_child(visual)

func _add_collision_box(root: Node3D, at: Vector3, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	collider.position = at
	root.add_child(collider)

func _textured_building_material(base: Color, seed_value: int) -> StandardMaterial3D:
	return FieldMaterials.masonry_material(base, seed_value)

func _make_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var root := Control.new()
	main_hud = root
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	hud.add_child(root)
	crosshair = Control.new()
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crosshair.position = Vector2(-18, -18)
	crosshair.size = Vector2(36, 36)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for sight_piece in [Rect2(17, 2, 2, 9), Rect2(17, 25, 2, 9), Rect2(2, 17, 9, 2), Rect2(25, 17, 9, 2), Rect2(16, 16, 4, 4)]:
		var mark := ColorRect.new()
		mark.position = sight_piece.position
		mark.size = sight_piece.size
		mark.color = Color(0.96, 0.98, 0.9, 0.95)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crosshair.add_child(mark)
	root.add_child(crosshair)
	crosshair.visible = false
	scope_overlay = Control.new()
	scope_overlay.set_script(load("res://scripts/scope_overlay.gd"))
	scope_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scope_overlay.z_index = 8
	root.add_child(scope_overlay)
	combat_help = _label(root, "WASD  MOVE  ·  SHIFT  SPRINT\nSPACE  JUMP\nHOLD RMB  SCOPE  ·  LMB  FIRE\nWHEEL  SWITCH WEAPON  ·  R  RELOAD\nF  GRENADE  ·  V  SCOPE FIT\nC  ORDER SQUAD  ·  G  GATE\nESC  RETURN TO BASE VIEW", 13, Color(0.88, 0.92, 0.82))
	combat_help.position = Vector2(24, 730)
	combat_help.visible = false
	combat_health_label = _label(root, "", 18, Color(0.72, 0.96, 0.44))
	combat_health_label.position = Vector2(24, 694)
	combat_health_label.visible = false
	combat_ammo_label = _label(root, "", 19, Color(0.91, 0.94, 0.82))
	combat_ammo_label.position = Vector2(900, 790)
	combat_ammo_label.size = Vector2(510, 42)
	combat_ammo_label.add_theme_font_size_override("font_size", 15)
	combat_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combat_ammo_label.z_index = 10
	combat_ammo_label.visible = false
	var top := _panel(root, Vector2(0, 0), Vector2(1440, 58), Color(0.055, 0.073, 0.061, 0.96))
	top_bar = top
	var brand := _label(top, "+ FIELDWORK   /   BASE DEFENSE", 20, Color(0.86, 0.92, 0.82))
	brand.position = Vector2(22, 16)
	phase_label = _label(top, "BUILD PHASE", 14, Color(0.72, 0.88, 0.38))
	phase_label.position = Vector2(820, 18)
	phase_label.size = Vector2(190, 28)
	money_label = _label(top, "$%d" % money, 16, Color(0.9, 0.92, 0.82))
	money_label.position = Vector2(1200, 17)
	money_label.size = Vector2(75, 28)
	money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	kill_score_label = _label(top, "KILLS  0  ·  +0 PTS", 15, Color(0.86, 0.92, 0.82))
	kill_score_label.position = Vector2(1015, 17)
	kill_score_label.size = Vector2(180, 28)
	spectator_menu_button = Button.new()
	spectator_menu_button.text = "HIDE MENU  ·  H"
	spectator_menu_button.position = Vector2(1265, 11)
	spectator_menu_button.size = Vector2(158, 36)
	spectator_menu_button.add_theme_font_size_override("font_size", 12)
	spectator_menu_button.add_theme_stylebox_override("normal", _style(Color(0.13, 0.17, 0.13), Color(0.38, 0.47, 0.33)))
	spectator_menu_button.pressed.connect(_toggle_spectator_menu)
	root.add_child(spectator_menu_button)
	spectator_menu_button.hide()
	left_panel = _panel(root, Vector2(0, 58), Vector2(292, 842), Color(0.075, 0.09, 0.078, 0.97))
	var left := left_panel
	var title := _label(left, "BASE BUILD", 25, Color(0.9, 0.94, 0.85))
	title.position = Vector2(20, 18)
	var sub := _label(left, "Pick any structures. Shape the base your way.", 13, Color(0.62, 0.68, 0.61))
	sub.position = Vector2(20, 54)
	var y := 91.0
	for id in ["wall", "gate", "turret", "sniper", "sandbag", "barbed_wire", "barracks", "generator"]:
		var card := Button.new()
		var price := "FREE" if FREE_BUILD_MODE else "$%s" % specs[id]["cost"]
		card.text = "%s     %s\n%s" % [specs[id]["name"], price, _building_blurb(id)]
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.position = Vector2(16, y)
		card.size = Vector2(260, 54)
		card.add_theme_font_size_override("font_size", 12)
		card.add_theme_color_override("font_color", Color(0.88, 0.91, 0.84))
		card.add_theme_stylebox_override("normal", _style(Color(0.11, 0.14, 0.115), Color(0.22, 0.27, 0.21)))
		card.add_theme_stylebox_override("hover", _style(Color(0.15, 0.19, 0.14), Color(0.6, 0.75, 0.33)))
		card.pressed.connect(_select_building.bind(id))
		left.add_child(card)
		y += 57.0
	var help := _label(left, "Click a card + ground to place. Q rotates.\nG toggles the nearest gate. V toggles grid.", 12, Color(0.6, 0.67, 0.59))
	help.position = Vector2(20, 555)
	grid_button = Button.new()
	grid_button.text = "GRID  ON  ·  V"
	grid_button.position = Vector2(16, 590)
	grid_button.size = Vector2(260, 32)
	grid_button.add_theme_font_size_override("font_size", 11)
	grid_button.add_theme_color_override("font_color", Color(0.88, 0.92, 0.83))
	grid_button.add_theme_stylebox_override("normal", _style(Color(0.13, 0.17, 0.13), Color(0.38, 0.47, 0.33)))
	grid_button.pressed.connect(_toggle_placement_grid)
	left.add_child(grid_button)
	rotation_button = Button.new()
	rotation_button.text = "ROTATE 90°  ·  Q"
	rotation_button.position = Vector2(16, 635)
	rotation_button.size = Vector2(124, 42)
	rotation_button.add_theme_font_size_override("font_size", 13)
	rotation_button.add_theme_color_override("font_color", Color(0.88, 0.92, 0.83))
	rotation_button.add_theme_stylebox_override("normal", _style(Color(0.13, 0.17, 0.13), Color(0.38, 0.47, 0.33)))
	rotation_button.pressed.connect(_rotate_preview)
	left.add_child(rotation_button)
	var erase_button := Button.new()
	erase_button.text = "ERASER  ·  X"
	erase_button.position = Vector2(148, 635)
	erase_button.size = Vector2(128, 42)
	erase_button.add_theme_font_size_override("font_size", 13)
	erase_button.add_theme_color_override("font_color", Color(0.94, 0.76, 0.65))
	erase_button.add_theme_stylebox_override("normal", _style(Color(0.2, 0.12, 0.1), Color(0.55, 0.28, 0.2)))
	erase_button.pressed.connect(_toggle_eraser)
	left.add_child(erase_button)
	var action := Button.new()
	action.text = "START RAID PREP  →"
	action.position = Vector2(16, 732)
	action.size = Vector2(260, 54)
	action.add_theme_font_size_override("font_size", 15)
	action.add_theme_color_override("font_color", Color(0.08, 0.11, 0.07))
	action.add_theme_stylebox_override("normal", _style(Color(0.73, 0.91, 0.36), Color(0.73, 0.91, 0.36)))
	action.pressed.connect(_begin_deployment)
	left.add_child(action)
	start_button = action
	right_panel = _panel(root, Vector2(1180, 58), Vector2(260, 842), Color(0.075, 0.09, 0.078, 0.96))
	var right := right_panel
	var right_title := _label(right, "BASE STATUS", 18, Color(0.9, 0.94, 0.85))
	right_title.position = Vector2(18, 22)
	class_picker = OptionButton.new()
	class_picker.position = Vector2(16, 684)
	class_picker.size = Vector2(260, 40)
	for type_name in ["RIFLEMAN", "SNIPER"]:
		class_picker.add_item("SOLDIER TYPE: " + type_name)
	class_picker.item_selected.connect(func(index: int) -> void:
		next_class = index
		_select_building("barracks"))
	left.add_child(class_picker)
	info_label = _label(right, "", 13, Color(0.69, 0.76, 0.66))
	info_label.position = Vector2(18, 66)
	info_label.size = Vector2(225, 260)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label = _label(right, "READY TO BUILD", 12, Color(0.69, 0.83, 0.43))
	status_label.position = Vector2(18, 405)
	var deploy := Button.new()
	deploy.text = "DEPLOYMENT TOOL"
	deploy.position = Vector2(18, 445)
	deploy.size = Vector2(224, 48)
	deploy.add_theme_font_size_override("font_size", 13)
	deploy.pressed.connect(_toggle_deploy_tool)
	right.add_child(deploy)
	squad_picker = OptionButton.new()
	squad_picker.position = Vector2(18, 345)
	squad_picker.size = Vector2(224, 42)
	squad_picker.add_theme_font_size_override("font_size", 12)
	squad_picker.item_selected.connect(_on_squad_selected)
	right.add_child(squad_picker)
	play_button = Button.new()
	play_button.text = "PLAY AS COMMANDER  →"
	play_button.position = Vector2(18, 508)
	play_button.size = Vector2(224, 48)
	play_button.add_theme_font_size_override("font_size", 13)
	play_button.add_theme_stylebox_override("normal", _style(Color(0.73, 0.91, 0.36), Color(0.73, 0.91, 0.36)))
	play_button.add_theme_color_override("font_color", Color(0.08, 0.11, 0.07))
	play_button.pressed.connect(_enter_tps)
	right.add_child(play_button)
	restart_wave_button = Button.new()
	restart_wave_button.text = "RESTART CURRENT WAVE"
	restart_wave_button.position = Vector2(18, 562)
	restart_wave_button.size = Vector2(224, 32)
	restart_wave_button.add_theme_font_size_override("font_size", 11)
	restart_wave_button.add_theme_color_override("font_color", Color(0.9, 0.8, 0.68))
	restart_wave_button.add_theme_stylebox_override("normal", _style(Color(0.18, 0.12, 0.09), Color(0.48, 0.28, 0.17)))
	restart_wave_button.pressed.connect(_restart_current_wave)
	restart_wave_button.visible = false
	right.add_child(restart_wave_button)
	_refresh_squad_picker()
	var controls := _label(right, "WASD  MOVE\nMOUSE  LOOK\nRMB  AIM\nLMB  FIRE\nC  COMMAND SQUAD\nG  GATE\nESC  COMMAND VIEW", 11, Color(0.55, 0.62, 0.55))
	controls.position = Vector2(18, 600)
	var hint := _label(root, "Click to place  ·  Scroll to zoom  ·  Right drag to rotate  ·  Middle drag to move", 12, Color(0.78, 0.83, 0.74))
	hint.position = Vector2(390, 848)

func _panel(parent: Control, at: Vector2, size: Vector2, color: Color) -> Panel:
	var panel := Panel.new()
	panel.position = at
	panel.size = size
	panel.add_theme_stylebox_override("panel", _style(color, color))
	parent.add_child(panel)
	return panel

func _label(parent: Control, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

func _building_blurb(id: String) -> String:
	match id:
		"wall": return "Cover · soldiers can stand on top"
		"gate": return "Toggle open/closed · friendly route"
		"turret": return "Auto fire · medium range, fast"
		"sniper": return "Long range · high damage, slow"
		"sandbag": return "Low cover · protects defenders"
		"barbed_wire": return "Slows and damages raiders"
		"barracks": return "Recruit 3 soldiers · 10 squads + 5 replacements"
		_: return "Utility building · no upkeep"

func _select_building(id: String) -> void:
	if mode != "build": return
	erase_mode = false
	selected_building = id
	selected_rotation = 0
	rotation_button.text = "ROTATE 90°  ·  Q"
	placement_tool = false
	status_label.text = "PLACING: " + str(specs[id]["name"]).to_upper()

func _toggle_eraser() -> void:
	if mode not in ["build", "deploy"]: return
	erase_mode = not erase_mode
	selected_building = ""
	placement_tool = false
	status_label.text = "ERASER ON · MOVE OVER A BUILDING AND CLICK TO REMOVE + REFUND" if erase_mode else "ERASER OFF · SELECT A BUILDING OR DEPLOYMENT TOOL"
	if is_instance_valid(preview): preview.visible = erase_mode

func _erase_building_at_mouse() -> void:
	var mouse := get_viewport().get_mouse_position()
	var target: Node3D = null
	var closest_screen_distance := 88.0
	var closest_depth := INF
	for structure in buildings:
		if not is_instance_valid(structure): continue
		var point := structure.global_position + Vector3.UP * 1.0
		if camera.is_position_behind(point): continue
		var screen_point := camera.unproject_position(point)
		var screen_distance := screen_point.distance_to(mouse)
		var depth := camera.global_position.distance_to(point)
		if screen_distance < closest_screen_distance or (is_equal_approx(screen_distance, closest_screen_distance) and depth < closest_depth):
			closest_screen_distance = screen_distance
			closest_depth = depth
			target = structure
	if not is_instance_valid(target):
		status_label.text = "NO BUILDING UNDER THE ERASER BRUSH"
		return
	var building_id := str(target.get_meta("building_id", ""))
	if building_id == "hq":
		status_label.text = "HEADQUARTERS CANNOT BE ERASED"
		return
	var refund := int(specs.get(building_id, {}).get("cost", 0))
	if target.has_method("set_processing"): target.set_physics_process(false)
	buildings.erase(target)
	path_blocked_cache_dirty = true
	money += refund
	target.queue_free()
	status_label.text = "%s REMOVED · $%d REFUNDED" % [str(specs.get(building_id, {}).get("name", "BUILDING")).to_upper(), refund]
	play_sfx("build")
	_update_hud()

func _begin_deployment() -> void:
	if mode != "build": return
	selected_building = ""
	mode = "deploy"
	wave_kills = 0
	placement_tool = false
	phase_label.text = "DEPLOYMENT"
	status_label.text = "Recruit soldiers, assign squads to walls, then start the raid."
	start_button.text = "DEPLOYMENT PHASE"
	start_button.disabled = true
	play_button.disabled = not is_instance_valid(commander) and soldiers.is_empty()
	_update_hud()

func _toggle_deploy_tool() -> void:
	if mode != "deploy": return
	placement_tool = not placement_tool
	status_label.text = "SELECT A SQUAD, THEN CLICK GROUND OR WALL" if placement_tool else "DEPLOYMENT TOOL OFF"
	if placement_tool and selected_squad_index < 0:
		status_label.text = "RECRUIT A SQUAD AND SELECT IT FIRST"

func _refresh_squad_picker() -> void:
	if not is_instance_valid(squad_picker): return
	squad_picker.clear()
	var first_available := -1
	for i in range(squads.size()):
		var group: Dictionary = squads[i]
		var count := _alive_squad(i).size()
		if count == 0: continue
		var label := "%s  ·  %d READY" % [group["name"], count]
		squad_picker.add_item(label)
		squad_picker.set_item_metadata(squad_picker.item_count - 1, i)
		if count > 0 and first_available < 0: first_available = squad_picker.item_count - 1
	if squad_picker.item_count == 0:
		squad_picker.add_item("NO SQUADS AVAILABLE")
		squad_picker.disabled = true
		selected_squad_index = -1
		return
	squad_picker.disabled = false
	var chosen := 0
	for item in range(squad_picker.item_count):
		if int(squad_picker.get_item_metadata(item)) == selected_squad_index: chosen = item
	selected_squad_index = int(squad_picker.get_item_metadata(chosen))
	squad_picker.select(chosen)

func _alive_squad(index: int) -> Array:
	var living: Array = []
	if index < 0 or index >= squads.size(): return living
	for troop in squads[index]["soldiers"]:
		if is_instance_valid(troop): living.append(troop)
	return living

func _on_squad_selected(option_index: int) -> void:
	if not is_instance_valid(squad_picker) or option_index < 0 or option_index >= squad_picker.item_count: return
	selected_squad_index = int(squad_picker.get_item_metadata(option_index))
	if mode == "deploy" and placement_tool:
		status_label.text = "CLICK GROUND OR A WALL TO DEPLOY %s" % squads[selected_squad_index]["name"]

func _assign_squad(at: Vector3, force_wall := false, selected_soldiers: Array = []) -> void:
	var team: Array = selected_soldiers if not selected_soldiers.is_empty() else (_alive_squad(selected_squad_index) if placement_tool else soldiers)
	if team.is_empty():
		status_label.text = "Select a squad with living soldiers first."
		return
	var anchor := at
	var tangent := Vector3.RIGHT
	var normal := Vector3.BACK
	var nearest_wall: Node3D = null
	var nearest_wall_size := Vector2.ZERO
	var wall_distance := 7.0
	for structure in buildings:
		if not is_instance_valid(structure) or structure.get_meta("building_id") != "wall": continue
		var distance := Vector2(at.x, at.z).distance_to(Vector2(structure.global_position.x, structure.global_position.z))
		if distance < wall_distance:
			wall_distance = distance
			nearest_wall = structure
	if nearest_wall:
		var wall_size: Vector2 = nearest_wall.get_meta("footprint")
		nearest_wall_size = wall_size
		if force_wall:
			anchor = nearest_wall.global_position + Vector3.UP * (float(nearest_wall.get_meta("deck_height", 2.4)) + 0.015)
			if wall_size.x >= wall_size.y: tangent = nearest_wall.global_transform.basis.x.normalized()
			else: tangent = nearest_wall.global_transform.basis.z.normalized()
			normal = Vector3.UP
		elif wall_size.x >= wall_size.y:
			tangent = nearest_wall.global_transform.basis.x.normalized()
			var local_side := nearest_wall.to_local(at).z
			normal = nearest_wall.global_transform.basis.z.normalized() if local_side > 0.0 else -nearest_wall.global_transform.basis.z.normalized()
			anchor = nearest_wall.global_position + normal * (wall_size.y * 0.5 + 1.0)
		else:
			tangent = nearest_wall.global_transform.basis.z.normalized()
			var local_side := nearest_wall.to_local(at).x
			normal = nearest_wall.global_transform.basis.x.normalized() if local_side > 0.0 else -nearest_wall.global_transform.basis.x.normalized()
			anchor = nearest_wall.global_position + normal * (wall_size.x * 0.5 + 1.0)
	for i in range(team.size()):
		var row := floori(float(i) / 3.0)
		var col := i % 3
		var offset := tangent * ((float(col) - 1.0) * 1.1) + normal * (float(row) * 1.1)
		if force_wall:
			var along_wall := (float(i) - float(team.size() - 1) * 0.5) * 0.72
			var wall_half_length: float = (nearest_wall_size.x if nearest_wall_size.x >= nearest_wall_size.y else nearest_wall_size.y) * 0.5
			along_wall = clampf(along_wall, -wall_half_length + 0.55, wall_half_length - 0.55)
			offset = tangent * along_wall
		if force_wall and nearest_wall:
			team[i].global_position = anchor + offset
		team[i].call("set_command", anchor + offset, force_wall and is_instance_valid(nearest_wall))
	status_label.text = "SQUAD POSITION SET  ·  %d DEFENDERS" % team.size()

func _toggle_nearest_gate() -> void:
	var point := _ground_point()
	if point == Vector3.INF: return
	_toggle_gate_near_point(point, 5.0)

func toggle_gate_near_commander() -> void:
	if not is_instance_valid(commander): return
	_toggle_gate_near_point(commander.global_position, 9.0)

func _toggle_gate_near_point(point: Vector3, radius: float) -> void:
	var nearest: Node3D = null
	var distance := radius
	for structure in buildings:
		if not is_instance_valid(structure) or structure.get_meta("building_id") != "gate": continue
		var candidate := Vector2(point.x, point.z).distance_to(Vector2(structure.global_position.x, structure.global_position.z))
		if candidate < distance:
			distance = candidate
			nearest = structure
	if nearest:
		nearest.call("toggle_gate")
		path_blocked_cache_dirty = true
		play_sfx("build")
		status_label.text = "GATE OPENED" if nearest.get_meta("gate_open") else "GATE CLOSED"

func _screen_hit(active_camera: Camera3D, screen_point: Vector2, distance: float) -> Dictionary:
	var origin := active_camera.project_ray_origin(screen_point)
	var direction := active_camera.project_ray_normal(screen_point)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * distance)
	return get_world_3d().direct_space_state.intersect_ray(query)

func issue_commander_order() -> void:
	if not is_instance_valid(soldier_player) or soldiers.is_empty(): return
	var center := get_viewport().get_visible_rect().size * 0.5
	var hit := _screen_hit(soldier_player.view_camera, center, 90.0)
	if hit.is_empty(): return
	var wall_order: bool = hit["collider"].is_in_group("buildings") and hit["collider"].get_meta("building_id") == "wall"
	_assign_squad(hit["position"], wall_order)
	phase_label.text = "SQUAD ORDER SENT"
	play_sfx("radio")

func _enter_tps() -> void:
	if mode not in ["deploy", "raid"]: return
	if not is_instance_valid(commander) and soldiers.is_empty(): return
	var starting_raid := mode == "deploy"
	if starting_raid:
		mode = "raid"
		wave_start_money = money
		wave_start_points = kill_points_total
		wave_start_player_kills = player_kill_score
		placement_tool = false
		spawn_left = 24 + (wave - 1) * 8
		raid_time_remaining = 60.0 + float(wave - 1) * 15.0
		spawn_interval = raid_time_remaining / float(spawn_left)
		enemies_left = spawn_left
		spawn_timer = 0.6
		extras.banner("WAVE %d  -  %d HOSTILES" % [wave, spawn_left])
	var chosen = commander if is_instance_valid(commander) else soldiers[0]
	command_view_active = false
	spectator_mode = false
	_sync_command_menu_button()
	soldier_player = chosen
	soldier_player.call("enter_player_mode")
	left_panel.hide()
	right_panel.hide()
	crosshair.show()
	combat_help.show()
	combat_health_label.show()
	combat_ammo_label.show()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	phase_label.text = "RAID WAVE %02d" % wave
	status_label.text = "WAVE IN PROGRESS  ·  ESC TO COMMAND VIEW"
	play_button.disabled = true
	_update_hud()

func return_to_command_view() -> void:
	if mode != "raid": return
	if is_instance_valid(soldier_player):
		soldier_player.call("exit_player_mode")
		camera.current = true
	command_view_active = true
	spectator_mode = false
	_sync_command_menu_button()
	left_panel.show()
	right_panel.show()
	crosshair.hide()
	combat_help.hide()
	combat_health_label.hide()
	combat_ammo_label.hide()
	scope_overlay.set("active", false)
	_set_aim_effects_hidden(false)
	play_button.text = "RESUME SOLDIER  →"
	play_button.disabled = false
	mode = "raid"

func _update_preview() -> void:
	if selected_building == "" and not placement_tool and not erase_mode:
		if is_instance_valid(preview): preview.visible = false
		return
	var point := _ground_point()
	if point == Vector3.INF: return
	if not is_instance_valid(preview):
		preview = MeshInstance3D.new()
		preview_material = StandardMaterial3D.new()
		preview_material.albedo_color = Color(0.64, 0.89, 0.33, 0.38)
		preview_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		preview_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		preview.material_override = preview_material
		add_child(preview)
	if erase_mode:
		if not preview.mesh is CylinderMesh:
			var brush := CylinderMesh.new()
			brush.top_radius = 1.35
			brush.bottom_radius = 1.35
			brush.height = 0.08
			preview.mesh = brush
	else:
		if not preview.mesh is BoxMesh:
			var box := BoxMesh.new()
			box.size = Vector3(2.0, 0.1, 2.0)
			preview.mesh = box
	preview.visible = true
	preview.position = _snap(point) + Vector3(0, 0.08, 0)
	if erase_mode:
		preview.position = _snap(point) + Vector3(0.0, 0.12, 0.0)
		preview.rotation = Vector3.ZERO
		preview_material.albedo_color = Color(0.95, 0.22, 0.12, 0.6)
		return
	if selected_building != "":
		var footprint: Vector2 = specs[selected_building]["size"]
		if selected_rotation % 2 == 1: footprint = Vector2(footprint.y, footprint.x)
		preview.mesh.size = Vector3(footprint.x, 0.1, footprint.y)
		preview.rotation.y = float(selected_rotation) * PI * 0.5
	else:
		preview.mesh.size = Vector3(1.0, 0.1, 1.0)
	var can_place := true
	if selected_building != "":
		var check_size: Vector2 = specs[selected_building]["size"]
		if selected_rotation % 2 == 1: check_size = Vector2(check_size.y, check_size.x)
		can_place = (FREE_BUILD_MODE or money >= int(specs[selected_building]["cost"])) and _is_placement_clear(_snap(point), check_size)
	preview_material.albedo_color = Color(0.64, 0.89, 0.33, 0.38) if can_place else Color(0.94, 0.29, 0.2, 0.45)

func _ground_point() -> Vector3:
	var mouse := get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(mouse)
	var direction := camera.project_ray_normal(mouse)
	var excluded: Array[RID] = []
	for attempt in range(32):
		var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 180.0)
		query.exclude = excluded
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty(): return Vector3.INF
		var collider: Object = hit.get("collider")
		if is_instance_valid(collider) and collider is Node and (collider as Node).is_in_group("terrain"):
			var terrain_point: Vector3 = hit["position"]
			if absf(terrain_point.x) > HALF_MAP + 1.0 or absf(terrain_point.z) > HALF_MAP + 1.0: return Vector3.INF
			return terrain_point
		if collider is CollisionObject3D:
			excluded.append((collider as CollisionObject3D).get_rid())
		else:
			return Vector3.INF
	return Vector3.INF

func _snap(point: Vector3) -> Vector3:
	if not placement_grid_enabled:
		return Vector3(point.x, _terrain_height(point.x, point.z), point.z)
	var x := roundf(point.x / GRID) * GRID
	var z := roundf(point.z / GRID) * GRID
	return Vector3(x, _terrain_height(x, z), z)

func _toggle_placement_grid() -> void:
	placement_grid_enabled = not placement_grid_enabled
	if is_instance_valid(placement_grid): placement_grid.visible = placement_grid_enabled
	if is_instance_valid(grid_button): grid_button.text = "GRID  ON  ·  V" if placement_grid_enabled else "GRID  OFF  ·  V"
	status_label.text = "PLACEMENT GRID %s" % ("ON · SNAPPING ENABLED" if placement_grid_enabled else "OFF · FREE PLACEMENT")

func _place_building(point: Vector3) -> void:
	var spec: Dictionary = specs[selected_building]
	var footprint: Vector2 = spec["size"]
	if selected_rotation % 2 == 1:
		footprint = Vector2(footprint.y, footprint.x)
	if selected_building == "barracks" and not _can_recruit_squad():
		status_label.text = _squad_recruit_block_reason()
		return
	if not FREE_BUILD_MODE and money < int(spec["cost"]):
		status_label.text = "NOT ENOUGH FUNDS FOR %s" % str(spec["name"]).to_upper()
		return
	var at := _snap(point)
	if selected_building == "barracks":
		var is_reinforcement := squads.size() >= REGULAR_SQUAD_LIMIT
		var spawn_origin := hq.global_position if is_reinforcement and is_instance_valid(hq) else at
		var spawn_at := _find_squad_spawn(spawn_origin)
		if spawn_at == Vector3.INF:
			status_label.text = "NO CLEAR SPACE NEAR HQ FOR REINFORCEMENTS" if is_reinforcement else "NO CLEAR SPACE TO DEPLOY THIS SQUAD"
			return
		if not FREE_BUILD_MODE: money -= int(spec["cost"])
		_recruit_squad(spawn_at, is_reinforcement)
		if is_reinforcement:
			_assign_reinforcement_to_hq(squads.size() - 1)
			status_label.text = "HQ REINFORCEMENT CALLED  ·  3 SOLDIERS DEFENDING"
		else:
			status_label.text = "SQUAD RECRUITED  ·  3 SOLDIERS READY"
		play_sfx("build")
		_update_hud()
		return
	if not _is_placement_clear(at, footprint):
		status_label.text = "TOO CLOSE TO ANOTHER STRUCTURE OR MAP EDGE"
		return
	if not FREE_BUILD_MODE: money -= int(spec["cost"])
	var new_building := _create_building(selected_building, at, spec)
	new_building.rotation.y = float(selected_rotation) * PI * 0.5
	new_building.set_meta("footprint", footprint)
	buildings.append(new_building)
	path_blocked_cache_dirty = true
	status_label.text = "%s DEPLOYED" % str(spec["name"]).to_upper()
	play_sfx("build")
	_update_hud()

func _is_placement_clear(at: Vector3, size: Vector2) -> bool:
	if absf(at.x) + size.x * 0.5 > HALF_MAP - 1.0 or absf(at.z) + size.y * 0.5 > HALF_MAP - 1.0: return false
	for structure in buildings:
		if not is_instance_valid(structure): continue
		var other: Vector2 = structure.get_meta("footprint")
		var other_pos := structure.global_position
		if absf(at.x - other_pos.x) < (size.x + other.x) * 0.5 - 0.01 and absf(at.z - other_pos.z) < (size.y + other.y) * 0.5 - 0.01:
			return false
	return true

func _find_squad_spawn(origin: Vector3) -> Vector3:
	for radius in range(0, 8):
		for x in range(-radius, radius + 1):
			for z in range(-radius, radius + 1):
				if maxi(absi(x), absi(z)) != radius: continue
				var candidate := origin + Vector3(float(x) * GRID, 0.0, float(z) * GRID)
				if absf(candidate.x) > 34.0 or absf(candidate.z) > 34.0: continue
				if _is_placement_clear(candidate, Vector2(1.5, 1.5)): return candidate
	return Vector3.INF

func _can_recruit_squad() -> bool:
	if squads.size() < REGULAR_SQUAD_LIMIT:
		return true
	if squads.size() >= MAX_SQUADS:
		return false
	var reinforcements_used := squads.size() - REGULAR_SQUAD_LIMIT
	if reinforcements_used >= MAX_REINFORCEMENT_SQUADS:
		return false
	var wiped_squads := 0
	for squad_index in range(squads.size()):
		if _alive_squad(squad_index).is_empty():
			wiped_squads += 1
	return reinforcements_used < mini(wiped_squads, MAX_REINFORCEMENT_SQUADS)

func _squad_recruit_block_reason() -> String:
	if squads.size() >= MAX_SQUADS:
		return "SQUAD LIMIT REACHED  ·  15 / 15"
	var reinforcements_used := maxi(0, squads.size() - REGULAR_SQUAD_LIMIT)
	if reinforcements_used >= MAX_REINFORCEMENT_SQUADS:
		return "ALL 5 HQ REINFORCEMENTS USED"
	return "HQ REINFORCEMENTS UNLOCK WHEN A SQUAD IS WIPED"

func _recruit_squad(at: Vector3, is_reinforcement := false) -> void:
	if not _can_recruit_squad():
		status_label.text = _squad_recruit_block_reason()
		return
	var squad_soldiers: Array[CharacterBody3D] = []
	var squad_number := squads.size() + 1
	for i in range(3):
		var soldier: CharacterBody3D = SoldierScript.new()
		soldier.set("game", self)
		soldier.set_meta("squad_number", squad_number)
		soldier.position = at + Vector3(float(i - 1) * 0.9, 0.1, 0.0)
		add_child(soldier)
		soldier.set_class(next_class)
		soldier.call("upgrade_for_wave", defender_level)
		soldiers.append(soldier)
		squad_soldiers.append(soldier)
	squads.append({"name": "SQUAD %02d" % squad_number, "building": null, "soldiers": squad_soldiers, "order": "HQ DEFENSE" if is_reinforcement else "IDLE", "is_reinforcement": is_reinforcement})
	_refresh_squad_picker()

func _assign_reinforcement_to_hq(squad_index: int) -> void:
	if not is_instance_valid(hq) or squad_index < 0 or squad_index >= squads.size():
		return
	var troops := _alive_squad(squad_index)
	if troops.is_empty():
		return
	var reinforcement_index := squad_index - REGULAR_SQUAD_LIMIT
	var angle := TAU * float(reinforcement_index) / float(MAX_REINFORCEMENT_SQUADS)
	var outward := Vector3(cos(angle), 0.0, sin(angle))
	var tangent := Vector3(-outward.z, 0.0, outward.x)
	var anchor := hq.global_position + outward * 8.0
	for troop_index in range(troops.size()):
		var post := anchor + tangent * (float(troop_index) - float(troops.size() - 1) * 0.5) * 1.4
		post.y = _terrain_height(post.x, post.z)
		troops[troop_index].call("set_command", post)

func _spawn_enemy() -> void:
	var enemy: CharacterBody3D = EnemyScript.new()
	var enemy_kind := 0
	if wave >= 5 and spawn_left % 13 == 0:
		enemy_kind = 5
	elif wave >= 4 and spawn_left % 11 == 0:
		enemy_kind = 3
	elif wave >= 3 and spawn_left % 9 == 0:
		enemy_kind = 4
	elif wave >= 3 and spawn_left % 4 == 0:
		enemy_kind = 2
	elif wave >= 2 and spawn_left % 3 == 0:
		enemy_kind = 1
	enemy.call("configure", self, enemy_kind, wave)
	var angle := randf_range(0, TAU)
	var spawn_radius := 43.0 if enemy_kind in [4, 5] else 44.0
	var spawn_x := cos(angle) * spawn_radius
	var spawn_z := sin(angle) * spawn_radius
	var spawn_position := Vector3(spawn_x, _terrain_height(spawn_x, spawn_z) + (7.0 if enemy_kind == 5 else 0.12), spawn_z)
	enemy.position = spawn_position
	var path_points: Array[Vector3] = []
	if enemy_kind not in [4, 5] and is_instance_valid(hq):
		path_points = _find_path(spawn_position, hq.global_position)
	add_child(enemy)
	if is_instance_valid(enemy) and enemy.is_inside_tree() and enemy_kind not in [4, 5]:
		enemy.call("set_path", path_points)
	# Starting after wave 2, ordinary raiders arrive in two-person fire teams.
	# Keep specialist vehicles and snipers as single spawns and do not count the
	# partner against the wave's scheduled spawn slots.
	if wave >= 3 and enemy_kind in [0, 1, 2]:
		var partner: CharacterBody3D = EnemyScript.new()
		partner.call("configure", self, enemy_kind, wave)
		var partner_angle := angle + randf_range(-0.09, 0.09)
		var partner_x := cos(partner_angle) * (spawn_radius - 1.6)
		var partner_z := sin(partner_angle) * (spawn_radius - 1.6)
		var partner_position := Vector3(partner_x, _terrain_height(partner_x, partner_z) + 0.12, partner_z)
		partner.position = partner_position
		var partner_path: Array[Vector3] = []
		if is_instance_valid(hq):
			partner_path = _find_path(partner_position, hq.global_position)
		add_child(partner)
		if is_instance_valid(partner) and partner.is_inside_tree():
			partner.call("set_path", partner_path)

func _find_path(start: Vector3, target: Vector3) -> Array[Vector3]:
	var start_cell := Vector2i(roundi(start.x / GRID), roundi(start.z / GRID))
	var goal_cell := Vector2i(roundi(target.x / GRID), roundi(target.z / GRID))
	if _path_cell_blocked(goal_cell):
		var nearest_open := goal_cell
		var nearest_distance := INF
		for radius in range(1, 10):
			for dx in range(-radius, radius + 1):
				for dz in range(-radius, radius + 1):
					if maxi(absi(dx), absi(dz)) != radius: continue
					var candidate := goal_cell + Vector2i(dx, dz)
					if absf(float(candidate.x)) * GRID > HALF_MAP or absf(float(candidate.y)) * GRID > HALF_MAP: continue
					if _path_cell_blocked(candidate): continue
					var candidate_distance := Vector2(float(candidate.x) * GRID, float(candidate.y) * GRID).distance_to(Vector2(target.x, target.z))
					if candidate_distance < nearest_distance:
						nearest_distance = candidate_distance
						nearest_open = candidate
			if nearest_distance < INF: break
		goal_cell = nearest_open
	var open: Array[Vector2i] = [start_cell]
	var came_from: Dictionary = {}
	var cost: Dictionary = {start_cell: 0}
	var found := false
	var blocked := {}
	while not open.is_empty():
		var best_i := 0
		var best_f := INF
		for i in range(open.size()):
			var c: Vector2i = open[i]
			var h := absf(float(c.x - goal_cell.x)) + absf(float(c.y - goal_cell.y))
			var f := float(cost[c]) + h
			if f < best_f:
				best_f = f
				best_i = i
		var current: Vector2i = open.pop_at(best_i)
		if current == goal_cell:
			found = true
			break
		for step in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next: Vector2i = current + Vector2i(step)
			if absf(float(next.x)) * GRID > HALF_MAP or absf(float(next.y)) * GRID > HALF_MAP: continue
			if not blocked.has(next): blocked[next] = _path_cell_blocked(next)
			if next != goal_cell and blocked[next]: continue
			var new_cost := int(cost[current]) + 1
			if not cost.has(next) or new_cost < int(cost[next]):
				cost[next] = new_cost
				came_from[next] = current
				if not open.has(next): open.append(next)
	if not found:
		var fallback_cell := start_cell
		var fallback_distance := INF
		for reachable in cost.keys():
			var reachable_cell: Vector2i = reachable
			var distance := Vector2(float(reachable_cell.x) * GRID, float(reachable_cell.y) * GRID).distance_to(Vector2(target.x, target.z))
			if distance < fallback_distance:
				fallback_distance = distance
				fallback_cell = reachable_cell
		goal_cell = fallback_cell
		found = true
	if not found: return []
	var cells: Array[Vector2i] = [goal_cell]
	var step_cell := goal_cell
	while step_cell != start_cell and came_from.has(step_cell):
		step_cell = came_from[step_cell]
		cells.push_front(step_cell)
	var points: Array[Vector3] = []
	for cell in cells:
		var x := float(cell.x) * GRID
		var z := float(cell.y) * GRID
		points.append(Vector3(x, _terrain_height(x, z), z))
	return points

func _path_cell_blocked(cell: Vector2i) -> bool:
	if path_blocked_cache_dirty:
		_rebuild_path_blocked_cache()
	return path_blocked_cells.has(cell)

func _rebuild_path_blocked_cache() -> void:
	path_blocked_cells.clear()
	for structure in buildings:
		if not is_instance_valid(structure): continue
		var building_id: String = structure.get_meta("building_id", "")
		if building_id == "barbed_wire": continue
		if building_id == "gate" and structure.get_meta("gate_open", true) == true:
			continue
		var footprint: Vector2 = structure.get_meta("model_footprint", structure.get_meta("footprint", Vector2.ONE))
		var bound_radius := Vector2(footprint.x * 0.5 + 0.72, footprint.y * 0.5 + 0.72).length()
		var min_x := maxi(-24, floori((structure.global_position.x - bound_radius) / GRID))
		var max_x := mini(24, ceili((structure.global_position.x + bound_radius) / GRID))
		var min_z := maxi(-24, floori((structure.global_position.z - bound_radius) / GRID))
		var max_z := mini(24, ceili((structure.global_position.z + bound_radius) / GRID))
		for cell_x in range(min_x, max_x + 1):
			for cell_z in range(min_z, max_z + 1):
				var point := Vector3(float(cell_x) * GRID, 0.0, float(cell_z) * GRID)
				var local_point := structure.to_local(point)
				if absf(local_point.x) < footprint.x * 0.5 + 0.72 and absf(local_point.z) < footprint.y * 0.5 + 0.72:
					path_blocked_cells[Vector2i(cell_x, cell_z)] = true
	path_blocked_cache_dirty = false

func _turret_fire() -> void:
	for structure in buildings:
		if not is_instance_valid(structure): continue
		var kind: String = structure.get_meta("building_id")
		if kind not in ["turret", "sniper"]: continue
		var wait := maxf(0.0, float(structure.get_meta("fire_wait", 0.0)) - 0.55)
		structure.set_meta("fire_wait", wait)
		if wait > 0.0: continue
		var target: Node3D = null
		var closest := 15.0 if kind == "turret" else 31.0
		for enemy in cached_enemy_actors:
			if not is_instance_valid(enemy): continue
			var distance := structure.global_position.distance_to(enemy.global_position)
			if distance < closest:
				closest = distance
				target = enemy
		if target:
			var aim_head := structure.get_node_or_null("AimHead") as Node3D
			if aim_head:
				var flat_target := Vector3(target.global_position.x, aim_head.global_position.y, target.global_position.z)
				if aim_head.global_position.distance_squared_to(flat_target) > 0.0001:
					aim_head.look_at(flat_target, Vector3.UP)
			var muzzle_y := 3.2
			var ray := PhysicsRayQueryParameters3D.create(structure.global_position + Vector3.UP * muzzle_y, target.global_position + Vector3.UP * 0.9)
			ray.exclude = [structure.get_rid()]
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			if hit and hit.collider == target:
				var muzzle := aim_head.global_position + (-aim_head.global_transform.basis.z * (2.05 if kind == "sniper" else 1.65)) if aim_head else structure.global_position + Vector3.UP * muzzle_y
				var aim_direction := (target.global_position + Vector3.UP * 0.9 - muzzle).normalized()
				spawn_bullet(structure, muzzle, aim_direction, 58.0 if kind == "turret" else 82.0, 20.0 if kind == "turret" else 52.0, "friendly", Color(1.0, 0.76, 0.27))
				spawn_muzzle_flash(muzzle, Color(1.0, 0.72, 0.24))
				play_sfx("turret", muzzle)
				structure.set_meta("fire_wait", 0.65 if kind == "turret" else 1.65)

func enemy_destroyed(enemy: Node3D, score_points: int = 25) -> void:
	if is_instance_valid(enemy):
		wave_kills += 1
		var kill_points := maxi(0, score_points)
		money += kill_points
		kill_points_total += kill_points
		if kill_points >= 50: player_kill_score += 1
		if is_instance_valid(kill_score_label): kill_score_label.text = "KILLS  %d  ·  %d PTS" % [player_kill_score, kill_points_total]
		fx.play("die", enemy.global_position)
		if enemy.is_tank or enemy.is_helicopter:
			spawn_explosion(enemy.global_position, 12.0 if enemy.is_helicopter else 10.0, Color(1.0, 0.36, 0.08))
		Visuals.spawn_fallen(self, enemy.character_model)
		enemy.queue_free()
	_update_hud()

func defender_lost(defender: Node3D) -> void:
	var was_player: bool = defender == soldier_player
	if soldiers.has(defender): soldiers.erase(defender)
	if was_player:
		soldier_player = null
		command_view_active = true
		spectator_mode = true
		_sync_command_menu_button()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		camera.current = true
		left_panel.show()
		right_panel.show()
		crosshair.hide()
		combat_help.hide()
		combat_health_label.hide()
		combat_ammo_label.hide()
		scope_overlay.set("active", false)
		play_button.text = "PLAY AS SOLDIER  →"
		status_label.text = "SOLDIER DOWN  ·  PICK ANOTHER DEFENDER OR HOLD THE BASE"
	Visuals.spawn_fallen(self, defender.character_model)
	defender.queue_free()
	_refresh_squad_picker()
	_update_hud()

func building_destroyed(building: Node3D) -> void:
	if building == hq:
		if mode == "game_over": return
		mode = "game_over"
		if is_instance_valid(soldier_player) and soldier_player.is_player:
			soldier_player.exit_player_mode()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		camera.current = true
		command_view_active = false
		spectator_mode = false
		_sync_command_menu_button()
		left_panel.show()
		right_panel.show()
		crosshair.hide()
		combat_help.hide()
		combat_health_label.hide()
		combat_ammo_label.hide()
		scope_overlay.set("active", false)
		extras.banner("BASE LOST")
		phase_label.text = "BASE LOST"
		status_label.text = "HEADQUARTERS DESTROYED · RAID FAILED"
		start_button.text = "RESTART BASE"
		start_button.disabled = false
		start_button.pressed.disconnect(_begin_deployment)
		start_button.pressed.connect(_restart)
	if buildings.has(building):
		buildings.erase(building)
		path_blocked_cache_dirty = true
	_refresh_squad_picker()
	_update_hud()

func _wave_cleared() -> void:
	if mode != "raid": return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return_to_command_view()
	mode = "build"
	# Clear rewards grow with the endless wave count. Kill pay is additional;
	# this guaranteed payout covers a basic rebuild/recruit cycle after a rough wave.
	var reward := 320 + wave * 85 + mini(wave * wave * 3, 3000)
	for structure in buildings:
		if is_instance_valid(structure) and structure.get_meta("building_id") == "generator": reward += 100 + wave * 12
	money += reward
	_resupply()
	_apply_wave_upgrades()
	if wave % 2 == 0: base_level += 1
	status_label.text = "WAVE %02d CLEARED  ·  REWARD $%d" % [wave, reward]
	wave += 1
	start_button.text = "START RAID PREP  →"
	start_button.disabled = false
	phase_label.text = "BUILD PHASE"
	command_view_active = false
	_sync_command_menu_button()
	play_button.text = "PLAY AS COMMANDER  →"
	extras.banner("WAVE CLEARED  +$%d" % reward)
	_update_hud()

func _restart_current_wave() -> void:
	if mode != "raid": return
	if is_instance_valid(soldier_player):
		soldier_player.call("exit_player_mode")
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy): enemy.queue_free()
	wave_kills = 0
	money = wave_start_money
	kill_points_total = wave_start_points
	player_kill_score = wave_start_player_kills
	if is_instance_valid(kill_score_label):
		kill_score_label.text = "KILLS  %d  ·  %d PTS" % [player_kill_score, kill_points_total]
	_resupply()
	mode = "deploy"
	command_view_active = false
	spectator_mode = false
	_sync_command_menu_button()
	_set_aim_effects_hidden(false)
	_enter_tps()
	status_label.text = "WAVE %02d RESTARTED  ·  DEFENDERS RESUPPLIED" % wave
	if is_instance_valid(extras): extras.banner("WAVE %d RESTARTED" % wave)

func _resupply() -> void:
	# Between waves: the commander returns, everyone heals and reloads, the HQ is patched up.
	if not is_instance_valid(commander): _make_commander()
	commander.resupply()
	for troop in soldiers:
		if is_instance_valid(troop): troop.resupply()
	for structure in buildings:
		if is_instance_valid(structure):
			var top: float = structure.get_meta("max_hp")
			structure.set_meta("hp", minf(top, float(structure.get_meta("hp")) + top * 0.35))

func _apply_wave_upgrades() -> void:
	# Gentle permanent growth each cleared wave: about 2.5% more HP per level.
	hq_level = mini(hq_level + 1, 10)
	defender_level = mini(defender_level + 1, 10)
	if is_instance_valid(hq):
		if hq_level <= 10 and hq_level > int(hq.get_meta("level", 1)):
			var old_max: float = float(hq.get_meta("max_hp", 1000.0))
			var hp_gain := maxf(20.0, old_max * 0.025)
			var new_max := old_max + hp_gain
			hq.set_meta("max_hp", new_max)
			hq.set_meta("hp", minf(new_max, float(hq.get_meta("hp", old_max)) + hp_gain))
		hq.set_meta("level", hq_level)
	if is_instance_valid(commander):
		commander.call("upgrade_for_wave", defender_level)
	for troop in soldiers:
		if is_instance_valid(troop):
			troop.call("upgrade_for_wave", defender_level)

func _restart() -> void:
	get_tree().reload_current_scene()

func _set_aim_effects_hidden(hidden: bool) -> void:
	aim_effects_hidden = hidden
	for light_index in range(muzzle_light_pool.size()):
		if is_instance_valid(muzzle_light_pool[light_index]):
			muzzle_light_pool[light_index].visible = not hidden and muzzle_light_time_left[light_index] > 0.0
	if is_instance_valid(fx):
		fx.visible = not hidden
		fx.call("set_aim_suppressed", hidden)
	for visual in get_tree().get_nodes_in_group("aim_hidden_effects"):
		if is_instance_valid(visual): visual.visible = not hidden

func _update_hud() -> void:
	if not is_instance_valid(info_label): return
	money_label.text = "FREE PLAY" if FREE_BUILD_MODE else "$%d" % money
	var hq_hp: int = int(hq.get_meta("hp")) if is_instance_valid(hq) else 0
	var hq_max_hp: int = int(hq.get_meta("max_hp")) if is_instance_valid(hq) else 0
	info_label.text = "BASE LEVEL  %02d\nNEXT RAID  %02d\n\nHQ LEVEL  %02d  ·  %d / %d HP\nDEFENDER LEVEL  %02d\nSTRUCTURES  %d\nSQUADS  %d / %d\nSOLDIERS  %d\nCOMMANDER  %s\n\nClear each wave for a small permanent HQ and defender health upgrade." % [base_level, wave, hq_level, hq_hp, hq_max_hp, defender_level, buildings.size(), squads.size(), MAX_SQUADS, soldiers.size(), "READY" if is_instance_valid(commander) else "LOST"]
	play_button.disabled = mode not in ["deploy", "raid"] or (not is_instance_valid(commander) and soldiers.is_empty())

func _rotate_preview() -> void:
	selected_rotation = (selected_rotation + 1) % 4
	if is_instance_valid(rotation_button):
		rotation_button.text = "ROTATION %d°  ·  Q" % (selected_rotation * 90)
	if is_instance_valid(preview): preview.rotation.y = float(selected_rotation) * PI * 0.5

func _material(color: Color, roughness := 0.9) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material
