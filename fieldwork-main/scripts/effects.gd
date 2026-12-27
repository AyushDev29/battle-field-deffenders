extends Node3D
# Sounds, muzzle flashes, sparks, smoke and screen shake.

const SOUNDS := {
	"rifle": ["blaster_repeater", -12.0], "turret": ["blaster", -12.0], "enemy": ["enemy_attack", -14.0],
	"die": ["enemy_destroy", -8.0], "hurt": ["enemy_hurt", -10.0], "swap": ["weapon_change", -8.0],
	"jump": ["jump_a", -10.0], "land": ["land", -8.0], "boom": ["impact", 2.0],
}
const BURST = preload("res://assets/kenney/sprites/burst.png")
const SMOKE = preload("res://assets/kenney/sprites/smoke.png")

var game
var voices: Array[AudioStreamPlayer3D] = []
var next_voice := 0
var flat: AudioStreamPlayer
var shake := 0.0
var step_wait := 0.0
var steps: AudioStreamPlayer
var aim_suppressed := false

func set_aim_suppressed(suppressed: bool) -> void:
	aim_suppressed = suppressed
	if not suppressed: return
	for child in get_children():
		if child is Sprite3D: child.queue_free()

func _ready() -> void:
	for i in 14:
		var voice := AudioStreamPlayer3D.new()
		voice.unit_size = 14.0
		voice.max_distance = 140.0
		add_child(voice)
		voices.append(voice)
	flat = AudioStreamPlayer.new()
	flat.max_polyphony = 4
	add_child(flat)
	steps = AudioStreamPlayer.new()
	steps.stream = load("res://assets/kenney/sounds/walking.ogg")
	steps.volume_db = -14.0
	add_child(steps)

func stream(kind: String) -> AudioStream:
	return load("res://assets/kenney/sounds/%s.ogg" % SOUNDS[kind][0])

func play(kind: String, at := Vector3.INF) -> bool:
	if not SOUNDS.has(kind): return false
	if at == Vector3.INF:
		flat.stream = stream(kind)
		flat.volume_db = SOUNDS[kind][1]
		flat.play()
	else:
		var voice := voices[next_voice]
		next_voice = (next_voice + 1) % voices.size()
		voice.stream = stream(kind)
		voice.volume_db = SOUNDS[kind][1]
		voice.pitch_scale = randf_range(0.92, 1.08)
		voice.global_position = at
		voice.play()
	return true

func _sprite(texture: Texture2D, at: Vector3, size: float, tint: Color) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = texture
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.pixel_size = size / 256.0
	sprite.modulate = tint
	sprite.shaded = false
	sprite.position = at
	add_child(sprite)
	return sprite

func _in_quality_view(at: Vector3, margin := 96.0) -> bool:
	if not is_instance_valid(game):
		return true
	var visible_to_camera: bool = game.call("is_point_in_quality_view", at, margin, 14.0)
	return visible_to_camera

func muzzle(at: Vector3, tint := Color(1.0, 0.85, 0.5)) -> void:
	if aim_suppressed or not _in_quality_view(at): return
	var sprite := _sprite(BURST, at, 0.55, tint)
	sprite.region_enabled = true
	sprite.region_rect = Rect2(randi() % 2 * 256, 0, 256, 256)
	get_tree().create_timer(0.05).timeout.connect(sprite.queue_free)

func puff(at: Vector3, size: float, tint: Color, life: float, rise: float) -> void:
	if aim_suppressed or not _in_quality_view(at): return
	var sprite := _sprite(SMOKE, at, size * 0.4, tint)
	var tween := sprite.create_tween().set_parallel()
	tween.tween_property(sprite, "position", at + Vector3(randf_range(-0.4, 0.4), rise, randf_range(-0.4, 0.4)), life)
	tween.tween_property(sprite, "pixel_size", size / 256.0, life)
	tween.tween_property(sprite, "modulate:a", 0.0, life)
	tween.chain().tween_callback(sprite.queue_free)

func impact(at: Vector3, fleshy: bool) -> void:
	puff(at, 0.7 if fleshy else 1.1, Color(0.75, 0.15, 0.1, 0.8) if fleshy else Color(0.6, 0.5, 0.36, 0.75), 0.4, 0.4)

func explosion(at: Vector3, radius: float, detailed := true) -> void:
	if detailed:
		for i in 9:
			var offset := Vector3(randf_range(-1, 1), randf_range(0, 0.6), randf_range(-1, 1)) * radius * 0.3
			puff(at + offset, radius * randf_range(0.5, 0.8), Color(0.22, 0.2, 0.18, 0.85), randf_range(1.2, 2.2), 3.0)
	play("boom", at)
	var viewer := get_viewport().get_camera_3d()
	if viewer:
		shake = maxf(shake, clampf(1.0 - viewer.global_position.distance_to(at) / 45.0, 0.0, 1.0))

func engine_loop(vehicle: Node3D) -> void:
	var source := AudioStreamPlayer3D.new()
	var loop := (load("res://assets/kenney/sounds/engine.ogg") as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
	loop.loop = true
	source.stream = loop
	source.volume_db = -8.0
	source.pitch_scale = 0.6
	source.unit_size = 9.0
	source.autoplay = true
	vehicle.add_child(source)

func _process(delta: float) -> void:
	shake = maxf(0.0, shake - delta * 2.2)
	var viewer := get_viewport().get_camera_3d()
	if viewer:
		viewer.h_offset = randf_range(-1, 1) * shake * shake * 0.25
		viewer.v_offset = randf_range(-1, 1) * shake * shake * 0.25
	var walker = game.soldier_player
	var walking: bool = game.mode == "raid" and is_instance_valid(walker) and walker.is_player and walker.is_on_floor() and Vector2(walker.velocity.x, walker.velocity.z).length() > 1.0
	if walking and not steps.playing: steps.play()
	elif not walking and steps.playing: steps.stop()
