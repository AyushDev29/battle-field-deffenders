extends Node3D

const SMOKE = preload("res://assets/kenney/sprites/smoke.png")
const BOOM = preload("res://assets/kenney/sounds/enemy_destroy.ogg")

var fires: Array[OmniLight3D] = []
var clock := 0.0
var next_boom := 4.0

func _ready() -> void:
	_grade()
	# Scenery sits outside the playable square, so pathfinding and bullets are unaffected.
	for side in [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(1, 0, 0)]:
		var across := Vector3(side.z, 0, side.x)
		_box(side * 80.0 + Vector3(0, -0.4, 0), Vector3(160, 0.6, 60) if side.x == 0 else Vector3(60, 0.6, 160), Color(0.13, 0.12, 0.09))
		for i in range(7):
			var at: Vector3 = side * randf_range(56, 74) + across * (float(i - 3) * 17.0 + randf_range(-4, 4))
			_ruin(at)
			if i % 2 == 0:
				_fire(at + Vector3(0, 1.0, 0) - side * 4.0)
	var props = load("res://scripts/props.gd")
	for x in [-30.0, 0.0, 30.0]:
		props.truck(self, Vector3(x - 8.0, 0, -53), PI * 0.5)
		props.apc(self, Vector3(x + 8.0, 0, 53), -PI * 0.5)
	for x in [-52.0, 52.0]:
		for z in [-30.0, 30.0]:
			props.watchtower(self, Vector3(x, 0, z))
		props.bunker(self, Vector3(x * 1.02, 0, 0), -signf(x) * PI * 0.5)
	var ash := _particles(Color(0.8, 0.7, 0.55, 0.5), 350, 9.0, 0.09)
	ash.position.y = 9.0
	ash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ash.emission_box_extents = Vector3(48, 8, 48)
	ash.direction = Vector3(1, -0.2, 0.3)
	ash.initial_velocity_max = 1.5

func _grade() -> void:
	for node in get_parent().get_children():
		if node is WorldEnvironment:
			var env: Environment = node.environment
			env.tonemap_mode = Environment.TONE_MAPPER_ACES
			env.ssao_enabled = true
			env.ssao_intensity = 2.5
			env.ssil_enabled = true
			env.glow_intensity = 0.8
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.006
			env.volumetric_fog_albedo = Color(0.75, 0.66, 0.55)
			env.adjustment_contrast = 1.12
			env.adjustment_saturation = 0.92
			var sky: ProceduralSkyMaterial = env.sky.sky_material
			sky.sky_top_color = Color(0.2, 0.25, 0.34)
			sky.sky_horizon_color = Color(0.82, 0.52, 0.32)
			sky.ground_horizon_color = Color(0.5, 0.36, 0.26)
		elif node is DirectionalLight3D:
			node.rotation_degrees = Vector3(-24, -42, 0)
			node.light_color = Color(1.0, 0.76, 0.52)
			node.light_energy = 1.35

func _box(at: Vector3, size: Vector3, color: Color, tilt := 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.95
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = mat
	piece.position = at
	piece.rotation = Vector3(0, randf_range(-0.3, 0.3), tilt)
	add_child(piece)

func _ruin(at: Vector3) -> void:
	for i in range(5):
		var height := randf_range(3.0, 11.0)
		_box(at + Vector3(float(i - 2) * 2.2, height * 0.5, 0), Vector3(2.1, height, 1.0), Color(0.23, 0.2, 0.17).darkened(randf() * 0.4))
	for i in range(12):
		_box(at + Vector3(randf_range(-7, 7), 0.3, randf_range(-4, 4)), Vector3(randf_range(0.5, 2.0), randf_range(0.3, 1.0), randf_range(0.5, 1.6)), Color(0.18, 0.15, 0.12), randf_range(-0.6, 0.6))

func _particles(color: Color, amount: int, life: float, size: float) -> CPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = SMOKE
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.particles_anim_h_frames = 1
	mat.particles_anim_v_frames = 1
	mat.vertex_color_use_as_albedo = true
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	var p := CPUParticles3D.new()
	p.mesh = quad
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.color = color
	p.gravity = Vector3.ZERO
	p.spread = 14.0
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	add_child(p)
	return p

func _fire(at: Vector3) -> void:
	var smoke := _particles(Color(0.08, 0.07, 0.06, 0.75), 45, 7.0, 4.5)
	smoke.position = at + Vector3.UP
	smoke.direction = Vector3(0.25, 1, 0)
	smoke.initial_velocity_min = 1.5
	smoke.initial_velocity_max = 2.8
	var flame := _particles(Color(3.0, 1.1, 0.2, 0.9), 35, 0.9, 1.8)
	flame.position = at
	flame.direction = Vector3.UP
	flame.initial_velocity_min = 1.0
	flame.initial_velocity_max = 2.6
	var light := OmniLight3D.new()
	light.position = at + Vector3.UP * 1.5
	light.light_color = Color(1.0, 0.48, 0.14)
	light.omni_range = 15.0
	add_child(light)
	fires.append(light)

func _process(delta: float) -> void:
	clock += delta
	for i in range(fires.size()):
		fires[i].light_energy = 2.4 + sin(clock * 11.0 + i) * 0.5 + randf() * 0.4
	next_boom -= delta
	if next_boom <= 0.0:
		next_boom = randf_range(5.0, 11.0)
		_distant_boom()

func _distant_boom() -> void:
	var angle := randf() * TAU
	var at := Vector3(cos(angle) * 85.0, 3.0, sin(angle) * 85.0)
	var burst := _particles(Color(2.5, 1.0, 0.3, 0.9), 30, 1.6, 6.0)
	burst.position = at
	burst.preprocess = 0.0
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.spread = 180.0
	burst.initial_velocity_max = 7.0
	var sound := AudioStreamPlayer3D.new()
	sound.stream = BOOM
	sound.position = at
	sound.pitch_scale = 0.55
	sound.unit_size = 30.0
	add_child(sound)
	sound.play()
	get_tree().create_timer(3.0).timeout.connect(burst.queue_free)
	get_tree().create_timer(3.0).timeout.connect(sound.queue_free)
