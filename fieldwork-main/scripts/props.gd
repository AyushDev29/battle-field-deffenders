extends RefCounted

const OLIVE := Color(0.24, 0.3, 0.17)
const DARK := Color(0.08, 0.08, 0.07)
const WOOD := Color(0.32, 0.2, 0.1)
const STEEL := Color(0.45, 0.47, 0.5)
const STONE := Color(0.5, 0.47, 0.42)

static func group(parent: Node3D, at: Vector3, yaw := 0.0) -> Node3D:
	var node := Node3D.new()
	node.position = at
	node.rotation.y = yaw
	parent.add_child(node)
	return node

static func part(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	parent.add_child(node)
	return node

static func wheel(parent: Node3D, at: Vector3, radius: float, color := DARK) -> void:
	var node := part(parent, at, Vector3.ONE, color)
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.4
	node.mesh = mesh
	node.rotation.z = PI * 0.5

static func truck(parent: Node3D, at: Vector3, yaw: float) -> void:
	var g := group(parent, at, yaw)
	part(g, Vector3(0, 1.5, -2.0), Vector3(2.4, 1.8, 1.6), OLIVE)
	part(g, Vector3(0, 1.9, -2.82), Vector3(2.0, 0.6, 0.05), DARK)
	part(g, Vector3(0, 1.8, 0.8), Vector3(2.5, 2.0, 3.8), Color(0.36, 0.34, 0.22))
	for x in [-1.25, 1.25]:
		for z in [-2.0, 0.4, 2.1]:
			wheel(g, Vector3(x, 0.6, z), 0.6)

static func apc(parent: Node3D, at: Vector3, yaw: float) -> void:
	var g := group(parent, at, yaw)
	part(g, Vector3(0, 1.3, 0), Vector3(2.8, 1.3, 5.2), OLIVE)
	part(g, Vector3(0, 2.3, 0.3), Vector3(1.6, 0.7, 1.8), OLIVE.darkened(0.2))
	part(g, Vector3(0, 2.35, -1.5), Vector3(0.18, 0.18, 2.2), DARK)
	for x in [-1.45, 1.45]:
		for z in [-1.9, -0.65, 0.65, 1.9]:
			wheel(g, Vector3(x, 0.55, z), 0.55)

static func watchtower(parent: Node3D, at: Vector3) -> void:
	var g := group(parent, at)
	for x in [-1.3, 1.3]:
		for z in [-1.3, 1.3]:
			part(g, Vector3(x, 3.0, z), Vector3(0.3, 6.0, 0.3), WOOD)
	part(g, Vector3(0, 6.0, 0), Vector3(3.6, 0.3, 3.6), WOOD)
	for side in [-1.7, 1.7]:
		part(g, Vector3(side, 6.7, 0), Vector3(0.2, 1.1, 3.6), WOOD.darkened(0.2))
		part(g, Vector3(0, 6.7, side), Vector3(3.6, 1.1, 0.2), WOOD.darkened(0.2))
	part(g, Vector3(0, 8.6, 0), Vector3(4.2, 0.25, 4.2), OLIVE)

static func bunker(parent: Node3D, at: Vector3, yaw: float) -> void:
	var g := group(parent, at, yaw)
	part(g, Vector3(0, 1.1, 0), Vector3(6.0, 2.2, 4.0), STONE.darkened(0.3))
	part(g, Vector3(0, 2.4, 0), Vector3(6.8, 0.5, 4.8), STONE.darkened(0.45))
	part(g, Vector3(0, 1.5, 2.02), Vector3(3.4, 0.35, 0.05), DARK)

