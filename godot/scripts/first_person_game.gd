extends Control
## Reconstrução nativa da visão em primeira pessoa do jogo original.
## Toda a cena é desenhada no Canvas do Godot usando a mesma projeção em perspectiva
## do original; não existe avatar visível nem câmera atrás de um personagem.

const PatternCatalogScript = preload("res://scripts/pattern_catalog.gd")
const HALF_W := 1.05
const HALF_H := 1.38
const Z_NEAR := 0.25
const Z_FAR := 22.0
const SEGMENT_LENGTH := 1.65
const MAX_LIVES := 4

var catalog
var walls: Array[Dictionary] = []
var current_wall_index := 0
var next_wall_number := 1
var last_wall_z := 6.2

var game_state := "menu"
var difficulty_names := ["very_easy", "easy", "normal", "insane"]
var difficulty_labels := ["MUITO FÁCIL", "FÁCIL", "NORMAL", "INSANO"]
var difficulty_index := 2
var difficulty := "normal"
var speed_multiplier := 1.0
var lives := MAX_LIVES
var hits := 0
var dodged := 0
var best_wall := 0
var very_easy_infinite := false
var muted := false
var vibration_enabled := true
var touch_controls_enabled := true
var gyro_enabled := false

var elapsed_time := 0.0
var beat_step := 0
var world_scroll := 0.0
var current_speed := 2.35
var beat_accum := 0.0
var banner_timer := 2.6
var active_banner_phase: Dictionary = {}
var camera_x := 0.0
var camera_y := 0.0
var camera_tilt := 0.0
var current_action := "center"
var held_inputs := {"left": false, "right": false, "duck": false, "jump": false}
var pose_locked_for_wall := -1
var pose_release_timer := 0.0
var is_jumping := false
var jump_height := 0.0
var jump_velocity := 0.0
var landing_bump := 0.0
var shake_time := 0.0
var shake_magnitude := 0.0
var flash_color := Color("#ff2222")
var flash_alpha := 0.0
var impact_particles: Array[Dictionary] = []
var sparks: Array[Dictionary] = []
var confetti: Array[Dictionary] = []
var swipe_start := Vector2.ZERO
var swipe_active := false
var settings_file := ConfigFile.new()

const AUDIO_SAMPLE_RATE := 22050
const AUDIO_CHANNEL_COUNT := 8
var audio_players: Array[AudioStreamPlayer] = []
var next_audio_channel := 0

var top_stats: PanelContainer
var phase_label: Label
var wall_label: Label
var best_label: Label
var lives_label: Label
var pause_button: Button
var touch_bar: VBoxContainer
var menu_panel: PanelContainer
var pause_panel: PanelContainer
var result_panel: PanelContainer
var difficulty_button: Button
var continue_button: Button
var settings_box: VBoxContainer
var result_title: Label
var result_stats: Label

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catalog = PatternCatalogScript.new()
	_load_settings()
	_build_ui()
	_setup_audio()
	_init_sparks()
	_generate_walls()
	_show_menu()
	set_process(true)
	queue_redraw()


func _setup_audio() -> void:
	audio_players.clear()
	for channel_index in range(AUDIO_CHANNEL_COUNT):
		var player := AudioStreamPlayer.new()
		player.name = "AudioChannel%d" % channel_index
		player.bus = "Master"
		add_child(player)
		audio_players.append(player)

func _make_tone_stream(frequency: float, duration: float, waveform: String = "triangle", volume: float = 0.3, slide_to: float = -1.0, delay: float = 0.0) -> AudioStreamWAV:
	var tone_duration := maxf(0.03, duration)
	var delay_samples := maxi(0, int(round(maxf(0.0, delay) * AUDIO_SAMPLE_RATE)))
	var tone_samples := maxi(1, int(ceil(tone_duration * AUDIO_SAMPLE_RATE)))
	var sample_count := delay_samples + tone_samples
	var pcm := PackedByteArray()
	pcm.resize(sample_count * 2)
	var phase := 0.0
	var base_frequency := maxf(30.0, frequency)
	var target_frequency := maxf(30.0, slide_to) if slide_to > 0.0 else base_frequency

	for sample_index in range(sample_count):
		var sample_value := 0.0
		if sample_index >= delay_samples:
			var local_index := sample_index - delay_samples
			var progress := float(local_index) / float(maxi(1, tone_samples - 1))
			var current_frequency := base_frequency
			if slide_to > 0.0:
				current_frequency = base_frequency * pow(target_frequency / base_frequency, progress)
			phase += TAU * current_frequency / float(AUDIO_SAMPLE_RATE)
			var wave := 0.0
			match waveform:
				"sine":
					wave = sin(phase)
				"square":
					wave = 1.0 if sin(phase) >= 0.0 else -1.0
				"sawtooth":
					wave = 2.0 * (phase / TAU - floor(phase / TAU)) - 1.0
				_:
					wave = (2.0 / PI) * asin(sin(phase))
			var attack := minf(1.0, progress * 70.0)
			var release := pow(0.0001, progress)
			sample_value = wave * clampf(volume, 0.0, 0.9) * attack * release
		pcm.encode_s16(sample_index * 2, int(round(clampf(sample_value, -0.95, 0.95) * 32767.0)))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = AUDIO_SAMPLE_RATE
	stream.stereo = false
	stream.data = pcm
	return stream

func _play_audio_stream(stream: AudioStream) -> void:
	if muted or audio_players.is_empty() or stream == null:
		return
	var chosen_index := -1
	for offset in range(audio_players.size()):
		var candidate_index := (next_audio_channel + offset) % audio_players.size()
		if not audio_players[candidate_index].playing:
			chosen_index = candidate_index
			break
	if chosen_index == -1:
		chosen_index = next_audio_channel
	next_audio_channel = (chosen_index + 1) % audio_players.size()
	var player := audio_players[chosen_index]
	player.stream = stream
	player.play()

func _play_tone(frequency: float, duration: float, waveform: String = "triangle", volume: float = 0.3, slide_to: float = -1.0, delay: float = 0.0) -> void:
	if muted:
		return
	_play_audio_stream(_make_tone_stream(frequency, duration, waveform, volume, slide_to, delay))

func _play_noise_burst(duration: float = 0.05, volume: float = 0.14) -> void:
	if muted:
		return
	var sample_count := maxi(1, int(ceil(AUDIO_SAMPLE_RATE * maxf(0.02, duration))))
	var pcm := PackedByteArray()
	pcm.resize(sample_count * 2)
	var previous_noise := 0.0
	for i in range(sample_count):
		var white_noise := randf_range(-1.0, 1.0)
		var high_pass_noise := white_noise - previous_noise * 0.82
		previous_noise = white_noise
		var progress := float(i) / float(maxi(1, sample_count - 1))
		var envelope := pow(1.0 - progress, 2.2) * minf(1.0, progress * 65.0)
		var value := high_pass_noise * clampf(volume, 0.0, 0.8) * envelope * 0.72
		pcm.encode_s16(i * 2, int(round(clampf(value, -0.95, 0.95) * 32767.0)))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = AUDIO_SAMPLE_RATE
	stream.stereo = false
	stream.data = pcm
	_play_audio_stream(stream)

func _play_dodge_sfx() -> void:
	_play_tone(320.0, 0.11, "triangle", 0.34, 680.0)
	_play_tone(180.0, 0.08, "sine", 0.22, 340.0)

func _play_pass_sfx() -> void:
	_play_tone(587.33, 0.09, "triangle", 0.28, 880.0)
	_play_tone(880.0, 0.08, "sine", 0.20, 1174.0)

func _play_hit_sfx() -> void:
	_play_tone(170.0, 0.28, "sawtooth", 0.56, 42.0)
	_play_tone(110.0, 0.24, "square", 0.40, 36.0)
	_play_noise_burst(0.16, 0.32)

func _play_phase_sfx() -> void:
	_play_tone(523.25, 0.13, "square", 0.30, -1.0, 0.0)
	_play_tone(659.25, 0.13, "square", 0.30, -1.0, 0.09)
	_play_tone(783.99, 0.22, "triangle", 0.36, -1.0, 0.18)

func _play_victory_sfx() -> void:
	var notes := [523.25, 659.25, 783.99, 1046.5]
	for i in range(notes.size()):
		_play_tone(float(notes[i]), 0.26, "triangle", 0.38, -1.0, float(i) * 0.11)

func _play_beat(phase: Dictionary) -> void:
	if muted or game_state != "playing":
		return
	var bass_sequences := [
		[146.8, 146.8, 174.6, 130.8],
		[164.8, 196.0, 220.0, 146.8],
		[196.0, 220.0, 246.9, 174.6],
		[220.0, 246.9, 261.6, 196.0]
	]
	var phase_index := clampi(int(phase.get("id", 1)) - 1, 0, bass_sequences.size() - 1)
	var sequence: Array = bass_sequences[phase_index]
	var frequency := float(sequence[beat_step % sequence.size()])
	if beat_step % 2 == 0:
		_play_tone(145.0, 0.11, "sine", 0.38, 48.0)
	else:
		_play_noise_burst(0.045, 0.12)
	_play_tone(frequency, 0.13, "sawtooth", 0.20)
	beat_step += 1

func _get_view_size() -> Vector2:
	return get_viewport_rect().size

func _get_projection() -> Dictionary:
	var view := _get_view_size()
	return {
		"cx": view.x * 0.5,
		"cy": view.y * 0.455,
		"f": minf(view.x * 0.92, view.y * 0.62),
		"half_w": HALF_W,
		"half_h": HALF_H
	}

func _project(x: float, y: float, z: float, projection: Dictionary) -> Vector2:
	var safe_z := maxf(0.18, z)
	var scale := float(projection.f) / safe_z
	return Vector2(
		float(projection.cx) + (x - camera_x) * scale,
		float(projection.cy) + (y - camera_y) * scale
	)

func _quad(points: Array, color: Color) -> void:
	var polygon := PackedVector2Array()
	for point in points:
		polygon.append(point)
	draw_colored_polygon(polygon, color)

func _shade(base: Color, factor: float) -> Color:
	return Color(
		clampf(base.r * factor, 0.0, 1.0),
		clampf(base.g * factor, 0.0, 1.0),
		clampf(base.b * factor, 0.0, 1.0),
		base.a
	)

func _phase_color(phase: Dictionary, key: String, fallback: String = "#ff9d2e") -> Color:
	return Color.from_string(str(phase.get(key, fallback)), Color(fallback))

func _draw() -> void:
	var view := _get_view_size()
	if view.x <= 0.0 or view.y <= 0.0:
		return
	var projection := _get_projection()
	var current_phase := _get_current_phase()
	_draw_corridor(projection, current_phase)
	if game_state == "playing" or game_state == "paused":
		var first := maxi(0, current_wall_index - 1)
		var last := mini(walls.size() - 1, current_wall_index + 6)
		for index in range(last, first - 1, -1):
			_draw_wall(walls[index], index == current_wall_index, projection)
	elif game_state == "menu":
		var demo_right := {"num": 2, "phase": catalog.get_phase_for_wall(1), "hole": "right", "kind": "totem", "z": 10.2, "slides": false, "slide_x": 0.0, "alpha": 0.9}
		var demo_left := {"num": 1, "phase": catalog.get_phase_for_wall(1), "hole": "left", "kind": "totem", "z": 5.5, "slides": false, "slide_x": 0.0, "alpha": 1.0}
		_draw_wall(demo_right, false, projection)
		_draw_wall(demo_left, true, projection)
	if game_state == "playing":
		_draw_speed_lines(current_phase)
	_draw_particles()
	_draw_flash()
	_draw_hud(current_phase)
	if game_state == "victory":
		_draw_confetti()

func _get_current_phase() -> Dictionary:
	if game_state == "victory":
		return catalog.get_phase_for_wall(50)
	if walls.size() > current_wall_index:
		return walls[current_wall_index].get("phase", catalog.get_phase_for_wall(1))
	return catalog.get_phase_for_wall(1)

func _draw_corridor(projection: Dictionary, active_phase: Dictionary) -> void:
	var view := _get_view_size()
	draw_rect(Rect2(Vector2.ZERO, view), Color("#0d0807"))
	var bg := Color("#120b10")
	draw_rect(Rect2(0, 0, view.x, view.y), bg)

	var far_tl := _project(-HALF_W, -HALF_H, Z_FAR, projection)
	var far_br := _project(HALF_W, HALF_H, Z_FAR, projection)
	for i in range(34):
		var sx := far_tl.x + float((i * 73) % 100) / 100.0 * (far_br.x - far_tl.x)
		var sy := far_tl.y + float((i * 41 + int(elapsed_time * 8.0)) % 100) / 100.0 * (far_br.y - far_tl.y)
		var alpha := 0.25 + 0.65 * sin(elapsed_time * 3.2 + float(i))
		draw_circle(Vector2(sx, sy), 1.3, Color(1, 0.91, 0.72, clampf(alpha, 0.0, 1.0)))

	var offset := fposmod(world_scroll, SEGMENT_LENGTH)
	var segment_count := ceili((Z_FAR - Z_NEAR) / SEGMENT_LENGTH) + 1
	var base_index := int(floor(world_scroll / SEGMENT_LENGTH))
	var lava_a := _phase_color(active_phase, "lavaA", "#ff6b1a")
	var lava_b := _phase_color(active_phase, "lavaB", "#ffce39")

	for i in range(segment_count, -1, -1):
		var z0 := maxf(Z_NEAR, float(i) * SEGMENT_LENGTH - offset)
		var z1 := float(i + 1) * SEGMENT_LENGTH - offset
		if z1 <= Z_NEAR:
			continue
		var shade := maxf(0.16, 1.0 - (z0 / Z_FAR) * 0.86)
		var segment_id := base_index + i
		var alternate := segment_id % 2 == 0
		var has_pillar := segment_id % 3 == 0 and z0 < 18.5

		var n_tl := _project(-HALF_W, -HALF_H, z0, projection)
		var n_tr := _project(HALF_W, -HALF_H, z0, projection)
		var n_bl := _project(-HALF_W, HALF_H, z0, projection)
		var n_br := _project(HALF_W, HALF_H, z0, projection)
		var f_tl := _project(-HALF_W, -HALF_H, z1, projection)
		var f_tr := _project(HALF_W, -HALF_H, z1, projection)
		var f_bl := _project(-HALF_W, HALF_H, z1, projection)
		var f_br := _project(HALF_W, HALF_H, z1, projection)

		# Teto, paredes e piso do corredor em perspectiva contínua.
		_quad([n_tl, n_tr, f_tr, f_tl], _shade(Color("#a4774e") if alternate else Color("#8e6039"), shade * 0.9))
		_quad([n_tl, f_tl, f_bl, n_bl], _shade(Color("#d0a075") if alternate else Color("#b98658"), shade))
		_quad([n_tr, f_tr, f_br, n_br], _shade(Color("#c18d5f") if alternate else Color("#a97649"), shade))
		_quad([n_bl, n_br, f_br, f_bl], _shade(Color("#99766b") if alternate else Color("#806157"), shade * 0.95))

		# Reflexo de lava na parte baixa das paredes.
		var n_lava_l := _project(-HALF_W, HALF_H - 0.55, z0, projection)
		var f_lava_l := _project(-HALF_W, HALF_H - 0.55, z1, projection)
		var n_lava_r := _project(HALF_W, HALF_H - 0.55, z0, projection)
		var f_lava_r := _project(HALF_W, HALF_H - 0.55, z1, projection)
		_quad([n_lava_l, f_lava_l, f_bl, n_bl], Color(lava_a.r, lava_a.g, lava_a.b, 0.18 * shade))
		_quad([n_lava_r, f_lava_r, f_br, n_br], Color(lava_a.r, lava_a.g, lava_a.b, 0.18 * shade))

		# Canais laterais de lava e núcleo quente.
		var lava_width := 0.21
		var n_l1 := _project(-HALF_W, HALF_H, z0, projection)
		var n_l2 := _project(-HALF_W + lava_width, HALF_H, z0, projection)
		var f_l1 := _project(-HALF_W, HALF_H, z1, projection)
		var f_l2 := _project(-HALF_W + lava_width, HALF_H, z1, projection)
		var n_r1 := _project(HALF_W - lava_width, HALF_H, z0, projection)
		var n_r2 := _project(HALF_W, HALF_H, z0, projection)
		var f_r1 := _project(HALF_W - lava_width, HALF_H, z1, projection)
		var f_r2 := _project(HALF_W, HALF_H, z1, projection)
		_quad([n_l1, n_l2, f_l2, f_l1], _shade(lava_a, minf(1.0, shade + 0.45)))
		_quad([n_r1, n_r2, f_r2, f_r1], _shade(lava_a, minf(1.0, shade + 0.45)))
		var core_in := 0.06 + 0.015 * (0.5 + 0.5 * sin(elapsed_time * 5.8 + float(i) * 0.9))
		var n_lc1 := _project(-HALF_W + core_in, HALF_H, z0, projection)
		var n_lc2 := _project(-HALF_W + lava_width - core_in, HALF_H, z0, projection)
		var f_lc1 := _project(-HALF_W + core_in, HALF_H, z1, projection)
		var f_lc2 := _project(-HALF_W + lava_width - core_in, HALF_H, z1, projection)
		var n_rc1 := _project(HALF_W - lava_width + core_in, HALF_H, z0, projection)
		var n_rc2 := _project(HALF_W - core_in, HALF_H, z0, projection)
		var f_rc1 := _project(HALF_W - lava_width + core_in, HALF_H, z1, projection)
		var f_rc2 := _project(HALF_W - core_in, HALF_H, z1, projection)
		_quad([n_lc1, n_lc2, f_lc2, f_lc1], _shade(lava_b, minf(1.0, shade + 0.65)))
		_quad([n_rc1, n_rc2, f_rc2, f_rc1], _shade(lava_b, minf(1.0, shade + 0.65)))

		# Juntas das lajotas no piso e linhas de tijolos das paredes.
		for lane_x in [-0.32, 0.32]:
			var near_line := _project(float(lane_x), HALF_H, z0, projection)
			var far_line := _project(float(lane_x), HALF_H, z1, projection)
			draw_line(near_line, far_line, Color(0.12, 0.055, 0.035, 0.55), maxf(1.0, 1.8 * shade), true)
		for row in range(1, 4):
			var y := -HALF_H + (HALF_H * 2.0 * float(row)) / 4.0
			var la := _project(-HALF_W, y, z0, projection)
			var lb := _project(-HALF_W, y, z1, projection)
			var ra := _project(HALF_W, y, z0, projection)
			var rb := _project(HALF_W, y, z1, projection)
			draw_line(la, lb, Color(0.14, 0.07, 0.035, 0.45), 1.2, true)
			draw_line(ra, rb, Color(0.14, 0.07, 0.035, 0.45), 1.2, true)

		if has_pillar:
			_draw_pillar(-HALF_W, z0, z1, projection, shade, true)
			_draw_pillar(HALF_W, z0, z1, projection, shade, false)
		if segment_id % 2 == 0 and z0 < 16.5:
			_draw_torch(-HALF_W + 0.04, -0.08, (z0 + z1) * 0.5, 1.0, projection, shade)
			_draw_torch(HALF_W - 0.04, -0.08, (z0 + z1) * 0.5, -1.0, projection, shade)

	for spark in sparks:
		var p := _project(float(spark.x), float(spark.y), float(spark.z), projection)
		var depth_fade := maxf(0.12, minf(1.0, 1.0 - float(spark.z) / 19.0))
		var twinkle := 0.72 + 0.28 * sin(elapsed_time * 6.5 + float(spark.phase))
		var radius := maxf(1.2, float(spark.size) * float(projection.f) / float(spark.z) / 230.0)
		var glow_color := _phase_color(active_phase, "crackGlow", "#ff9a28")
		draw_circle(p, radius * 2.5, Color(glow_color.r, glow_color.g, glow_color.b, clampf(float(spark.alpha) * depth_fade * twinkle * 0.18, 0.0, 1.0)))
		draw_circle(p, maxf(0.7, radius * 0.45), Color(1.0, 0.93, 0.72, clampf(float(spark.alpha) * depth_fade * twinkle, 0.0, 1.0)))

func _draw_pillar(x: float, z0: float, z1: float, projection: Dictionary, shade: float, left_side: bool) -> void:
	var width := 0.14
	var z := maxf(Z_NEAR + 0.02, (z0 + z1) * 0.5)
	if left_side:
		var out_t := _project(x, -HALF_H, z, projection)
		var in_t := _project(x + width, -HALF_H, z, projection)
		var in_b := _project(x + width, HALF_H, z, projection)
		var out_b := _project(x, HALF_H, z, projection)
		_quad([out_t, in_t, in_b, out_b], _shade(Color("#dec09c"), minf(1.0, shade + 0.12)))
		var side_t := _project(x + width, -HALF_H, z + 0.18, projection)
		var side_b := _project(x + width, HALF_H, z + 0.18, projection)
		_quad([in_t, side_t, side_b, in_b], _shade(Color("#6e4c34"), shade))
	else:
		var out_t := _project(x, -HALF_H, z, projection)
		var in_t := _project(x - width, -HALF_H, z, projection)
		var in_b := _project(x - width, HALF_H, z, projection)
		var out_b := _project(x, HALF_H, z, projection)
		_quad([in_t, out_t, out_b, in_b], _shade(Color("#cfb08c"), minf(1.0, shade + 0.08)))
		var side_t := _project(x - width, -HALF_H, z + 0.18, projection)
		var side_b := _project(x - width, HALF_H, z + 0.18, projection)
		_quad([side_t, in_t, in_b, side_b], _shade(Color("#6e4c34"), shade))

func _draw_torch(x: float, y: float, z: float, inward: float, projection: Dictionary, shade: float) -> void:
	var base := _project(x, y + 0.27, z, projection)
	var tip := _project(x + inward * 0.14, y - 0.04, z, projection)
	var size := maxf(2.0, float(projection.f) / z * 0.046)
	draw_line(base, tip, Color("#241814"), maxf(1.5, size * 0.55), true)
	draw_line(base, tip, Color("#4a2811"), maxf(2.2, size * 0.95), true)
	draw_rect(Rect2(tip.x - size * 0.8, tip.y - size * 0.05, size * 1.6, size * 0.75), Color("#2b201c"))
	var flicker := 0.9 + 0.18 * sin(elapsed_time * 17.0 + z * 2.7) + 0.1 * cos(elapsed_time * 29.0 + x)
	var flame_radius := maxf(3.0, size * 2.25 * flicker)
	draw_circle(Vector2(tip.x, tip.y - size * 0.4), flame_radius * 1.7, Color(1.0, 0.3, 0.02, clampf(shade * 0.17, 0.0, 1.0)))
	draw_circle(Vector2(tip.x, tip.y - size * 0.4), flame_radius, Color("#ff6a00"))
	draw_circle(Vector2(tip.x - size * 0.05, tip.y - size * 0.5), flame_radius * 0.64, Color("#ffb300"))
	draw_circle(Vector2(tip.x - size * 0.04, tip.y - size * 0.55), flame_radius * 0.31, Color("#fff4c2"))

func _draw_wall(wall: Dictionary, is_next: bool, projection: Dictionary) -> void:
	var z := float(wall.get("z", 0.0))
	if z <= 0.22 or z > 20.5:
		return
	var tl := _project(-HALF_W, -HALF_H, z, projection)
	var br := _project(HALF_W, HALF_H, z, projection)
	var full_w := br.x - tl.x
	var full_h := br.y - tl.y
	var depth := 0.28
	var tl_back := _project(-HALF_W, -HALF_H, z + depth, projection)
	var br_back := _project(HALF_W, HALF_H, z + depth, projection)
	var alpha := clampf(float(wall.get("alpha", 1.0)) * maxf(0.32, minf(1.0, 1.15 - z / 22.0)), 0.0, 1.0)
	var phase: Dictionary = wall.get("phase", {})
	var crack := _phase_color(phase, "crack", "#ff7b28")
	var kind := str(wall.get("kind", "totem"))
	var hole := str(wall.get("hole", "left"))
	var col_w := full_w * 0.5
	var row_h := full_h / 3.0
	draw_rect(Rect2(tl.x, br.y - 2.0, full_w, full_h * 0.14), Color(0, 0, 0, 0.18 * alpha))

	if hole == "jump":
		var block_h := full_h * 0.36
		var top_y := br.y - block_h
		if kind == "low_spikes":
			_draw_steel_plate(tl.x, br.y - block_h * 0.38, full_w, block_h * 0.38, crack, alpha)
			_draw_spike_row(tl.x + full_w * 0.02, br.y - block_h, full_w * 0.96, block_h * 0.72, 6, false, alpha)
		elif kind == "low_laser":
			_draw_steel_plate(tl.x, top_y, full_w * 0.095, block_h, crack, alpha)
			_draw_steel_plate(br.x - full_w * 0.095, top_y, full_w * 0.095, block_h, crack, alpha)
			for row in range(2):
				_draw_laser(tl.x + full_w * 0.09, top_y + float(row) * block_h * 0.45, full_w * 0.82, maxf(5.0, block_h * 0.22), crack, alpha)
		else:
			_draw_monster_grid(tl.x, top_y, full_w, block_h, 2, 1, phase, alpha)
		if is_next and bool(phase.get("show_arrows", true)):
			_draw_hole_highlight(tl.x + 2, tl.y + 2, full_w - 4, top_y - tl.y - 6, z)
	elif hole == "duck":
		var block_h := full_h * 0.68
		if kind == "spikes_top":
			_draw_steel_plate(tl.x, tl.y, full_w, block_h * 0.36, crack, alpha)
			_draw_spike_row(tl.x + full_w * 0.02, tl.y + block_h * 0.36, full_w * 0.96, block_h * 0.64, 6, true, alpha)
		elif kind == "laser":
			_draw_steel_plate(tl.x, tl.y, full_w * 0.095, block_h, crack, alpha)
			_draw_steel_plate(br.x - full_w * 0.095, tl.y, full_w * 0.095, block_h, crack, alpha)
			for row in range(3):
				_draw_laser(tl.x + full_w * 0.09, tl.y + float(row) * block_h * 0.29, full_w * 0.82, maxf(5.0, block_h * 0.17), crack, alpha)
		else:
			_draw_monster_grid(tl.x, tl.y, full_w, block_h, 2, 2, phase, alpha)
		if is_next and bool(phase.get("show_arrows", true)):
			_draw_hole_highlight(tl.x + 2, tl.y + block_h + 2, full_w - 4, full_h - block_h - 4, z)
	else:
		var block_norm := float(wall.get("slide_x", 1.0 if hole == "left" else 0.0)) if bool(wall.get("slides", false)) else (1.0 if hole == "left" else 0.0)
		var bx := tl.x + block_norm * col_w
		var bx_back := tl_back.x + block_norm * ((br_back.x - tl_back.x) * 0.5)
		var bw_back := (br_back.x - tl_back.x) * 0.5
		if block_norm > 0.45:
			_quad([Vector2(bx, tl.y), Vector2(bx_back, tl_back.y), Vector2(bx_back, br_back.y), Vector2(bx, br.y)], Color("#261108"))
		else:
			_quad([Vector2(bx + col_w, tl.y), Vector2(bx_back + bw_back, tl_back.y), Vector2(bx_back + bw_back, br_back.y), Vector2(bx + col_w, br.y)], Color("#181c22"))
		if kind == "spikes_side" or kind == "saw_slide":
			var point_right := block_norm <= 0.5
			var plate_w := col_w * 0.66
			var plate_x := bx if point_right else bx + col_w - plate_w
			var spike_x := plate_x + plate_w if point_right else bx
			_draw_steel_plate(plate_x, tl.y, plate_w, full_h, crack, alpha)
			_draw_hazard_stripe(plate_x + 4, tl.y + 6, plate_w - 8, full_h * 0.07, alpha)
			_draw_spike_column(spike_x, tl.y + 3, col_w * 0.34, full_h - 6, 7, point_right, alpha)
			if kind == "saw_slide":
				_draw_saw(plate_x + plate_w * 0.5, tl.y + full_h * 0.5, minf(col_w, full_h) * 0.22, alpha)
		elif kind == "laser":
			_draw_steel_plate(bx, tl.y, col_w, full_h * 0.085, crack, alpha)
			_draw_steel_plate(bx, br.y - full_h * 0.085, col_w, full_h * 0.085, crack, alpha)
			for col in range(3):
				_draw_laser(bx + (float(col) + 0.35) * (col_w / 3.0), tl.y + full_h * 0.085, maxf(5.0, col_w * 0.15), full_h * 0.83, crack, alpha)
		else:
			_draw_monster_grid(bx, tl.y, col_w, full_h, 1, 3, phase, alpha)
		if is_next and bool(phase.get("show_arrows", true)):
			var hx := tl.x + 2 if hole == "left" else tl.x + col_w + 2
			_draw_hole_highlight(hx, tl.y + 2, col_w - 4, full_h - 4, z)

	# Extrusão lateral e moldura escura para dar profundidade sem blocos gigantes.
	_quad([tl, tl_back, Vector2(tl_back.x, br_back.y), Vector2(tl.x, br.y)], Color(0.06, 0.025, 0.015, alpha * 0.75))
	_quad([br, br_back, Vector2(br_back.x, br_back.y), Vector2(br.x, br.y)], Color(0.07, 0.03, 0.02, alpha * 0.7))

func _draw_monster_grid(x: float, y: float, w: float, h: float, columns: int, rows: int, phase: Dictionary, alpha: float) -> void:
	var tile_w := w / float(columns)
	var tile_h := h / float(rows)
	for row in range(rows):
		for col in range(columns):
			_draw_monster_face(Rect2(x + col * tile_w, y + row * tile_h, tile_w, tile_h), phase, alpha)

func _draw_monster_face(rect: Rect2, phase: Dictionary, alpha: float) -> void:
	var x := rect.position.x
	var y := rect.position.y
	var w := rect.size.x
	var h := rect.size.y
	var crack := _phase_color(phase, "crack", "#ff7b28")
	var base := Color("#6b3920")
	draw_rect(rect, Color(base.r, base.g, base.b, alpha))
	draw_rect(Rect2(x + w * 0.035, y + h * 0.035, w * 0.93, h * 0.93), Color("#442313"), false, maxf(1.0, w * 0.025), true)
	draw_rect(Rect2(x + w * 0.08, y + h * 0.08, w * 0.84, h * 0.84), Color("#82502b"), false, maxf(1.0, w * 0.02), true)
	# Cracks with the same warm neon accent as the original stone faces.
	for i in range(4):
		var px := x + w * (0.16 + float(i) * 0.2)
		draw_line(Vector2(px, y + h * 0.08), Vector2(px + w * 0.06 * sin(float(i)), y + h * 0.32), Color(crack.r, crack.g, crack.b, alpha * 0.9), maxf(1.0, w * 0.012), true)
	# Sobrancelhas inclinadas and bright amber eyes.
	_quad([
		Vector2(x + w * 0.1, y + h * 0.22), Vector2(x + w * 0.47, y + h * 0.34),
		Vector2(x + w * 0.45, y + h * 0.47), Vector2(x + w * 0.09, y + h * 0.37)
	], Color("#241006"))
	_quad([
		Vector2(x + w * 0.9, y + h * 0.22), Vector2(x + w * 0.53, y + h * 0.34),
		Vector2(x + w * 0.55, y + h * 0.47), Vector2(x + w * 0.91, y + h * 0.37)
	], Color("#241006"))
	for eye_x in [0.29, 0.71]:
		draw_rect(Rect2(x + w * (eye_x - 0.11), y + h * 0.36, w * 0.22, h * 0.13), Color("#190a04"))
		draw_rect(Rect2(x + w * (eye_x - 0.083), y + h * 0.395, w * 0.166, h * 0.07), Color("#ffc928"))
		draw_rect(Rect2(x + w * (eye_x - 0.06), y + h * 0.40, w * 0.035, h * 0.035), Color.WHITE)
	# Nose and mouth.
	_quad([Vector2(x + w * 0.5, y + h * 0.48), Vector2(x + w * 0.57, y + h * 0.59), Vector2(x + w * 0.43, y + h * 0.59)], Color("#3b1b0b"))
	draw_rect(Rect2(x + w * 0.13, y + h * 0.64, w * 0.74, h * 0.28), Color("#160603"))
	draw_rect(Rect2(x + w * 0.16, y + h * 0.665, w * 0.68, h * 0.22), Color("#8f1b10"))
	for tooth in range(5):
		var tx := x + w * (0.16 + float(tooth) * 0.136)
		_quad([Vector2(tx, y + h * 0.665), Vector2(tx + w * 0.13, y + h * 0.665), Vector2(tx + w * 0.065, y + h * 0.78)], Color("#f0e1ca"))
		_quad([Vector2(tx, y + h * 0.885), Vector2(tx + w * 0.13, y + h * 0.885), Vector2(tx + w * 0.065, y + h * 0.78)], Color("#d7c4a8"))
	draw_rect(rect, Color(0.08, 0.025, 0.012, alpha), false, maxf(1.0, w * 0.035), true)

func _draw_steel_plate(x: float, y: float, w: float, h: float, glow: Color, alpha: float) -> void:
	draw_rect(Rect2(x, y, w, h), Color(0.23, 0.25, 0.28, alpha))
	draw_rect(Rect2(x + 2, y + 2, w - 4, h - 4), Color(0.31, 0.34, 0.38, alpha), false, 1.5, true)
	draw_line(Vector2(x + 3, y + h * 0.25), Vector2(x + w - 3, y + h * 0.25), Color(1, 1, 1, 0.12 * alpha), 1, true)
	draw_rect(Rect2(x, y, w, h), Color(glow.r, glow.g, glow.b, 0.35 * alpha), false, maxf(1.0, minf(w, h) * 0.025), true)

func _draw_hazard_stripe(x: float, y: float, w: float, h: float, alpha: float) -> void:
	draw_rect(Rect2(x, y, w, h), Color("#241a11"))
	var step := maxf(6.0, h * 1.2)
	var sx := x - h
	while sx < x + w + h:
		_quad([Vector2(sx, y), Vector2(sx + step * 0.6, y), Vector2(sx + step * 0.6 - h, y + h), Vector2(sx - h, y + h)], Color(0.93, 0.63, 0.08, alpha))
		sx += step * 1.5

func _draw_spike_row(x: float, y: float, w: float, h: float, count: int, pointing_down: bool, alpha: float) -> void:
	var step := w / float(count)
	for i in range(count):
		var left := x + float(i) * step
		var mid := left + step * 0.5
		var base_y := y if pointing_down else y + h
		var tip_y := y + h if pointing_down else y
		_quad([Vector2(left + step * 0.08, base_y), Vector2(mid, base_y), Vector2(mid, tip_y)], Color(0.82, 0.86, 0.91, alpha))
		_quad([Vector2(mid, base_y), Vector2(left + step * 0.92, base_y), Vector2(mid, tip_y)], Color(0.28, 0.34, 0.42, alpha))
		draw_line(Vector2(mid, base_y), Vector2(mid, tip_y), Color(1, 1, 1, 0.58 * alpha), 1.0, true)

func _draw_spike_column(x: float, y: float, w: float, h: float, count: int, point_right: bool, alpha: float) -> void:
	var step := h / float(count)
	for i in range(count):
		var top := y + float(i) * step
		var mid := top + step * 0.5
		var base_x := x if point_right else x + w
		var tip_x := x + w if point_right else x
		_quad([Vector2(base_x, top + step * 0.08), Vector2(tip_x, mid), Vector2(base_x, mid)], Color(0.84, 0.88, 0.94, alpha))
		_quad([Vector2(base_x, mid), Vector2(tip_x, mid), Vector2(base_x, top + step * 0.92)], Color(0.28, 0.34, 0.42, alpha))

func _draw_laser(x: float, y: float, w: float, h: float, color: Color, alpha: float) -> void:
	var horizontal := w > h
	var rect := Rect2(x, y, w, h)
	draw_rect(rect.grow(4), Color(color.r, color.g, color.b, 0.2 * alpha))
	draw_rect(rect, Color(color.r, color.g, color.b, 0.9 * alpha))
	if horizontal:
		draw_rect(Rect2(x, y + h * 0.32, w, h * 0.36), Color(1, 1, 1, alpha))
	else:
		draw_rect(Rect2(x + w * 0.32, y, w * 0.36, h), Color(1, 1, 1, alpha))

func _draw_saw(cx: float, cy: float, radius: float, alpha: float) -> void:
	draw_circle(Vector2(cx + 3, cy + 4), radius * 1.05, Color(0, 0, 0, 0.45 * alpha))
	for tooth in range(16):
		var a0 := float(tooth) * TAU / 16.0 + elapsed_time * 10.0
		var a1 := a0 + TAU / 32.0
		var a2 := a0 + TAU / 16.0
		var p0 := Vector2(cx, cy) + Vector2(cos(a0), sin(a0)) * radius * 0.78
		var p1 := Vector2(cx, cy) + Vector2(cos(a1), sin(a1)) * radius * 1.06
		var p2 := Vector2(cx, cy) + Vector2(cos(a2), sin(a2)) * radius * 0.78
		_quad([p0, p1, p2], Color(0.74, 0.79, 0.84, alpha))
	draw_circle(Vector2(cx, cy), radius * 0.28, Color("#c81e1e"))
	draw_circle(Vector2(cx, cy), radius * 0.14, Color("#20242b"))

func _draw_hole_highlight(x: float, y: float, w: float, h: float, z: float) -> void:
	if w <= 0 or h <= 0:
		return
	draw_rect(Rect2(x, y, w, h), Color(0.35, 1.0, 0.48, 0.10), false, maxf(1.5, minf(6.0, 22.0 / z)), true)
	draw_rect(Rect2(x + 2, y + 2, w - 4, h - 4), Color("#9dffb8"), false, maxf(1.0, minf(4.0, 12.0 / z)), true)

func _draw_speed_lines(phase: Dictionary) -> void:
	var view := _get_view_size()
	var intensity := 0.22
	match int(phase.get("id", 1)):
		2: intensity = 0.72
		3: intensity = 0.58
		4: intensity = 1.0
	if intensity <= 0.05:
		return
	var center := Vector2(view.x * 0.5, view.y * 0.455)
	var max_radius := Vector2(center.x, center.y).length()
	for i in range(20):
		var angle := float(i) / 20.0 * TAU + sin(elapsed_time * 15.0 + float(i)) * 0.08
		var inner := max_radius * (0.48 + fposmod(float(i * 31) + elapsed_time * 160.0, 25.0) / 100.0)
		var outer := max_radius * 1.05
		var start := center + Vector2(cos(angle), sin(angle)) * inner
		var finish := center + Vector2(cos(angle), sin(angle)) * outer
		draw_line(start, finish, Color(1.0, 0.95, 0.86, 0.12 * intensity), 1.5 + float(i % 3), true)

func _draw_particles() -> void:
	for particle in impact_particles:
		var life := clampf(float(particle.life) / float(particle.max_life), 0.0, 1.0)
		draw_rect(Rect2(Vector2(particle.x, particle.y) - Vector2.ONE * float(particle.size) * 0.5, Vector2.ONE * float(particle.size)), Color(particle.color.r, particle.color.g, particle.color.b, life))
func _draw_flash() -> void:
	if flash_alpha > 0:
		draw_rect(Rect2(Vector2.ZERO, _get_view_size()), Color(flash_color.r, flash_color.g, flash_color.b, flash_alpha))
func _draw_confetti() -> void:
	for item in confetti:
		draw_set_transform(Vector2(item.x, item.y), float(item.rot), Vector2.ONE)
		draw_rect(Rect2(-float(item.w) * 0.5, -float(item.h) * 0.5, float(item.w), float(item.h)), item.color)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_hud(phase: Dictionary) -> void:
	var view := _get_view_size()
	var cx := view.x * 0.5
	if banner_timer > 0 and game_state == "playing":
		_draw_centered_text(str(phase.get("bannerTop", "FASE")), Vector2(cx, view.y * 0.14), 26, Color.WHITE, Color("#170a04"), 6)
		_draw_centered_text(str(phase.get("bannerMain", "DESVIE!")), Vector2(cx, view.y * 0.14 + 38), 32, _phase_color(phase, "color", "#ffbd3e"), Color("#170a04"), 7)
	if game_state == "playing" and current_wall_index < walls.size():
		var wall: Dictionary = walls[current_wall_index]
		if bool(phase.get("show_arrows", true)) and float(wall.get("z", 99.0)) < 10.0:
			var label := "ESQUERDA" if current_action == "left" else ("DIREITA" if current_action == "right" else ("PULA!" if current_action == "jump" else ("ABAIXA!" if current_action == "duck" else ("ESQUERDA" if str(wall.get("hole", "left")) == "left" else "DIREITA"))))
			_draw_centered_text(label, Vector2(cx, view.y * 0.545), 30, Color("#ffe64d"), Color("#180a04"), 8)
	if game_state == "playing":
		var line := "PAREDE %d / %s" % [dodged, "∞" if dodged >= 50 and (difficulty != "very_easy" or very_easy_infinite) else "50"]
		_draw_centered_text(line, Vector2(cx, view.y * 0.625), 17, Color.WHITE, Color("#140804"), 4)
		var bar_w := minf(view.x * 0.52, 230.0)
		var bar_x := cx - bar_w * 0.5
		var bar_y := view.y * 0.655
		draw_rect(Rect2(bar_x - 2, bar_y - 2, bar_w + 4, 13), Color(0.05, 0.025, 0.02, 0.82))
		var progress := clampf(float(dodged) / 50.0, 0.0, 1.0)
		draw_rect(Rect2(bar_x, bar_y, maxf(5.0, bar_w * progress), 9), _phase_color(phase, "color", "#ffb703"))

func _draw_centered_text(value: String, position: Vector2, font_size: int, fill: Color, outline: Color, outline_size: int) -> void:
	var font := ThemeDB.fallback_font
	var centered_origin := Vector2(0.0, position.y)
	draw_string_outline(font, centered_origin, value, HORIZONTAL_ALIGNMENT_CENTER, _get_view_size().x, font_size, outline_size, outline)
	draw_string(font, centered_origin, value, HORIZONTAL_ALIGNMENT_CENTER, _get_view_size().x, font_size, fill)

func _init_sparks() -> void:
	sparks.clear()
	for i in range(92):
		var is_lava := i % 3 == 0
		var side := -1.0 if i % 2 == 0 else 1.0
		sparks.append({
			"kind": "lava" if is_lava else ("dust" if i % 5 == 0 else "ember"),
			"x": side * (0.82 + randf() * 0.22) if is_lava else (randf() * 2.0 - 1.0) * 1.12,
			"y": 0.75 + randf() * 0.65 if is_lava else randf() * 2.5 - 1.25,
			"z": 0.8 + randf() * 18.0,
			"vy": 0.7 + randf() * 1.1 if is_lava else 0.18 + randf() * 0.55,
			"vx": (randf() - 0.5) * 0.22,
			"size": 2.2 + randf() * 3.0 if is_lava else (1.2 + randf() * 2.2 if i % 5 == 0 else 1.8 + randf() * 2.8),
			"phase": randf() * TAU,
			"alpha": 0.45 + randf() * 0.55
		})

func _generate_walls() -> void:
	walls.clear()
	next_wall_number = 1
	current_wall_index = 0
	last_wall_z = 6.2
	for i in range(18):
		_append_next_wall()

func _append_next_wall() -> void:
	var definition: Dictionary = catalog.create_wall(next_wall_number)
	var phase: Dictionary = definition.get("phase", {})
	if next_wall_number == 1:
		last_wall_z = 6.2
	else:
		var previous_phase: Dictionary = catalog.get_phase_for_wall(next_wall_number - 1)
		var gap := float(phase.get("spacing", 4.1))
		if int(previous_phase.get("id", 1)) != int(phase.get("id", 1)):
			gap += 1.4
		last_wall_z += gap
	definition["z"] = last_wall_z
	definition["slide_phase"] = randf() * TAU
	definition["slide_x"] = 1.0 if str(definition.get("hole", "left")) == "left" else 0.0
	definition["alpha"] = 1.0
	walls.append(definition)
	next_wall_number += 1

func start_game(custom_start_wall: int = 1) -> void:
	game_state = "playing"
	_generate_walls()
	var start_index := maxi(0, custom_start_wall - 1)
	while walls.size() < start_index + 17:
		_append_next_wall()
	current_wall_index = start_index
	var distance_shift := float(walls[current_wall_index].get("z", 6.2)) - 6.2
	for i in range(walls.size()):
		walls[i]["z"] = float(walls[i].get("z", 0.0)) - distance_shift
	last_wall_z -= distance_shift
	dodged = 0
	hits = 0
	lives = MAX_LIVES if difficulty != "very_easy" else 999
	current_action = "center"
	held_inputs = {"left": false, "right": false, "duck": false, "jump": false}
	pose_locked_for_wall = -1
	pose_release_timer = 0.0
	is_jumping = false
	jump_height = 0.0
	jump_velocity = 0.0
	camera_x = 0.0
	camera_y = 0.0
	camera_tilt = 0.0
	landing_bump = 0.0
	world_scroll = 0.0
	elapsed_time = 0.0
	beat_accum = 0.0
	beat_step = 0
	banner_timer = 2.6
	active_banner_phase = walls[current_wall_index].get("phase", catalog.get_phase_for_wall(custom_start_wall))
	_set_overlay_visibility(false, false, false)
	impact_particles.clear()
	confetti.clear()
	_refresh_ui()
	_set_gameplay_visibility(true)
	queue_redraw()
	_save_progress()

func continue_game() -> void:
	var saved_wall := int(settings_file.get_value("progress", "wall_num", 1))
	if saved_wall <= 1:
		start_game()
	else:
		start_game(saved_wall)
		dodged = int(settings_file.get_value("progress", "dodged", saved_wall - 1))
		hits = int(settings_file.get_value("progress", "hits", 0))
		lives = int(settings_file.get_value("progress", "lives", MAX_LIVES))
		_refresh_ui()

func _finish_game(victory: bool = false) -> void:
	finish_game(victory)

func finish_game(victory: bool = false) -> void:
	game_state = "victory" if victory else "game_over"
	if victory:
		_play_victory_sfx()
	else:
		_play_hit_sfx()
	if dodged > best_wall:
		best_wall = dodged
		settings_file.set_value("records", "best_wall", best_wall)
	_save_progress()
	_set_gameplay_visibility(false)
	if is_instance_valid(result_title):
		result_title.text = "VOCÊ CONSEGUIU!" if victory else "GAME OVER"
	if is_instance_valid(result_stats):
		result_stats.text = "Paredes: %d  ·  Erros: %d  ·  Recorde: %d" % [dodged, hits, best_wall]
	_set_overlay_visibility(true, false, true)
	if victory:
		_spawn_confetti()
	queue_redraw()

func _resolve_wall(wall: Dictionary) -> void:
	var required := str(wall.get("hole", "left"))
	var success := false
	match required:
		"jump": success = is_jumping and jump_height > 0.14
		"duck": success = current_action == "duck"
		"left", "right":
			if bool(wall.get("slides", false)):
				var block_on_right := float(wall.get("slide_x", 0.0)) >= 0.5
				success = (block_on_right and current_action == "left") or (not block_on_right and current_action == "right")
			else:
				success = current_action == required
	if success:
		dodged += 1
		_play_pass_sfx()
		flash_color = Color("#3dff75")
		flash_alpha = 0.14
		_spawn_impact(Color("#a8ffbe"), 14)
	else:
		hits += 1
		_play_hit_sfx()
		if difficulty != "very_easy":
			lives -= 1
		flash_color = Color("#ff2222")
		flash_alpha = 0.32
		shake_time = 0.34
		shake_magnitude = 12.0
		_spawn_impact(_phase_color(wall.get("phase", {}), "crack", "#ff7b28"), 28)
		if vibration_enabled:
			Input.vibrate_handheld(90)
	if pose_locked_for_wall == current_wall_index:
		pose_locked_for_wall = -1
		if not held_inputs.values().has(true) and not gyro_enabled:
			current_action = "center"
			pose_release_timer = 0.0
	current_wall_index += 1
	_save_progress()
	_refresh_ui()
	if lives <= 0 and difficulty != "very_easy":
		finish_game(false)
		return
	if difficulty == "very_easy" and not very_easy_infinite and dodged >= 50:
		finish_game(true)
		return
	while walls.size() - current_wall_index < 16:
		_append_next_wall()
	if current_wall_index < walls.size():
		var upcoming: Dictionary = walls[current_wall_index]
		var upcoming_phase: Dictionary = upcoming.get("phase", {})
		if str(upcoming_phase.get("bannerTop", "")) != str(active_banner_phase.get("bannerTop", "")):
			active_banner_phase = upcoming_phase
			banner_timer = 2.6

func _spawn_impact(color: Color, count: int) -> void:
	var center := _get_view_size() * Vector2(0.5, 0.48)
	for i in range(count):
		var angle := randf() * TAU
		var speed := 120.0 + randf() * 340.0
		impact_particles.append({
			"x": center.x + (randf() - 0.5) * 90.0,
			"y": center.y + (randf() - 0.5) * 90.0,
			"vx": cos(angle) * speed,
			"vy": sin(angle) * speed - 60.0,
			"life": 0.45 + randf() * 0.35,
			"max_life": 0.8,
			"size": 4.0 + randf() * 9.0,
			"color": color
		})

func _spawn_confetti() -> void:
	confetti.clear()
	var colors := [Color("#ffe44d"), Color("#ff6b35"), Color("#48d1ff"), Color("#e04cff"), Color("#5df29e"), Color.WHITE]
	for i in range(90):
		confetti.append({
			"x": randf() * _get_view_size().x,
			"y": -20.0 - randf() * _get_view_size().y * 0.5,
			"vx": (randf() - 0.5) * 120.0,
			"vy": 140.0 + randf() * 200.0,
			"rot": randf() * TAU,
			"vr": (randf() - 0.5) * 8.0,
			"w": 7.0 + randf() * 7.0,
			"h": 10.0 + randf() * 10.0,
			"color": colors[i % colors.size()]
		})

func _set_action(action: String, from_tap: bool = true) -> void:
	if game_state != "playing":
		return
	if action == "jump":
		if not is_jumping:
			_play_dodge_sfx()
			is_jumping = true
			jump_velocity = 4.25
			jump_height = 0.0
			current_action = "jump"
			pose_locked_for_wall = -1
			pose_release_timer = 0.0
		return
	if action not in ["left", "right", "duck", "center"]:
		return
	if current_action != action and action != "center":
		_play_dodge_sfx()
	current_action = action
	if from_tap and action != "center":
		pose_locked_for_wall = current_wall_index
		pose_release_timer = 1.25
	elif action == "center":
		pose_locked_for_wall = -1
		pose_release_timer = 0.0

func _toggle_pause() -> void:
	if game_state == "playing":
		game_state = "paused"
		_set_overlay_visibility(false, true, false)
	elif game_state == "paused":
		game_state = "playing"
		_set_overlay_visibility(false, false, false)
	queue_redraw()

func _process(delta: float) -> void:
	elapsed_time += delta
	if game_state == "menu":
		world_scroll += delta * 1.4
		camera_x = sin(elapsed_time * 0.65) * 0.08
		camera_y = cos(elapsed_time * 0.9) * 0.04
		camera_tilt = sin(elapsed_time * 0.65) * 0.02
		queue_redraw()
		return
	if game_state == "paused":
		return
	if game_state == "victory":
		world_scroll += delta * 2.2
		_update_confetti(delta)
		queue_redraw()
		return
	if game_state != "playing":
		return

	if pose_release_timer > 0.0:
		pose_release_timer -= delta
		if pose_release_timer <= 0.0 and pose_locked_for_wall == -1 and not held_inputs.values().has(true) and not gyro_enabled:
			current_action = "center"

	if is_jumping:
		jump_velocity -= 12.8 * delta
		jump_height += jump_velocity * delta
		if jump_height <= 0.0:
			jump_height = 0.0
			jump_velocity = 0.0
			is_jumping = false
			landing_bump = 0.14
			if current_action == "jump":
				current_action = "center"
	if landing_bump > 0.0:
		landing_bump = maxf(0.0, landing_bump - delta * 1.1)

	var phase := _get_current_phase()
	var phase_id := int(phase.get("id", 1))
	if str(phase.get("bannerTop", "")) != str(active_banner_phase.get("bannerTop", "")):
		active_banner_phase = phase
		banner_timer = 2.6
		_play_phase_sfx()
	beat_accum += delta
	var beat_duration := 60.0 / maxf(1.0, float(phase.get("bpm", 122.0)))
	while beat_accum >= beat_duration:
		beat_accum -= beat_duration
		_play_beat(phase)
	var target_x := -0.52 if current_action == "left" else (0.52 if current_action == "right" else 0.0)
	var target_y := 0.58 if current_action == "duck" else 0.0
	var target_tilt := -0.075 if current_action == "left" else (0.075 if current_action == "right" else 0.0)
	var smooth := minf(1.0, delta * 18.0)
	camera_x += (target_x - camera_x) * smooth
	if is_jumping:
		camera_y = -jump_height
	else:
		camera_y += (target_y - camera_y) * smooth
	camera_tilt += (target_tilt - camera_tilt) * smooth

	current_speed += (float(phase.get("speed", 2.35)) * speed_multiplier - current_speed) * minf(1.0, delta * 3.2)
	world_scroll += current_speed * delta
	if banner_timer > 0.0:
		banner_timer -= delta

	for index in range(walls.size()):
		var wall: Dictionary = walls[index]
		var wall_z := float(wall.get("z", 0.0))
		if wall_z > -1.0:
			wall_z -= current_speed * delta
			wall["z"] = wall_z
		if bool(wall.get("slides", false)):
			var slide_speed := float(wall.get("slide_speed", 3.3))
			var slide_x := sin(elapsed_time * slide_speed + float(wall.get("slide_phase", 0.0))) * 0.5 + 0.5
			wall["slide_x"] = slide_x
			wall["hole"] = "left" if slide_x >= 0.5 else "right"
		walls[index] = wall
	if current_wall_index < walls.size():
		var next_wall: Dictionary = walls[current_wall_index]
		if not bool(next_wall.get("resolved", false)) and float(next_wall.get("z", 99.0)) <= 0.82:
			next_wall["resolved"] = true
			walls[current_wall_index] = next_wall
			_resolve_wall(next_wall)
	for index in range(impact_particles.size() - 1, -1, -1):
		var particle: Dictionary = impact_particles[index]
		particle["x"] = float(particle.x) + float(particle.vx) * delta
		particle["y"] = float(particle.y) + float(particle.vy) * delta
		particle["vy"] = float(particle.vy) + 420.0 * delta
		particle["life"] = float(particle.life) - delta
		if float(particle.life) <= 0.0:
			impact_particles.remove_at(index)
		else:
			impact_particles[index] = particle
	for spark in sparks:
		spark["z"] = float(spark.z) - current_speed * delta * (0.55 if str(spark.kind) == "dust" else 0.85)
		spark["y"] = float(spark.y) - float(spark.vy) * delta * (0.85 if str(spark.kind) == "lava" else 0.32)
		spark["x"] = float(spark.x) + sin(elapsed_time * 2.8 + float(spark.phase)) * float(spark.vx) * delta
		if float(spark.z) < 0.45:
			spark["z"] = 16.0 + randf() * 4.0
		if float(spark.y) < -1.35:
			spark["y"] = 1.32 if str(spark.kind) == "lava" else 1.25
	queue_redraw()

func _update_confetti(delta: float) -> void:
	for i in range(confetti.size()):
		var item: Dictionary = confetti[i]
		item["x"] = float(item.x) + float(item.vx) * delta
		item["y"] = float(item.y) + float(item.vy) * delta
		item["rot"] = float(item.rot) + float(item.vr) * delta
		if float(item.y) > _get_view_size().y + 30.0:
			item["y"] = -20.0
			item["x"] = randf() * _get_view_size().x
		confetti[i] = item

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT, KEY_A: _set_action("left", false); held_inputs["left"] = true
			KEY_RIGHT, KEY_D: _set_action("right", false); held_inputs["right"] = true
			KEY_UP, KEY_W, KEY_SPACE: _set_action("jump", false)
			KEY_DOWN, KEY_S: _set_action("duck", false); held_inputs["duck"] = true
			KEY_ESCAPE, KEY_P: _toggle_pause()
	elif event is InputEventKey and not event.pressed:
		match event.keycode:
			KEY_LEFT, KEY_A: held_inputs["left"] = false
			KEY_RIGHT, KEY_D: held_inputs["right"] = false
			KEY_DOWN, KEY_S: held_inputs["duck"] = false
		if not held_inputs.values().has(true) and pose_locked_for_wall == -1:
			current_action = "center"
	if event is InputEventScreenTouch:
		if event.pressed:
			swipe_start = event.position
			swipe_active = true
		else:
			if swipe_active:
				var touch_delta: Vector2 = event.position - swipe_start
				if touch_delta.length() > 24.0:
					_apply_finger_direction(touch_delta)
				elif game_state == "playing":
					# Um toque curto no lado esquerdo/direito também desvia.
					var midpoint := _get_view_size().x * 0.5
					_set_action("left" if event.position.x < midpoint else "right")
			swipe_active = false
			if pose_locked_for_wall == -1 and not held_inputs.values().has(true) and not is_jumping:
				current_action = "center"
	elif event is InputEventScreenDrag and swipe_active:
		var drag_delta: Vector2 = event.position - swipe_start
		if drag_delta.length() >= 22.0:
			_apply_finger_direction(drag_delta)
			# Recalibra o ponto de arrasto para permitir movimentos contínuos,
			# em vez de aceitar apenas um único gesto por toque.
			swipe_start = event.position

func _apply_finger_direction(delta: Vector2) -> void:
	if game_state != "playing":
		return
	if absf(delta.x) >= absf(delta.y):
		_set_action("left" if delta.x < 0.0 else "right")
	else:
		_set_action("jump" if delta.y < 0.0 else "duck")

func _build_ui() -> void:
	top_stats = PanelContainer.new()
	top_stats.anchor_left = 0.0
	top_stats.anchor_right = 0.68
	top_stats.anchor_top = 0.0
	top_stats.anchor_bottom = 0.0
	top_stats.offset_left = 12.0
	top_stats.offset_right = -82.0
	top_stats.offset_top = 12.0
	top_stats.offset_bottom = 96.0
	top_stats.custom_minimum_size = Vector2(0, 84)
	top_stats.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.025, 0.02, 0.78), Color(0.9, 0.72, 0.43, 0.55), 14))
	add_child(top_stats)
	var stats_stack := VBoxContainer.new()
	stats_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_stack.add_theme_constant_override("separation", 1)
	top_stats.add_child(stats_stack)
	phase_label = _make_label("FASE 1", 13, Color("#ffdc83"))
	wall_label = _make_label("PAREDE 0 / 50", 12, Color.WHITE)
	best_label = _make_label("RECORDE 0", 11, Color("#f2d5ad"))
	lives_label = _make_label("♥ ♥ ♥ ♥", 12, Color("#ff7777"))
	stats_stack.add_child(phase_label)
	var score_row := HBoxContainer.new()
	score_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_row.add_theme_constant_override("separation", 12)
	score_row.add_child(wall_label)
	score_row.add_child(best_label)
	stats_stack.add_child(score_row)
	stats_stack.add_child(lives_label)

	pause_button = _make_button(self, "Ⅱ", Vector2.ZERO, Vector2(48, 42))
	pause_button.anchor_left = 1.0
	pause_button.anchor_right = 1.0
	pause_button.offset_left = -60
	pause_button.offset_right = -12
	pause_button.offset_top = 10
	pause_button.offset_bottom = 52
	pause_button.pressed.connect(_toggle_pause)

	touch_bar = VBoxContainer.new()
	touch_bar.anchor_left = 0.0
	touch_bar.anchor_right = 1.0
	touch_bar.anchor_top = 1.0
	touch_bar.anchor_bottom = 1.0
	touch_bar.offset_left = 20
	touch_bar.offset_right = -20
	touch_bar.offset_top = -132
	touch_bar.offset_bottom = -18
	touch_bar.add_theme_constant_override("separation", 6)
	add_child(touch_bar)
	var jump_row := HBoxContainer.new()
	jump_row.alignment = BoxContainer.ALIGNMENT_CENTER
	touch_bar.add_child(jump_row)
	var jump_spacer := Control.new()
	jump_spacer.custom_minimum_size = Vector2(72, 0)
	jump_row.add_child(jump_spacer)
	var jump_button := _make_button(jump_row, "↑  PULAR", Vector2.ZERO, Vector2(116, 44))
	jump_button.pressed.connect(func(): _set_action("jump"))
	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 7)
	touch_bar.add_child(bottom_row)
	for item in [["ESQUERDA", "left"], ["ABAIXA", "duck"], ["DIREITA", "right"]]:
		var button := _make_button(bottom_row, str(item[0]), Vector2.ZERO, Vector2(0, 48))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var action := str(item[1])
		button.button_down.connect(func(): _set_action(action))
		button.button_up.connect(func():
			held_inputs[action] = false
			if pose_locked_for_wall == -1 and not held_inputs.values().has(true):
				current_action = "center"
		)
		button.button_down.connect(func(): held_inputs[action] = true)

	menu_panel = _make_center_panel()
	var menu_box := VBoxContainer.new()
	menu_box.add_theme_constant_override("separation", 10)
	menu_panel.add_child(menu_box)
	var title := _make_label("DODGE THE\nINFINITE WALLS", 30, Color("#ffe08a"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(title)
	var subtitle := _make_label("Sobreviva às quatro fases e encare mais 100 padrões no modo infinito.", 13, Color("#f3d5ae"))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(subtitle)
	start_button_placeholder(menu_box)
	difficulty_button = _make_button(menu_box, "DIFICULDADE: NORMAL", Vector2.ZERO, Vector2(0, 46))
	difficulty_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	difficulty_button.pressed.connect(_cycle_difficulty)
	continue_button = _make_button(menu_box, "CONTINUAR", Vector2.ZERO, Vector2(46, 0))
	continue_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	continue_button.pressed.connect(continue_game)
	var settings_button := _make_button(menu_box, "OPÇÕES", Vector2.ZERO, Vector2(0, 42))
	settings_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_button.pressed.connect(_toggle_settings)
	settings_box = VBoxContainer.new()
	settings_box.visible = false
	menu_box.add_child(settings_box)
	var sound := CheckButton.new()
	sound.text = "Som"
	sound.button_pressed = not muted
	sound.toggled.connect(func(value: bool): muted = not value; _save_settings())
	settings_box.add_child(sound)
	var vibration := CheckButton.new()
	vibration.text = "Vibração"
	vibration.button_pressed = vibration_enabled
	vibration.toggled.connect(func(value: bool): vibration_enabled = value; _save_settings())
	settings_box.add_child(vibration)
	var touch := CheckButton.new()
	touch.text = "Controles táteis"
	touch.button_pressed = touch_controls_enabled
	touch.toggled.connect(func(value: bool):
		touch_controls_enabled = value
		touch_bar.visible = value
		_save_settings()
	)
	settings_box.add_child(touch)
	var gyro := CheckButton.new()
	gyro.text = "Inclinação do aparelho (acelerômetro)"
	gyro.button_pressed = gyro_enabled
	gyro.toggled.connect(func(value: bool): gyro_enabled = value; _save_settings())
	settings_box.add_child(gyro)

	pause_panel = _make_center_panel()
	var pause_box := VBoxContainer.new()
	pause_panel.add_child(pause_box)
	var pause_title := _make_label("JOGO PAUSADO", 26, Color("#ffe08a"))
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_box.add_child(pause_title)
	var resume := _make_button(pause_box, "CONTINUAR", Vector2.ZERO, Vector2(0, 48))
	resume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resume.pressed.connect(_toggle_pause)
	var to_menu := _make_button(pause_box, "MENU PRINCIPAL", Vector2.ZERO, Vector2(0, 46))
	to_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	to_menu.pressed.connect(_show_menu)

	result_panel = _make_center_panel()
	var result_box := VBoxContainer.new()
	result_panel.add_child(result_box)
	result_title = _make_label("GAME OVER", 28, Color("#ff7777"))
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_box.add_child(result_title)
	result_stats = _make_label("Paredes: 0", 15, Color.WHITE)
	result_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_box.add_child(result_stats)
	var again := _make_button(result_box, "JOGAR NOVAMENTE", Vector2.ZERO, Vector2(0, 48))
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again.pressed.connect(start_game)
	var back := _make_button(result_box, "MENU PRINCIPAL", Vector2.ZERO, Vector2(0, 44))
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.pressed.connect(_show_menu)

	_set_overlay_visibility(true, false, false)
	_set_gameplay_visibility(false)

func start_button_placeholder(parent: Control) -> void:
	var play := _make_button(parent, "▶  JOGAR", Vector2.ZERO, Vector2(0, 56))
	play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play.pressed.connect(start_game)

func _make_center_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -210
	panel.offset_right = 210
	panel.offset_top = -250
	panel.offset_bottom = 250
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.045, 0.025, 0.016, 0.94), Color("#d99b42"), 20))
	add_child(panel)
	return panel

func _panel_style(background: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 18
	style.content_margin_bottom = 18
	return style

func _make_label(value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.clip_text = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label

func _make_button(parent: Control, value: String, position: Vector2, minimum: Vector2) -> Button:
	var button := Button.new()
	button.text = value
	button.position = position
	button.custom_minimum_size = minimum
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", Color("#fff4de"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.18, 0.09, 0.045, 0.94)
	normal.border_color = Color("#d89a42")
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(12)
	var down := normal.duplicate()
	down.bg_color = Color("#8b4d1c")
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", normal.duplicate())
	button.add_theme_stylebox_override("pressed", down)
	parent.add_child(button)
	return button

func _set_overlay_visibility(menu: bool, pause: bool, result: bool) -> void:
	menu_panel.visible = menu
	pause_panel.visible = pause
	result_panel.visible = result

func _set_gameplay_visibility(visible_game: bool) -> void:
	top_stats.visible = visible_game
	pause_button.visible = visible_game
	touch_bar.visible = visible_game and touch_controls_enabled

func _show_menu() -> void:
	game_state = "menu"
	_set_overlay_visibility(true, false, false)
	_set_gameplay_visibility(false)
	get_tree().paused = false
	_refresh_ui()
	queue_redraw()

func _refresh_ui() -> void:
	if is_instance_valid(phase_label):
		var phase := _get_current_phase()
		phase_label.text = str(phase.get("bannerTop", "FASE 1"))
		wall_label.text = "PAREDE %d / %s" % [dodged, "∞" if dodged >= 50 else "50"]
		best_label.text = "RECORDE %d" % best_wall
		lives_label.text = "∞" if difficulty == "very_easy" else "♥ ".repeat(maxi(0, lives))
	if is_instance_valid(difficulty_button):
		difficulty_button.text = "DIFICULDADE: " + difficulty_labels[difficulty_index]
	if is_instance_valid(continue_button):
		continue_button.visible = int(settings_file.get_value("progress", "wall_num", 1)) > 1

func _cycle_difficulty() -> void:
	difficulty_index = (difficulty_index + 1) % difficulty_names.size()
	difficulty = difficulty_names[difficulty_index]
	speed_multiplier = [0.72, 0.85, 1.0, 1.28][difficulty_index]
	_refresh_ui()
	_save_settings()

func _toggle_settings() -> void:
	settings_box.visible = not settings_box.visible

func _save_settings() -> void:
	settings_file.set_value("settings", "difficulty_index", difficulty_index)
	settings_file.set_value("settings", "muted", muted)
	settings_file.set_value("settings", "vibration_enabled", vibration_enabled)
	settings_file.set_value("settings", "touch_controls_enabled", touch_controls_enabled)
	settings_file.set_value("settings", "gyro_enabled", gyro_enabled)
	settings_file.set_value("settings", "very_easy_infinite", very_easy_infinite)
	settings_file.save("user://dodge_settings.cfg")

func _save_progress() -> void:
	var wall_num := int(walls[current_wall_index].get("num", next_wall_number)) if current_wall_index < walls.size() else next_wall_number
	settings_file.set_value("progress", "wall_num", wall_num)
	settings_file.set_value("progress", "dodged", dodged)
	settings_file.set_value("progress", "hits", hits)
	settings_file.set_value("progress", "lives", lives)
	settings_file.set_value("records", "best_wall", best_wall)
	settings_file.save("user://dodge_settings.cfg")

func _load_settings() -> void:
	settings_file.load("user://dodge_settings.cfg")
	difficulty_index = clampi(int(settings_file.get_value("settings", "difficulty_index", 2)), 0, 3)
	difficulty = difficulty_names[difficulty_index]
	speed_multiplier = [0.72, 0.85, 1.0, 1.28][difficulty_index]
	muted = bool(settings_file.get_value("settings", "muted", false))
	vibration_enabled = bool(settings_file.get_value("settings", "vibration_enabled", true))
	touch_controls_enabled = bool(settings_file.get_value("settings", "touch_controls_enabled", true))
	gyro_enabled = bool(settings_file.get_value("settings", "gyro_enabled", false))
	very_easy_infinite = bool(settings_file.get_value("settings", "very_easy_infinite", false))
	best_wall = int(settings_file.get_value("records", "best_wall", 0))

func get_visual_state() -> Dictionary:
	return {
		"camera_mode": "first_person",
		"visible_player_model": false,
		"projection": "perspective",
		"camera_x": camera_x,
		"camera_y": camera_y,
		"camera_tilt": camera_tilt,
		"wall_count": walls.size(),
		"current_wall_index": current_wall_index,
		"game_state": game_state
	}
