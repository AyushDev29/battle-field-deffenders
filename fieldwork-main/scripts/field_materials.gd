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

static var cache := {}

static func masonry_material(base: Color, seed_value: int) -> StandardMaterial3D:
	var key := base.to_html() + str(seed_value % 7)
	if cache.has(key): return cache[key]
	var grain := FastNoiseLite.new()
	grain.seed = seed_value
	grain.frequency = 0.18
	var color := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var bumps := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in 128:
		var row := floori(float(y) / 21.0)
		for x in 128:
			var shifted := (x + (row % 2) * 21) % 128
			var mortar := y % 21 < 2 or shifted % 42 < 2
			var tone := grain.get_noise_2d(x, y) * 0.16 + float((row * 7 + floori(float(shifted) / 42.0) * 3) % 5) * 0.025 - 0.05
			var shade := base.darkened(0.35) if mortar else (base.lightened(tone) if tone > 0.0 else base.darkened(-tone))
			color.set_pixel(x, y, shade)
			var height := 0.2 if mortar else 0.75 + grain.get_noise_2d(x * 2.0, y * 2.0) * 0.2
			bumps.set_pixel(x, y, Color(height, height, height))
	bumps.bump_map_to_normal_map(5.0)
	color.generate_mipmaps()
	bumps.generate_mipmaps()
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(color)
	material.normal_enabled = true
	material.normal_texture = ImageTexture.create_from_image(bumps)
	material.roughness = 0.9
	material.uv1_triplanar = true
	material.uv1_scale = Vector3(0.55, 0.55, 0.55)
	cache[key] = material
	return material
