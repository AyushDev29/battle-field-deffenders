extends Node3D
# Looks only: ground, sky light and scenery. No collision shapes are created here,
# so building, movement and shooting behave exactly as before.

const V = preload("res://scripts/visuals.gd")
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 2026
	_make_ground()
	_make_grass()
	_make_craters()
	_make_scenery()
	_merge_static_meshes()
	_make_tents()

func _noise(seed_value: int, frequency: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = 4
	return noise

func _ground_texture(with_roads: bool) -> ImageTexture:
	var pixels := 512
	var broad := _noise(11, 0.011)
	var fine := _noise(12, 0.12)
	var image := Image.create(pixels, pixels, false, Image.FORMAT_RGB8)
	for y in pixels:
		for x in pixels:
			var grass := Color("374d22").lerp(Color("536030"), clampf(fine.get_noise_2d(x, y) * 1.4 + 0.5, 0, 1))
			var dirt := Color("6b5136").lerp(Color("463523"), clampf(fine.get_noise_2d(y, x) * 1.4 + 0.5, 0, 1))
			var color := grass.lerp(dirt, smoothstep(0.02, 0.26, broad.get_noise_2d(x, y)))
			if with_roads:
				# Two dirt tracks crossing at the headquarters, with wheel ruts.
				var wobble := broad.get_noise_2d(x * 3.0, y * 3.0) * 7.0
				var off := minf(absf(x - pixels * 0.5 + wobble), absf(y - pixels * 0.5 + wobble))
				var road := 1.0 - smoothstep(9.0, 17.0, off)
				color = color.lerp(dirt.lightened(0.08), road * 0.9)
				if off > 4.0 and off < 7.0: color = color.darkened(0.18)
			image.set_pixel(x, y, color)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

func _plane(side: float, height: float, texture: Texture2D, repeat: float) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(side, side)
	var material := V.paint(Color.WHITE, 1.0)
	material.albedo_texture = texture
	material.uv1_scale = Vector3(repeat, repeat, 1)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position.y = height
	add_child(node)

func _make_ground() -> void:
	_plane(100.0, 0.004, _ground_texture(true), 1.0)
	_plane(520.0, -0.05, _ground_texture(false), 5.0)

func _scatter(mesh: Mesh, material: Material, count: int, inner: float, outer: float, low: float, high: float, lift: float) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = count
	for i in count:
		var angle := rng.randf() * TAU
		var radius := sqrt(rng.randf_range(inner * inner, outer * outer))
		var scale_value := rng.randf_range(low, high)
		var instance_basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale_value)
		multi.set_instance_transform(i, Transform3D(instance_basis, Vector3(cos(angle) * radius, lift * scale_value, sin(angle) * radius)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _make_grass() -> void:
	var blade := CylinderMesh.new()
	blade.bottom_radius = 0.05
	blade.top_radius = 0.0
	blade.height = 0.26
	blade.radial_segments = 4
	blade.rings = 1
	_scatter(blade, V.paint(Color("4d6526"), 1.0), 2600, 6.0, 75.0, 0.6, 1.4, 0.16)
	_scatter(blade, V.paint(Color("8a7b3a"), 1.0), 900, 8.0, 75.0, 0.5, 1.2, 0.16)
	var pebble := SphereMesh.new()
	pebble.radius = 0.13
	pebble.height = 0.16
	pebble.radial_segments = 6
	pebble.rings = 3
	_scatter(pebble, V.paint(Color("8d857a"), 1.0), 700, 5.0, 70.0, 0.5, 1.7, 0.04)

func _make_craters() -> void:
	var scorched := V.paint(Color("2b221a"), 1.0)
	var rim := V.paint(Color("77593a"), 1.0)
	for i in 16:
		var angle := rng.randf() * TAU
		var radius := rng.randf_range(20.0, 46.0)
		var at := Vector3(cos(angle) * radius, 0.015, sin(angle) * radius)
		var width := rng.randf_range(0.8, 2.0)
		V.cylinder(self, at, width, 0.012, scorched)
		for j in 12:
			var around := TAU * j / 12.0 + rng.randf() * 0.3
			V.ball(self, at + Vector3(cos(around), 0, sin(around)) * width * 1.05, rng.randf_range(0.12, 0.28), rim).scale.y = 0.4

func _spot(inner: float, outer: float) -> Node3D:
	var angle := rng.randf() * TAU
	var radius := rng.randf_range(inner, outer)
	var node := Node3D.new()
	node.position = Vector3(cos(angle) * radius, 0, sin(angle) * radius)
	node.rotation.y = rng.randf() * TAU
	add_child(node)
	return node

func _make_scenery() -> void:
	var trunk := V.paint(Color("5b3d24"))
	var leaves := [V.paint(Color("2f5d2a")), V.paint(Color("467a2e")), V.paint(Color("8a8f2f")), V.paint(Color("b0662a"))]
	var rock := V.paint(Color("837b70"))
	var brick := V.paint(Color("a0503a"))
	var plaster := V.paint(Color("c9bb9a"))
	var rust := V.paint(Color("7a3f22"), 0.6, 0.4)
	var burnt := V.paint(Color("25221f"), 0.8, 0.3)
	var crate := V.paint(Color("a8763e"))
	var barrels := [V.paint(Color("b3372b"), 0.5, 0.3), V.paint(Color("2f6d8a"), 0.5, 0.3), V.paint(Color("4a6b2f"), 0.5, 0.3)]
	for i in 170:
		var tree := _spot(53.0, 110.0)
		var leaf: Material = leaves[rng.randi() % leaves.size()]
		tree.scale = Vector3.ONE * rng.randf_range(0.8, 1.6)
		V.cylinder(tree, Vector3(0, 1.0, 0), 0.24, 2.0, trunk, 0.16)
		if i % 3 == 0:
			for part in [Vector3(0, 2.6, 0), Vector3(0.7, 2.2, 0.2), Vector3(-0.6, 2.3, -0.3), Vector3(0, 3.3, 0)]:
				V.ball(tree, part, 0.95, leaf)
		else:
			for tier in 3:
				V.cylinder(tree, Vector3(0, 2.0 + tier * 0.9, 0), 1.4 - tier * 0.3, 1.4, leaf, 0.0)
	for i in 55:
		var boulder := V.ball(_spot(50.0, 90.0), Vector3(0, 0.3, 0), rng.randf_range(0.5, 1.6), rock)
		boulder.scale = Vector3(1.3, rng.randf_range(0.45, 0.8), 1.0)
	for i in 11:
		var ruin := _spot(56.0, 74.0)
		var wall: Material = brick if i % 2 == 0 else plaster
		for piece in 6:
			var height := rng.randf_range(0.8, 3.8)
			V.box(ruin, Vector3(piece * 1.1 - 2.8, height * 0.5, 0), Vector3(1.1, height, 0.45), wall)
		for chunk in 14:
			V.box(ruin, Vector3(rng.randf_range(-3.5, 3.5), 0.15, rng.randf_range(0.4, 2.5)), Vector3(0.5, 0.3, 0.35), wall).rotation.y = rng.randf() * TAU
	for i in 7:
		var wreck := _spot(50.0, 62.0)
		V.box(wreck, Vector3(0, 0.75, 0), Vector3(1.9, 0.8, 3.6), rust if i % 2 == 0 else burnt)
		V.box(wreck, Vector3(0, 1.4, 0.3), Vector3(1.6, 0.65, 1.5), burnt)
		for x in [-1.0, 1.0]:
			for z in [-1.2, 1.2]:
				V.cylinder(wreck, Vector3(x, 0.42, z), 0.42, 0.3, burnt).rotation.z = PI * 0.5
		if i < 3: _smoke(wreck.position + Vector3.UP * 1.6)
	for i in 26:
		var stack := _spot(49.5, 56.0)
		if i % 2 == 0:
			for j in 3:
				V.box(stack, Vector3((j % 2) * 1.05, 0.5 + (1.0 if j == 2 else 0.0), 0), Vector3.ONE, crate)
		else:
			for j in 3:
				V.cylinder(stack, Vector3(j * 0.85, 0.6, 0), 0.38, 1.2, barrels[(i + j) % 3])
	var hill := V.paint(Color("34442f"), 1.0)
	for i in 30:
		var angle := TAU * i / 30.0
		var mound := V.ball(self, Vector3(cos(angle) * 190.0, -4.0, sin(angle) * 190.0), rng.randf_range(24.0, 42.0), hill)
		mound.scale.y = rng.randf_range(0.35, 0.65)

func _merge_static_meshes() -> void:
	# Join scenery that shares a colour into one mesh, so it draws quickly.
	var tools := {}
	var pieces := find_children("*", "MeshInstance3D", true, false)
	for node in pieces:
		var piece := node as MeshInstance3D
		var material := piece.material_override as StandardMaterial3D
		if material == null or material.albedo_texture != null: continue
		var place := piece.transform
		var parent := piece.get_parent() as Node3D
		while parent != self:
			place = parent.transform * place
			parent = parent.get_parent() as Node3D
		if not tools.has(material):
			tools[material] = SurfaceTool.new()
		(tools[material] as SurfaceTool).append_from(piece.mesh, 0, place)
		piece.free()
	for material in tools:
		var merged := MeshInstance3D.new()
		merged.mesh = (tools[material] as SurfaceTool).commit()
		merged.material_override = material
		add_child(merged)

func _smoke(at: Vector3) -> void:
	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 1.0
	puff.radial_segments = 8
	puff.rings = 4
	var material := V.paint(Color(0.16, 0.15, 0.14, 0.2))
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = material
	var fade := Curve.new()
	fade.add_point(Vector2(0, 0.5))
	fade.add_point(Vector2(1, 2.6))
	var smoke := CPUParticles3D.new()
	smoke.mesh = puff
	smoke.amount = 60
	smoke.lifetime = 6.0
	smoke.preprocess = 6.0
	smoke.direction = Vector3.UP
	smoke.spread = 9.0
	smoke.initial_velocity_min = 0.9
	smoke.initial_velocity_max = 1.6
	smoke.gravity = Vector3(0.35, 0.15, 0)
	smoke.scale_amount_curve = fade
	smoke.position = at
	add_child(smoke)

func _make_tents() -> void:
	var tents: PackedScene = load("res://assets/kenney/models/decoration-tents.glb")
	for i in 6:
		var camp := tents.instantiate() as Node3D
		var angle := TAU * i / 6.0 + 0.4
		camp.position = Vector3(cos(angle) * 58.0, 0.02, sin(angle) * 58.0)
		camp.rotation.y = -angle
		camp.scale = Vector3.ONE * 0.8
		add_child(camp)
