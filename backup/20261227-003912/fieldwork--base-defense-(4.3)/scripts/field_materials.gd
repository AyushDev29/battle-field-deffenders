extends RefCounted

static func camo_texture(seed_value: int, palette: Array) -> Texture2D:
	var broad := FastNoiseLite.new()
	broad.seed = seed_value
	broad.frequency = 0.075
	broad.fractal_octaves = 3
	var grain := FastNoiseLite.new()
	grain.seed = seed_value + 91
	grain.frequency = 0.34
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var value := (broad.get_noise_2d(x, y) + grain.get_noise_2d(x, y) * 0.2 + 1.2) / 2.4
			var index := clampi(floori(value * float(palette.size())), 0, palette.size() - 1)
			var color: Color = palette[index]
			var fleck := grain.get_noise_2d(x * 2.0, y * 2.0) * 0.045
			image.set_pixel(x, y, Color(clampf(color.r + fleck, 0, 1), clampf(color.g + fleck, 0, 1), clampf(color.b + fleck, 0, 1), 1.0))
	return ImageTexture.create_from_image(image)

static func textured_material(base: Color, seed_value: int, palette: Array, roughness := 0.88) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = base
	material.albedo_texture = camo_texture(seed_value, palette)
	material.roughness = roughness
	material.uv1_scale = Vector3(2.5, 2.5, 2.5)
	return material
