extends Node3D

const PatternCatalogScript = preload("res://scripts/pattern_catalog.gd")
const ObstacleScript = preload("res://scripts/obstacle_3d.gd")

const PLAYER_Z := 2.2
const LANES := {"left": -1.35, "center": 0.0, "right": 1.35}

var catalog: PatternCatalog
var player: Node3D
var player_mesh: MeshInstance3D
var camera: Camera3D
var obstacle_root: Node3D
var active_obstacles: Array[Node3D] = []
var ui_layer: CanvasLayer
var menu_panel: PanelContainer
var pause_panel: PanelContainer
var result_panel: PanelContainer
var hud_panel: PanelContainer
var touch_controls: HBoxContainer
var status_label: Label
var hint_label: Label
var lives_label: Label
var progress_label: Label
var phase_label: Label
var action_label: Label
var settings_box: VBoxContainer
var start_button: Button
var continue_button: Button
var difficulty_button: Button

var game_state := "menu"
var difficulty := "normal"
var difficulty_names := ["very_easy", "easy", "normal", "insane"]
var difficulty_index := 2
var speed_multiplier := 1.0
var current_action := "center"
var jump_timer := 0.0
var elapsed := 0.0
var world_speed := 8.0
var next_wall_number := 1
var passed_walls := 0
var best_wall := 0
var hits := 0
var lives := 4
var very_easy_infinite := false
var muted := false
var vibration_enabled := true
var touch_controls_enabled := true
var gyro_enabled := false
var last_phase_id := 0
var spawn_gap := 12.0
var save_data := ConfigFile.new()
var sample_player: AudioStreamPlayer
var sample_playback: AudioStreamGeneratorPlayback
var audio_phase := 0.0
var beat_timer := 0.0
var swipe_start := Vector2.ZERO
var swipe_active := false
var _ui_message := ""

func _ready() -> void:
	catalog = PatternCatalogScript.new()
	_load_save()
	_build_world()
	_build_player()
	_build_camera()
	_build_particles()
	_build_ui()
	_update_difficulty()
	_show_menu()
	set_process(true)

func _build_world() -> void:
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#070c17")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#52647c")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.environment = env
	add_child(environment)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-48.0, -25.0, 0.0)
	key_light.light_color = Color("#d5e5ff")
	key_light.light_energy = 0.72
	key_light.shadow_enabled = true
	add_child(key_light)

	obstacle_root = Node3D.new()
	obstacle_root.name = "Obstacles"
	add_child(obstacle_root)

	_add_box(self, Vector3(0, -0.22, -48), Vector3(8.2, 0.42, 150), Color("#1b2533"), 0.4, 0.55)
	_add_box(self, Vector3(-4.05, 1.9, -48), Vector3(0.3, 4.4, 150), Color("#263648"), 0.72, 0.38)
	_add_box(self, Vector3(4.05, 1.9, -48), Vector3(0.3, 4.4, 150), Color("#263648"), 0.72, 0.38)
	_add_box(self, Vector3(0, 4.15, -48), Vector3(8.2, 0.26, 150), Color("#111b2a"), 0.5, 0.62)

	for i in range(19):
		var z := 2.0 - float(i) * 8.0
		for side in [-1.0, 1.0]:
			_add_box(self, Vector3(side * 3.55, 2.15, z), Vector3(0.55, 3.9, 0.72), Color("#34465a"), 0.72, 0.32)
			_add_box(self, Vector3(side * 3.55, 3.98, z), Vector3(0.72, 0.12, 0.82), Color("#ff9b32"), 0.28, 0.28, true)
		_add_box(self, Vector3(0, -0.005, z), Vector3(7.65, 0.035, 0.1), Color("#43566a"), 0.32, 0.65)

	_add_box(self, Vector3(-1.35, -0.005, -1.0), Vector3(0.035, 0.025, 145), Color("#3f5968"), 0.3, 0.7, true)
	_add_box(self, Vector3(1.35, -0.005, -1.0), Vector3(0.035, 0.025, 145), Color("#3f5968"), 0.3, 0.7, true)
	_add_box(self, Vector3(-3.35, -0.005, -48), Vector3(0.24, 0.045, 150), Color("#a83b16"), 0.18, 0.3, true)
	_add_box(self, Vector3(3.35, -0.005, -48), Vector3(0.24, 0.045, 150), Color("#a83b16"), 0.18, 0.3, true)
	for i in range(19):
		if i % 3 == 0:
			var torch_z := 2.0 - float(i) * 8.0
			_build_torch(Vector3(-3.48, 2.6, torch_z), -1.0)
			_build_torch(Vector3(3.48, 2.6, torch_z - 4.0), 1.0)


func _build_torch(position: Vector3, side: float) -> void:
	_add_box(self, position + Vector3(-side * 0.16, -0.22, 0.2), Vector3(0.22, 0.48, 0.32), Color("#202a38"), 0.8, 0.35)
	_add_box(self, position + Vector3(-side * 0.16, -0.43, 0.2), Vector3(0.34, 0.08, 0.38), Color("#a96a2d"), 0.72, 0.3)
	var flame := MeshInstance3D.new()
	var flame_mesh := SphereMesh.new()
	flame_mesh.radius = 0.2
	flame_mesh.height = 0.58
	flame.mesh = flame_mesh
	flame.position = position + Vector3(-side * 0.16, 0.16, 0.28)
	flame.scale = Vector3(0.65, 1.25, 0.65)
	flame.material_override = _make_material(Color("#ff7929"), 0.05, 0.18, true)
	add_child(flame)
	var core := MeshInstance3D.new()
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.11
	core_mesh.height = 0.3
	core.mesh = core_mesh
	core.position = flame.position + Vector3(0, -0.06, 0.04)
	core.material_override = _make_material(Color("#fff0a1"), 0.0, 0.18, true)
	add_child(core)
	var light := OmniLight3D.new()
	light.position = flame.position
	light.light_color = Color("#ff8a38")
	light.light_energy = 1.45
	light.omni_range = 7.0
	light.shadow_enabled = false
	add_child(light)

func _build_player() -> void:
	player = Node3D.new()
	player.name = "Runner"
	player.position = Vector3(0, 0, PLAYER_Z)
	add_child(player)

	var torso := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.34
	capsule.height = 1.5
	torso.mesh = capsule
	torso.position.y = 1.05
	torso.material_override = _make_material(Color("#e1e8f0"), 0.65, 0.25)
	player.add_child(torso)
	player_mesh = torso

	var helmet := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.29
	sphere.height = 0.58
	helmet.mesh = sphere
	helmet.position = Vector3(0, 1.9, 0.02)
	helmet.material_override = _make_material(Color("#f0a632"), 0.72, 0.22, true)
	player.add_child(helmet)

	var visor := MeshInstance3D.new()
	var visor_mesh := BoxMesh.new()
	visor_mesh.size = Vector3(0.38, 0.13, 0.11)
	visor.mesh = visor_mesh
	visor.position = Vector3(0, 1.93, -0.245)
	visor.material_override = _make_material(Color("#35d7ef"), 0.35, 0.16, true)
	player.add_child(visor)

	for side in [-1.0, 1.0]:
		var boot := MeshInstance3D.new()
		var boot_mesh := BoxMesh.new()
		boot_mesh.size = Vector3(0.23, 0.32, 0.38)
		boot.mesh = boot_mesh
		boot.position = Vector3(side * 0.19, 0.2, -0.035)
		boot.material_override = _make_material(Color("#2b394a"), 0.8, 0.34)
		player.add_child(boot)

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.position = Vector3(0, 4.3, 8.8)
	camera.fov = 68.0
	add_child(camera)
	camera.current = true
	camera.look_at(Vector3(0, 1.15, -8.0), Vector3.UP)

func _build_particles() -> void:
	for side in [-1.0, 1.0]:
		var embers := CPUParticles3D.new()
		embers.position = Vector3(side * 3.15, 1.2, -12.0)
		embers.amount = 28
		embers.lifetime = 2.4
		embers.emitting = true
		embers.direction = Vector3(-side * 0.2, 0.55, 0.2)
		embers.spread = 52.0
		embers.initial_velocity_min = 0.25
		embers.initial_velocity_max = 1.25
		embers.gravity = Vector3(0, 0.18, 0)
		embers.scale_amount_min = 0.025
		embers.scale_amount_max = 0.07
		embers.color = Color("#ff9d31")
		var particle_mesh := SphereMesh.new()
		particle_mesh.radius = 0.045
		particle_mesh.height = 0.09
		embers.mesh = particle_mesh
		add_child(embers)

	sample_player = AudioStreamPlayer.new()
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = 22050.0
	generator.buffer_length = 0.18
	sample_player.stream = generator
	add_child(sample_player)
	sample_player.play()
	sample_playback = sample_player.get_stream_playback() as AudioStreamGeneratorPlayback


func _spawn_impact_burst() -> void:
	var burst := CPUParticles3D.new()
	burst.name = "ImpactBurst"
	burst.position = player.position + Vector3(0, 1.15, -0.35)
	burst.amount = 26
	burst.lifetime = 0.62
	burst.one_shot = true
	burst.explosiveness = 0.92
	burst.direction = Vector3(0.0, 0.6, -0.3)
	burst.spread = 180.0
	burst.initial_velocity_min = 1.8
	burst.initial_velocity_max = 5.8
	burst.gravity = Vector3(0, -5.5, 0)
	burst.scale_amount_min = 0.025
	burst.scale_amount_max = 0.085
	burst.color = Color("#ff9d31")
	var spark_mesh := SphereMesh.new()
	spark_mesh.radius = 0.045
	spark_mesh.height = 0.09
	burst.mesh = spark_mesh
	add_child(burst)
	burst.emitting = true
	get_tree().create_timer(1.2).timeout.connect(burst.queue_free)

func _spawn_confetti() -> void:
	var colors := [Color("#ffcf45"), Color("#ff6737"), Color("#44d4ff"), Color("#d878ff"), Color("#7df2a5")]
	for color in colors:
		var confetti := CPUParticles3D.new()
		confetti.name = "VictoryConfetti"
		confetti.position = player.position + Vector3(0, 1.7, -0.8)
		confetti.amount = 34
		confetti.lifetime = 2.0
		confetti.one_shot = true
		confetti.explosiveness = 0.88
		confetti.direction = Vector3(0, 1, 0)
		confetti.spread = 180.0
		confetti.initial_velocity_min = 1.8
		confetti.initial_velocity_max = 4.8
		confetti.gravity = Vector3(0, -3.2, 0)
		confetti.scale_amount_min = 0.04
		confetti.scale_amount_max = 0.12
		confetti.color = color
		var paper_mesh := BoxMesh.new()
		paper_mesh.size = Vector3(0.12, 0.08, 0.025)
		confetti.mesh = paper_mesh
		add_child(confetti)
		confetti.emitting = true
		get_tree().create_timer(2.6).timeout.connect(confetti.queue_free)

func _make_material(color: Color, metallic: float, roughness: float, emissive: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if emissive:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 1.6
	return material

func _add_box(parent: Node3D, position: Vector3, size: Vector3, color: Color, metallic: float, roughness: float, emissive: bool = false) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = position
	instance.material_override = _make_material(color, metallic, roughness, emissive)
	parent.add_child(instance)

func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 10
	ui_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(root)

	hud_panel = _make_panel(root, Vector2(18, 18), Vector2(470, 142))
	var hud_box := VBoxContainer.new()
	hud_box.add_theme_constant_override("separation", 3)
	hud_panel.add_child(hud_box)
	phase_label = _make_label("FASE 1 · CORREDOR", 20, Color("#ffc04b"))
	hud_box.add_child(phase_label)
	status_label = _make_label("PAREDES 0 / 50", 18, Color.WHITE)
	hud_box.add_child(status_label)
	progress_label = _make_label("RECORDE 0", 15, Color("#a9c5dc"))
	hud_box.add_child(progress_label)
	lives_label = _make_label("VIDAS ♥ ♥ ♥ ♥", 17, Color("#ff7b7b"))
	hud_box.add_child(lives_label)

	var pause := _make_button(root, "Ⅱ", Vector2(0, 22), Vector2(94, 68))
	pause.anchor_left = 1.0
	pause.anchor_right = 1.0
	pause.offset_left = -112
	pause.offset_right = -18
	pause.pressed.connect(_toggle_pause)

	hint_label = _make_label("DESVIE DOS OBSTÁCULOS", 21, Color("#ffe29a"))
	hint_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hint_label.position = Vector2(-210, 168)
	hint_label.size = Vector2(420, 44)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(hint_label)

	action_label = _make_label("TOQUE NOS CONTROLES PARA DESVIAR", 15, Color("#c5d6e8"))
	action_label.anchor_left = 0.0
	action_label.anchor_right = 1.0
	action_label.anchor_top = 1.0
	action_label.anchor_bottom = 1.0
	action_label.offset_top = -158
	action_label.offset_bottom = -126
	action_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(action_label)

	touch_controls = HBoxContainer.new()
	touch_controls.anchor_left = 0.0
	touch_controls.anchor_right = 1.0
	touch_controls.anchor_top = 1.0
	touch_controls.anchor_bottom = 1.0
	touch_controls.offset_left = 12
	touch_controls.offset_right = -12
	touch_controls.offset_top = -116
	touch_controls.offset_bottom = -18
	touch_controls.add_theme_constant_override("separation", 8)
	root.add_child(touch_controls)
	_add_action_button("ESQ.", "left")
	_add_action_button("DIR.", "right")
	_add_action_button("PULAR", "jump")
	_add_action_button("ABAIXAR", "duck")

	menu_panel = _make_center_panel(root)
	var menu_box := VBoxContainer.new()
	menu_box.add_theme_constant_override("separation", 12)
	menu_panel.add_child(menu_box)
	var title := _make_label("DODGE THE\nINFINITE WALLS", 34, Color("#ffc04b"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(title)
	var subtitle := _make_label("CORREDOR 3D · DESVIE · SOBREVIVA", 13, Color("#a9c5dc"))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(subtitle)
	start_button = _make_button(menu_box, "▶  INICIAR JOGO", Vector2.ZERO, Vector2(0, 64))
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_button.pressed.connect(start_game)
	continue_button = _make_button(menu_box, "CONTINUAR", Vector2.ZERO, Vector2(0, 58))
	continue_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	continue_button.pressed.connect(continue_game)
	difficulty_button = _make_button(menu_box, "DIFICULDADE: NORMAL", Vector2.ZERO, Vector2(0, 54))
	difficulty_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	difficulty_button.pressed.connect(_cycle_difficulty)
	var settings_button := _make_button(menu_box, "CONFIGURAÇÕES", Vector2.ZERO, Vector2(0, 52))
	settings_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_button.pressed.connect(_toggle_settings)

	settings_box = VBoxContainer.new()
	settings_box.visible = false
	settings_box.add_theme_constant_override("separation", 6)
	menu_box.add_child(settings_box)
	var sensor_toggle := CheckButton.new()
	sensor_toggle.text = "Inclinar aparelho (acelerômetro)"
	sensor_toggle.button_pressed = gyro_enabled
	sensor_toggle.toggled.connect(func(value: bool): gyro_enabled = value; _save_settings())
	settings_box.add_child(sensor_toggle)
	var infinite_toggle := CheckButton.new()
	infinite_toggle.text = "Modo infinito no Muito Fácil"
	infinite_toggle.button_pressed = very_easy_infinite
	infinite_toggle.toggled.connect(func(value: bool): very_easy_infinite = value; _save_settings())
	settings_box.add_child(infinite_toggle)
	var vibration_toggle := CheckButton.new()
	vibration_toggle.text = "Vibração"
	vibration_toggle.button_pressed = vibration_enabled
	vibration_toggle.toggled.connect(func(value: bool): vibration_enabled = value; _save_settings())
	settings_box.add_child(vibration_toggle)
	var touch_toggle := CheckButton.new()
	touch_toggle.text = "Controles na tela"
	touch_toggle.button_pressed = touch_controls_enabled
	touch_toggle.toggled.connect(func(value: bool):
		touch_controls_enabled = value
		touch_controls.visible = value
		_save_settings()
	)
	settings_box.add_child(touch_toggle)
	var sound_toggle := CheckButton.new()
	sound_toggle.text = "Efeitos sonoros"
	sound_toggle.button_pressed = not muted
	sound_toggle.toggled.connect(func(value: bool): muted = not value; _save_settings())
	settings_box.add_child(sound_toggle)

	pause_panel = _make_center_panel(root)
	var pause_box := VBoxContainer.new()
	pause_box.add_theme_constant_override("separation", 12)
	pause_panel.add_child(pause_box)
	var pause_title := _make_label("JOGO PAUSADO", 30, Color("#ffc04b"))
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_box.add_child(pause_title)
	var resume := _make_button(pause_box, "CONTINUAR", Vector2.ZERO, Vector2(0, 60))
	resume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resume.pressed.connect(_resume_game)
	var pause_menu := _make_button(pause_box, "VOLTAR AO MENU", Vector2.ZERO, Vector2(0, 56))
	pause_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pause_menu.pressed.connect(_show_menu)

	result_panel = _make_center_panel(root)
	var result_box := VBoxContainer.new()
	result_box.add_theme_constant_override("separation", 12)
	result_panel.add_child(result_box)
	var result_title := _make_label("FIM DE JOGO", 32, Color("#ffc04b"))
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_box.add_child(result_title)
	var restart := _make_button(result_box, "JOGAR NOVAMENTE", Vector2.ZERO, Vector2(0, 60))
	restart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart.pressed.connect(start_game)
	var result_menu := _make_button(result_box, "MENU PRINCIPAL", Vector2.ZERO, Vector2(0, 56))
	result_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result_menu.pressed.connect(_show_menu)

	_set_overlay_visibility(true, false, false)
	hud_panel.visible = false
	touch_controls.visible = false
	hint_label.visible = false
	action_label.visible = false

func _make_center_panel(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -275
	panel.offset_right = 275
	panel.offset_top = -310
	panel.offset_bottom = 310
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.045, 0.075, 0.96)
	style.border_color = Color("#f3a83a")
	style.set_border_width_all(2)
	style.set_corner_radius_all(24)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 26
	style.content_margin_bottom = 26
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel

func _make_panel(parent: Control, position: Vector2, size: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.position = position
	panel.size = size
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.04, 0.07, 0.78)
	style.border_color = Color(0.35, 0.54, 0.69, 0.45)
	style.set_border_width_all(1)
	style.set_corner_radius_all(14)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel

func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _make_button(parent: Control, text: String, position: Vector2, size: Vector2) -> Button:
	var button := Button.new()
	button.text = text
	button.position = position
	button.custom_minimum_size = size
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", Color("#f4f7fb"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#1d3047")
	normal.border_color = Color("#52728c")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(13)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	var hover := normal.duplicate()
	hover.bg_color = Color("#294965")
	var pressed := normal.duplicate()
	pressed.bg_color = Color("#a35e1e")
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	parent.add_child(button)
	return button

func _add_action_button(text: String, action: String) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 84)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 17)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#1c3149")
	normal.border_color = Color("#6586a0")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(18)
	var down := normal.duplicate()
	down.bg_color = Color("#b86d24")
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("pressed", down)
	button.button_down.connect(func(): _set_action(action))
	touch_controls.add_child(button)

func _set_overlay_visibility(menu: bool, pause: bool, result: bool) -> void:
	menu_panel.visible = menu
	pause_panel.visible = pause
	result_panel.visible = result

func _show_menu() -> void:
	game_state = "menu"
	_set_overlay_visibility(true, false, false)
	menu_panel.visible = true
	hud_panel.visible = false
	touch_controls.visible = false
	hint_label.visible = false
	action_label.visible = false
	get_tree().paused = false
	_refresh_menu()

func _refresh_menu() -> void:
	var saved_wall := int(save_data.get_value("progress", "wall_num", 1))
	continue_button.visible = saved_wall > 1
	difficulty_button.text = "DIFICULDADE: " + ["MUITO FÁCIL", "FÁCIL", "NORMAL", "INSANO"][difficulty_index]
	start_button.grab_focus()

func _cycle_difficulty() -> void:
	difficulty_index = (difficulty_index + 1) % difficulty_names.size()
	difficulty = difficulty_names[difficulty_index]
	_update_difficulty()
	_refresh_menu()
	_save_settings()

func _update_difficulty() -> void:
	difficulty = difficulty_names[difficulty_index]
	speed_multiplier = [0.72, 0.85, 1.0, 1.28][difficulty_index]
	if difficulty_index == 0:
		lives = 999
	elif lives > 4 or lives <= 0:
		lives = 4

func _toggle_settings() -> void:
	settings_box.visible = not settings_box.visible

func start_game() -> void:
	get_tree().paused = false
	game_state = "playing"
	elapsed = 0.0
	passed_walls = 0
	next_wall_number = 1
	hits = 0
	lives = 999 if difficulty == "very_easy" else catalog.get_lives()
	current_action = "center"
	jump_timer = 0.0
	last_phase_id = 0
	_clear_obstacles()
	player.position = Vector3(0, 0, PLAYER_Z)
	_spawn_initial_obstacles()
	_set_overlay_visibility(false, false, false)
	menu_panel.visible = false
	result_panel.visible = false
	pause_panel.visible = false
	hud_panel.visible = true
	touch_controls.visible = touch_controls_enabled
	hint_label.visible = true
	action_label.visible = true
	_update_hud()
	_save_progress()

func continue_game() -> void:
	# Captura o progresso antes de start_game(), que inicializa e salva uma partida nova.
	var wall_num := int(save_data.get_value("progress", "wall_num", 1))
	var saved_passed := int(save_data.get_value("progress", "passed", maxi(0, wall_num - 1)))
	var saved_hits := int(save_data.get_value("progress", "hits", 0))
	var saved_lives := int(save_data.get_value("progress", "lives", catalog.get_lives()))
	if wall_num <= 1:
		start_game()
		return

	start_game()
	next_wall_number = wall_num
	passed_walls = saved_passed
	hits = saved_hits
	lives = 999 if difficulty == "very_easy" else saved_lives
	_clear_obstacles()
	_spawn_initial_obstacles()
	_update_hud()
	_save_progress()

func _spawn_initial_obstacles() -> void:
	var z := -20.0
	for i in range(9):
		_spawn_wall_at(z)
		var def := catalog.create_wall(next_wall_number - 1)
		var phase: Dictionary = def.get("phase", {})
		z -= float(phase.get("spacing", 4.1)) * 3.0

func _spawn_wall_at(z: float) -> void:
	var definition := catalog.create_wall(next_wall_number)
	if definition.is_empty():
		return
	var phase: Dictionary = definition.get("phase", {})
	var node := Node3D.new()
	node.set_script(ObstacleScript)
	node.call("setup", definition)
	node.position = Vector3(0, 0, z)
	obstacle_root.add_child(node)
	active_obstacles.append(node)
	next_wall_number += 1

func _clear_obstacles() -> void:
	for obstacle_node in active_obstacles:
		if is_instance_valid(obstacle_node):
			obstacle_node.queue_free()
	active_obstacles.clear()

func _set_action(action: String) -> void:
	if game_state != "playing":
		return
	if action not in ["left", "right", "jump", "duck"]:
		return
	if current_action == action:
		return
	current_action = action
	if action == "jump":
		jump_timer = 0.78
		player.position.y = 0.65
	elif action == "duck":
		player.scale.y = 0.55
		player.position.y = -0.02
	else:
		player.scale.y = 1.0
		player.position.y = 0.0
	_play_tone(640.0 if action == "jump" else 390.0, 0.045, 0.11)

func _reset_action() -> void:
	current_action = "center"
	jump_timer = 0.0
	player.scale.y = 1.0
	player.position.y = 0.0

func _toggle_pause() -> void:
	if game_state == "playing":
		game_state = "paused"
		pause_panel.visible = true
		get_tree().paused = true

func _resume_game() -> void:
	game_state = "playing"
	pause_panel.visible = false
	get_tree().paused = false

func _finish_game(victory: bool) -> void:
	game_state = "victory" if victory else "game_over"
	if passed_walls > best_wall:
		best_wall = passed_walls
		save_data.set_value("records", "best_wall", best_wall)
	_save_progress()
	_set_overlay_visibility(false, false, true)
	hud_panel.visible = false
	touch_controls.visible = false
	hint_label.visible = false
	action_label.visible = false
	var result_title: Label = result_panel.get_child(0).get_child(0)
	result_title.text = "VOCÊ VENCEU!" if victory else "GAME OVER"
	result_title.add_theme_color_override("font_color", Color("#8bf0ae") if victory else Color("#ff7777"))
	for child in result_panel.get_child(0).get_children():
		if child is Label and child != result_title and child.text.begins_with("Paredes desviadas:"):
			child.queue_free()
	var result_stats := Label.new()
	result_stats.text = "Paredes desviadas: %d\nErros: %d\nRecorde: %d" % [passed_walls, hits, best_wall]
	result_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_stats.add_theme_font_size_override("font_size", 17)
	result_panel.get_child(0).add_child(result_stats)
	_play_tone(880.0 if victory else 150.0, 0.24, 0.18)
	if victory:
		_spawn_confetti()

func _resolve_obstacle(obstacle_node: Node3D) -> void:
	if bool(obstacle_node.get("resolved")):
		return
	obstacle_node.set("resolved", true)
	var required := str(obstacle_node.get("safe_action"))
	var success := current_action == required
	if required == "jump":
		success = current_action == "jump" and jump_timer > 0.0
	elif required == "duck":
		success = current_action == "duck"
	elif required in ["left", "right"]:
		success = current_action == required
	if success:
		passed_walls += 1
		_play_tone(760.0, 0.06, 0.08)
	else:
		hits += 1
		if difficulty != "very_easy":
			lives -= 1
		_spawn_impact_burst()
		if vibration_enabled:
			Input.vibrate_handheld(55)
		_play_tone(110.0, 0.16, 0.16)
		if lives <= 0:
			_finish_game(false)
			return
	_reset_action()
	_update_hud()
	_save_progress()
	if difficulty == "very_easy" and passed_walls >= catalog.get_base_wall_count() and not very_easy_infinite:
		_finish_game(true)

func _process(delta: float) -> void:
	if game_state != "playing":
		return
	elapsed += delta
	if jump_timer > 0.0:
		jump_timer = maxf(0.0, jump_timer - delta)
		if jump_timer == 0.0 and current_action == "jump":
			_reset_action()
	if gyro_enabled:
		_read_motion_sensor()
	_update_player(delta)
	var phase := catalog.get_phase_for_wall(_get_next_unresolved_wall_number())
	var phase_id := int(phase.get("id", 1))
	if phase_id != last_phase_id:
		last_phase_id = phase_id
		phase_label.text = str(phase.get("bannerTop", "FASE"))
		hint_label.text = str(phase.get("bannerMain", "DESVIE!"))
		hint_label.add_theme_color_override("font_color", Color.from_string(str(phase.get("color", "#ffc04b")), Color("#ffc04b")))
	var bpm := float(phase.get("bpm", 122))
	beat_timer += delta
	if beat_timer >= 60.0 / bpm:
		beat_timer = fmod(beat_timer, 60.0 / bpm)
		var bass_notes := [82.41, 98.0, 110.0, 73.42]
		_play_tone(bass_notes[(maxi(1, int(phase.get("id", 1))) - 1) % bass_notes.size()], 0.055, 0.055)
	world_speed = float(phase.get("speed", 2.5)) * 3.0 * speed_multiplier
	spawn_gap = float(phase.get("spacing", 4.1)) * 3.0
	for obstacle_node in active_obstacles.duplicate():
		if not is_instance_valid(obstacle_node):
			active_obstacles.erase(obstacle_node)
			continue
		obstacle_node.position.z += world_speed * delta
		obstacle_node.call("update_sliding", elapsed)
		if not bool(obstacle_node.get("resolved")) and obstacle_node.position.z >= PLAYER_Z - 0.55:
			_resolve_obstacle(obstacle_node)
		if obstacle_node.position.z > PLAYER_Z + 6.0:
			active_obstacles.erase(obstacle_node)
			var farthest_z := -20.0
			for other in active_obstacles:
				farthest_z = minf(farthest_z, other.position.z)
			obstacle_node.queue_free()
			_spawn_wall_at(farthest_z - spawn_gap)
	if game_state != "playing":
		return
	_update_camera(delta)
	_update_hud()

func _update_player(delta: float) -> void:
	var target_x := float(LANES.get(current_action, 0.0))
	player.position.x = lerpf(player.position.x, target_x, minf(1.0, delta * 13.0))
	if current_action == "duck":
		player_mesh.scale.y = 0.62
	else:
		player_mesh.scale.y = 1.0
	player.rotation.z = lerpf(player.rotation.z, -0.08 if current_action == "left" else (0.08 if current_action == "right" else 0.0), delta * 6.0)

func _update_camera(delta: float) -> void:
	var target := Vector3(player.position.x * 0.22, 4.3, 8.8)
	camera.position = camera.position.lerp(target, minf(1.0, delta * 2.8))
	camera.look_at(Vector3(player.position.x * 0.1, 1.15, -8.0), Vector3.UP)

func _read_motion_sensor() -> void:
	var acceleration := Input.get_accelerometer()
	if acceleration == Vector3.ZERO:
		return
	if acceleration.x < -2.6:
		_set_action("left")
	elif acceleration.x > 2.6:
		_set_action("right")
	elif acceleration.y > 8.0:
		_set_action("duck")

func _update_hud() -> void:
	if not is_instance_valid(status_label):
		return
	status_label.text = "PAREDES %d / %s" % [passed_walls, "∞" if _get_next_unresolved_wall_number() > 50 else "50"]
	progress_label.text = "RECORDE %d  ·  ERROS %d" % [best_wall, hits]
	lives_label.text = "VIDAS ∞" if difficulty == "very_easy" else ("VIDAS " + "♥ ".repeat(maxi(0, lives)))
	action_label.text = "AÇÃO: " + {"center":"CENTRO","left":"ESQUERDA","right":"DIREITA","jump":"PULO","duck":"ABAIXAR"}.get(current_action, "CENTRO")

func _save_settings() -> void:
	save_data.set_value("settings", "difficulty_index", difficulty_index)
	save_data.set_value("settings", "muted", muted)
	save_data.set_value("settings", "vibration_enabled", vibration_enabled)
	save_data.set_value("settings", "touch_controls_enabled", touch_controls_enabled)
	save_data.set_value("settings", "gyro_enabled", gyro_enabled)
	save_data.set_value("settings", "very_easy_infinite", very_easy_infinite)
	save_data.save("user://dodge_settings.cfg")

func _get_next_unresolved_wall_number() -> int:
	# O número de paredes desviadas não avança quando há uma colisão.
	# A continuação deve guardar a próxima parede real, não passed_walls + 1.
	for obstacle_node in active_obstacles:
		if is_instance_valid(obstacle_node) and not bool(obstacle_node.get("resolved")):
			return int(obstacle_node.get("wall_number"))
	return next_wall_number

func _save_progress() -> void:
	save_data.set_value("progress", "wall_num", _get_next_unresolved_wall_number())
	save_data.set_value("progress", "passed", passed_walls)
	save_data.set_value("progress", "hits", hits)
	save_data.set_value("progress", "lives", lives)
	save_data.set_value("records", "best_wall", best_wall)
	save_data.save("user://dodge_settings.cfg")

func _load_save() -> void:
	save_data.load("user://dodge_settings.cfg")
	difficulty_index = clampi(int(save_data.get_value("settings", "difficulty_index", 2)), 0, 3)
	difficulty = difficulty_names[difficulty_index]
	muted = bool(save_data.get_value("settings", "muted", false))
	vibration_enabled = bool(save_data.get_value("settings", "vibration_enabled", true))
	touch_controls_enabled = bool(save_data.get_value("settings", "touch_controls_enabled", true))
	gyro_enabled = bool(save_data.get_value("settings", "gyro_enabled", false))
	very_easy_infinite = bool(save_data.get_value("settings", "very_easy_infinite", false))
	best_wall = int(save_data.get_value("records", "best_wall", 0))

func _play_tone(frequency: float, duration: float, volume: float) -> void:
	if muted or sample_playback == null:
		return
	var frames := int(22050.0 * duration)
	for i in range(frames):
		var envelope := 1.0 - float(i) / maxf(1.0, float(frames))
		var value := sin(audio_phase) * volume * envelope
		audio_phase += TAU * frequency / 22050.0
		if not sample_playback.can_push_buffer(1):
			break
		sample_playback.push_frame(Vector2(value, value))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT, KEY_A: _set_action("left")
			KEY_RIGHT, KEY_D: _set_action("right")
			KEY_UP, KEY_W, KEY_SPACE: _set_action("jump")
			KEY_DOWN, KEY_S: _set_action("duck")
			KEY_ESCAPE: _toggle_pause()
	if event is InputEventScreenTouch:
		if event.pressed:
			swipe_start = event.position
			swipe_active = true
		elif swipe_active:
			var touch_delta: Vector2 = event.position - swipe_start
			if touch_delta.length() > 36.0:
				if absf(touch_delta.x) > absf(touch_delta.y):
					_set_action("left" if touch_delta.x < 0.0 else "right")
				else:
					_set_action("jump" if touch_delta.y < 0.0 else "duck")
			swipe_active = false
	if event is InputEventScreenDrag and swipe_active:
		var drag_delta: Vector2 = event.position - swipe_start
		if drag_delta.length() > 58.0:
			if absf(drag_delta.x) > absf(drag_delta.y):
				_set_action("left" if drag_delta.x < 0.0 else "right")
			else:
				_set_action("jump" if drag_delta.y < 0.0 else "duck")
			swipe_active = false
