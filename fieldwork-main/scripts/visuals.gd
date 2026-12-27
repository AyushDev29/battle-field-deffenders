extends RefCounted
# Looks only: character colours and gear, animation, vehicle and building detail.
# Nothing here changes health, damage, speed or collision.

const HeadScale = preload("res://scripts/head_scale.gd")
const LOOPING := ["Idle", "Walk", "Run_Gun", "Run_Shoot", "Idle_Shoot"]

const PALETTES := {
	"soldier": {"uniform": Color("4a6b2f"), "vest": Color("8a7a4a"), "pants": Color("3d4a2a"), "team": Color("2f8cff")},
	"commander": {"uniform": Color("35577a"), "vest": Color("5b4a33"), "pants": Color("26384a"), "team": Color("ffc933")},
	"raider": {"uniform": Color("8e2f24"), "vest": Color("3a332c"), "pants": Color("5a4632"), "team": Color("ff3b30")},
	"runner": {"uniform": Color("d9701f"), "vest": Color("4b3a2a"), "pants": Color("6b5230"), "team": Color("ffd23f")},
	"heavy": {"uniform": Color("4b2a5e"), "vest": Color("2c2c34"), "pants": Color("33263f"), "team": Color("c65bff")},
	"sniper": {"uniform": Color("6e6a2c"), "vest": Color("4a4422"), "pants": Color("4d4a24"), "team": Color("ff5a3c")},
}

static func paint(color: Color, roughness := 0.85, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material

static func box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _piece(parent, mesh, at, material)

static func cylinder(parent: Node3D, at: Vector3, radius: float, height: float, material: Material, top := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0.0 else top
	mesh.height = height
	mesh.radial_segments = 14
	mesh.rings = 1
	return _piece(parent, mesh, at, material)

static func ball(parent: Node3D, at: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return _piece(parent, mesh, at, material)

static func _piece(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node

# ---------------- characters ----------------

static func dress_character(model: Node3D, kind: String, weapon: String) -> void:
	var colors: Dictionary = PALETTES[kind]
	var by_name := {
		"Enemy_Red": paint(colors["uniform"]),
		"Skin": paint(Color("c9895f"), 0.7),
		"Grey": paint(colors["vest"]),
		"DarkGrey": paint(colors["pants"]),
		"Black": paint(Color("1d1a17"), 0.6),
	}
	for node in model.find_children("Character*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		for i in mesh_node.mesh.get_surface_count():
			var source := mesh_node.mesh.surface_get_material(i)
			if source and by_name.has(source.resource_name):
				mesh_node.set_surface_override_material(i, by_name[source.resource_name])
	var held := model.find_child(weapon, true, false) as Node3D
	if held: held.visible = true

	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty(): return
	var skeleton := found[0] as Skeleton3D
	skeleton.add_child(HeadScale.new())
	var vest := paint((colors["vest"] as Color).darkened(0.15))
	var pouch := paint((colors["vest"] as Color).lightened(0.12))
	var team := paint(colors["team"], 0.5)
	var dark := paint(Color("26241f"))

	var torso := _attach(model, skeleton, "Torso")
	box(torso, Vector3(0, 1.13, 0.05), Vector3(0.44, 0.36, 0.36), vest)
	for x in [-0.14, 0.0, 0.14]:
		box(torso, Vector3(x, 1.03, 0.26), Vector3(0.11, 0.15, 0.08), pouch)
	box(torso, Vector3(0, 1.08, -0.24), Vector3(0.36, 0.42, 0.2), paint((colors["pants"] as Color).darkened(0.1)))
	cylinder(torso, Vector3(0, 1.34, -0.24), 0.08, 0.42, pouch).rotation.z = PI * 0.5
	box(torso, Vector3(0.13, 1.22, 0.24), Vector3(0.1, 0.07, 0.03), team)

	var hips := _attach(model, skeleton, "Hips")
	box(hips, Vector3(0, 0.82, 0.02), Vector3(0.43, 0.09, 0.33), dark)
	box(hips, Vector3(0.22, 0.75, 0.04), Vector3(0.09, 0.17, 0.14), pouch)

	for side in ["L", "R"]:
		var x := 0.19 if side == "L" else -0.19
		var knee := _attach(model, skeleton, "LowerLeg." + side)
		box(knee, Vector3(x, 0.47, 0.23), Vector3(0.14, 0.14, 0.07), dark)
		var shoulder := _attach(model, skeleton, "UpperArm." + side)
		box(shoulder, Vector3(x * 1.35, 1.28, 0.06), Vector3(0.17, 0.11, 0.2), team)

static func _attach(model: Node3D, skeleton: Skeleton3D, bone: String) -> Node3D:
	var attachment := BoneAttachment3D.new()
	attachment.bone_name = bone
	skeleton.add_child(attachment)
	# Gear is placed in model space; this offset makes it follow the bone from there.
	var to_model := Transform3D.IDENTITY
	var node: Node = skeleton
	while node != model:
		to_model = (node as Node3D).transform * to_model
		node = node.get_parent()
	var anchor := Node3D.new()
	anchor.transform = (to_model * skeleton.get_bone_global_rest(skeleton.find_bone(bone))).affine_inverse()
	attachment.add_child(anchor)
	return anchor

static func play(animator: AnimationPlayer, requested: String, ground_speed: float) -> void:
	if not is_instance_valid(animator) or not animator.has_animation(requested): return
	var animation := animator.get_animation(requested)
	animation.loop_mode = Animation.LOOP_LINEAR if requested in LOOPING else Animation.LOOP_NONE
	# Match leg speed to travel speed so feet do not slide.
	var rate := 1.0
	if requested == "Walk": rate = clampf(ground_speed / 1.5, 0.6, 1.8)
	elif requested.begins_with("Run"): rate = clampf(ground_speed / 3.2, 0.7, 1.6)
	animator.speed_scale = rate
	if animator.assigned_animation != requested:
		animator.play(requested, 0.18)

static func spawn_fallen(world: Node3D, model: Node3D) -> void:
	# The fighter is removed at once as before; only its body stays to play the fall.
	if not is_instance_valid(model): return
	model.reparent(world)
	model.visible = true
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_overlay = null
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		play(players[0] as AnimationPlayer, "Death", 0.0)
	world.get_tree().create_timer(4.0).timeout.connect(model.queue_free)

# ---------------- vehicles ----------------

static func detail_tank(tank: Node3D, turret: Node3D) -> Array[Node3D]:
	var steel := paint(Color("2b2d28"), 0.5, 0.5)
	var sand := paint(Color("b59a5b"))
	var brown := paint(Color("5e4630"))
	var red := paint(Color("c2261d"), 0.6)
	var lamp := paint(Color("ffe9a8"), 0.3)
	var wheels: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		for z in [-1.7, -0.85, 0.0, 0.85, 1.7]:
			var wheel := Node3D.new()
			wheel.position = Vector3(side * 1.66, 0.42, z)
			tank.add_child(wheel)
			cylinder(wheel, Vector3.ZERO, 0.34, 0.12, steel).rotation.z = PI * 0.5
			box(wheel, Vector3(side * 0.08, 0, 0), Vector3(0.04, 0.5, 0.09), sand)
			box(wheel, Vector3(side * 0.08, 0, 0), Vector3(0.04, 0.09, 0.5), sand)
			wheels.append(wheel)
		for i in range(18):
			box(tank, Vector3(side * 1.42, 0.98, -2.05 + i * 0.242), Vector3(0.56, 0.08, 0.16), steel)
		box(tank, Vector3(side * 0.8, 1.2, -1.94), Vector3(0.22, 0.18, 0.08), lamp)
		cylinder(tank, Vector3(side * 0.65, 1.35, 2.0), 0.13, 0.5, steel).rotation.x = PI * 0.5
	for patch in [[Vector3(-0.7, 1.43, -1.0), Vector3(0.8, 0.04, 0.9), sand], [Vector3(0.75, 1.43, 0.9), Vector3(0.7, 0.04, 1.2), brown], [Vector3(1.27, 0.95, -0.6), Vector3(0.03, 0.5, 1.1), sand], [Vector3(-1.27, 0.9, 0.7), Vector3(0.03, 0.55, 1.0), brown]]:
		box(tank, patch[0], patch[1], patch[2])
	for side in [-0.8, 0.8]:
		box(turret, Vector3(side, 0.16, 0.1), Vector3(0.04, 0.3, 0.3), red)
	cylinder(turret, Vector3(0.45, 0.5, 0.35), 0.3, 0.18, sand)
	cylinder(turret, Vector3(-0.6, 1.1, 0.7), 0.015, 1.5, steel)
	cylinder(turret, Vector3(0, 0.18, -1.7), 0.17, 0.35, steel).rotation.x = PI * 0.5
	return wheels

static func detail_helicopter(heli: Node3D, rotor: Node3D) -> void:
	var steel := paint(Color("23262a"), 0.45, 0.6)
	var hull := paint(Color("5b6b3a"), 0.7)
	var sand := paint(Color("b59a5b"))
	var red := paint(Color("c2261d"), 0.6)
	var yellow := paint(Color("f2c230"), 0.5)
	for side in [-1.0, 1.0]:
		cylinder(heli, Vector3(side * 0.75, -1.0, -0.1), 0.07, 2.9, steel).rotation.x = PI * 0.5
		for z in [-0.8, 0.7]:
			box(heli, Vector3(side * 0.65, -0.74, z), Vector3(0.09, 0.55, 0.09), steel).rotation.z = side * 0.4
		cylinder(heli, Vector3(side * 1.25, -0.3, -0.1), 0.2, 1.1, hull).rotation.x = PI * 0.5
		cylinder(heli, Vector3(side * 1.25, -0.3, -0.72), 0.2, 0.16, red, 0.04).rotation.x = -PI * 0.5
		box(heli, Vector3(side * 0.79, 0.15, 0.4), Vector3(0.03, 0.16, 1.2), sand)
	ball(heli, Vector3(0, -0.05, -1.72), 0.45, paint(Color("69c4e8"), 0.1, 0.4))
	box(heli, Vector3(0, 0.66, 0.3), Vector3(0.9, 0.3, 1.3), hull)
	box(heli, Vector3(0, 0.75, 3.5), Vector3(0.12, 1.0, 0.55), hull)
	box(heli, Vector3(0, 1.22, 3.55), Vector3(0.14, 0.2, 0.5), red)
	cylinder(heli, Vector3(0, -0.55, -1.75), 0.06, 0.9, steel).rotation.x = PI * 0.5
	for x in [-3.95, 3.95]:
		box(rotor, Vector3(x, 0.38, 0), Vector3(0.35, 0.13, 0.25), yellow)
		box(rotor, Vector3(0, 0.38, x), Vector3(0.25, 0.13, 0.35), yellow)

# ---------------- buildings ----------------

static func detail_building(root: Node3D, id: String, size: Vector2) -> void:
	var steel := paint(Color("2a2d30"), 0.45, 0.6)
	var wood := paint(Color("7a5230"))
	var glass := paint(Color("7fd0ff"), 0.15, 0.3)
	var red := paint(Color("c2261d"), 0.6)
	var yellow := paint(Color("f2c230"), 0.6)
	var sand := paint(Color("c2a46a"))
	var front := size.y * 0.5 + 0.05
	match id:
		"hq":
			for x in [-1.75, -1.0, 1.0, 1.75]:
				for z in [front, -front]:
					box(root, Vector3(x, 2.35, z), Vector3(0.52, 0.5, 0.06), wood)
					box(root, Vector3(x, 2.35, z * 1.008), Vector3(0.4, 0.38, 0.06), glass)
			box(root, Vector3(0, 1.92, front + 0.2), Vector3(1.7, 0.12, 0.6), red)
			for side in [-1.0, 1.0]:
				for i in range(3):
					ball(root, Vector3(side * (1.0 + i * 0.55), 0.2, front + 0.22), 0.3, sand).scale = Vector3(1.0, 0.68, 0.75)
			cylinder(root, Vector3(2.1, 5.0, -1.6), 0.05, 2.6, steel)
			var flag := box(root, Vector3(2.62, 5.95, -1.6), Vector3(1.0, 0.6, 0.04), paint(Color("2f8cff"), 0.8))
			var wave := flag.create_tween().set_loops()
			wave.tween_property(flag, "rotation:y", 0.22, 0.7).set_trans(Tween.TRANS_SINE)
			wave.tween_property(flag, "rotation:y", -0.22, 0.7).set_trans(Tween.TRANS_SINE)
		"wall":
			for i in range(6):
				box(root, Vector3(-2.15 + i * 0.86, 0.18, -0.43), Vector3(0.43, 0.3, 0.06), yellow if i % 2 == 0 else steel)
			for x in [-2.52, 0.0, 2.52]:
				box(root, Vector3(x, 1.2, -0.43), Vector3(0.18, 2.4, 0.1), paint(Color("6d6f6b")))
		"generator":
			for x in [-0.55, 0.55]:
				cylinder(root, Vector3(x, 0.75, front + 0.0), 0.28, 1.4, red)
				cylinder(root, Vector3(x, 1.2, front + 0.0), 0.3, 0.08, steel)
			box(root, Vector3(0, 1.95, front), Vector3(1.0, 0.55, 0.05), yellow)
			ball(root, Vector3(0.9, 2.8, 0.9), 0.14, paint(Color("5dff6a"), 0.3))
		"turret":
			box(root, Vector3(0, 1.3, front), Vector3(1.3, 0.8, 0.08), steel)
			for x in [-0.45, -0.15, 0.15, 0.45]:
				box(root, Vector3(x, 1.3, front + 0.05), Vector3(0.14, 0.6, 0.03), yellow)
			box(root, Vector3(0.85, 2.85, 0.5), Vector3(0.5, 0.35, 0.45), paint(Color("4a6b2f")))
		"sniper":
			for i in range(8):
				box(root, Vector3(-size.x * 0.39, 0.3 + i * 0.32, size.y * 0.55 + 0.08), Vector3(0.6, 0.07, 0.07), wood)
			for x in [-1.2, 1.2]:
				for z in [-1.2, 1.2]:
					box(root, Vector3(x, 2.45, z), Vector3(0.16, 0.8, 0.16), wood)
			box(root, Vector3(0, 2.35, 1.3), Vector3(2.5, 0.35, 0.14), sand)
			box(root, Vector3(1.3, 2.35, 0), Vector3(0.14, 0.35, 2.5), sand)
		"gate":
			var door := root.get_node_or_null("GateClosedVisual") as MeshInstance3D
			if door:
				for x in [-0.8, -0.4, 0.0, 0.4, 0.8]:
					box(door, Vector3(x, 0, size.y * 0.42), Vector3(0.18, 1.45, 0.04), yellow)
			for side in [-1.0, 1.0]:
				ball(root, Vector3(side * size.x * 0.38, 2.68, 0), 0.13, red)

# ---------------- first-person weapon ----------------

static func view_gun(holder: Node3D, keep: Node, model: Node3D, weapon: String, size: float, at: Vector3, sleeve: Color) -> void:
	# Swaps the box-built gun for the detailed one from the character file, with hands.
	var source := model.find_child(weapon, true, false) as MeshInstance3D
	if source == null: return
	for child in holder.get_children():
		if child != keep: child.free()
	var gun := MeshInstance3D.new()
	gun.mesh = source.mesh
	gun.scale = Vector3.ONE * size
	gun.rotation.y = PI * 0.5
	gun.position = at
	holder.add_child(gun)
	var cloth := paint(sleeve)
	var glove := paint(Color("3a2d20"))
	var hands := [at + Vector3(0.0, -0.09, 0.1)]
	if weapon == "AK": hands.append(at + Vector3(-0.03, -0.02, -0.14))
	for i in hands.size():
		var hand: Vector3 = hands[i]
		box(holder, hand, Vector3(0.09, 0.09, 0.12), glove)
		var elbow := hand + Vector3(0.24 if i == 0 else -0.55, -0.42, 0.5)
		var arm := cylinder(holder, (hand + elbow) * 0.5, 0.06, hand.distance_to(elbow), cloth, 0.045)
		arm.quaternion = Quaternion(Vector3.UP, hand.direction_to(elbow) * -1.0)
