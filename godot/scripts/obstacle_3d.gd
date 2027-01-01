extends Node3D
class_name Obstacle3D

var wall_number: int = 1
var kind: String = "totem"
var safe_action: String = "left"
var slides: bool = false
var slide_speed: float = 3.3
var slide_phase: float = 0.0
var phase_color: Color = Color("#ff9d1c")
var resolved: bool = false
var _saw: MeshInstance3D

const LANES := [-1.35, 0.0, 1.35]

func setup(definition: Dictionary) -> void:
	wall_number = int(definition.get("num", 1))
	kind = str(definition.get("kind", "totem"))
	safe_action = str(definition.get("hole", "left"))
	slides = bool(definition.get("slides", false))
	slide_speed = float(definition.get("slide_speed", 3.3))
	slide_phase = float(definition.get("slide_phase", 0.0))
	var phase: Dictionary = definition.get("phase", {})
	phase_color = Color.from_string(str(phase.get("crack", "#ff9d1c")), Color("#ff9d1c"))
	_rebuild()

func update_sliding(elapsed: float) -> void:
	if not slides:
		return
	var new_action := "left" if sin(elapsed * slide_speed + slide_phase) >= 0.0 else "right"
	if new_action != safe_action:
		safe_action = new_action
		_rebuild()

func _rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_saw = null

	if safe_action == "jump":
		_build_low_hazard()
	elif safe_action == "duck":
		_build_high_hazard()
	else:
		_build_lane_hazards()

func _build_lane_hazards() -> void:
	var safe_x := -1.35 if safe_action == "left" else 1.35
	for lane_x in LANES:
		if is_equal_approx(lane_x, safe_x):
			continue
		match kind:
			"spikes_side":
				_add_spike_wall(lane_x, false)
			"laser", "low_laser":
				_add_laser_gate(lane_x, 1.2)
			"saw_slide":
				_add_totem(lane_x)
				_add_saw(lane_x)
			_:
				_add_totem(lane_x)

func _build_low_hazard() -> void:
	for lane_x in LANES:
		if kind == "low_laser":
			_add_laser_gate(lane_x, 0.36)
		elif kind == "low_totem":
			_add_box(Vector3(lane_x, 0.38, 0), Vector3(0.92, 0.72, 1.05), Color("#5d6675"), 0.78, 0.42)
			_add_warning_strip(lane_x, 0.78)
		else:
			_add_spike_wall(lane_x, true)

func _build_high_hazard() -> void:
	_add_box(Vector3(0, 2.1, 0), Vector3(5.0, 0.46, 1.1), Color("#293747"), 0.82, 0.34)
	for lane_x in LANES:
		for i in range(3):
			_add_cone(Vector3(lane_x + (i - 1) * 0.23, 1.88, 0), Vector3(0.16, 0.42, 0.2), phase_color, true)

func _add_totem(x: float) -> void:
	var body_color := Color("#303947")
	_add_box(Vector3(x, 1.32, 0), Vector3(0.98, 2.64, 0.98), body_color, 0.38, 0.62)
	_add_box(Vector3(x, 2.68, 0.0), Vector3(1.04, 0.13, 1.04), phase_color, 0.52, 0.24, true)
	_add_box(Vector3(x, 0.13, 0), Vector3(1.06, 0.2, 1.04), Color("#111a25"), 0.86, 0.28)
	_add_box(Vector3(x, 1.35, 0.505), Vector3(0.78, 1.72, 0.055), Color("#18202b"), 0.7, 0.3)
	_add_box(Vector3(x, 1.35, 0.54), Vector3(0.68, 1.56, 0.035), Color("#4a2530"), 0.42, 0.34)

	# Rosto 3D do monstro, inspirado na face desenhada no obstáculo original.
	for side in [-1.0, 1.0]:
		var eye_x := x + side * 0.19
		_add_sphere(Vector3(eye_x, 1.73, 0.585), Vector3(0.155, 0.19, 0.07), Color("#0b1018"), 0.3, 0.24)
		_add_sphere(Vector3(eye_x, 1.74, 0.63), Vector3(0.105, 0.135, 0.055), phase_color, 0.15, 0.2, true)
		_add_sphere(Vector3(eye_x + side * 0.018, 1.75, 0.665), Vector3(0.04, 0.065, 0.025), Color("#fff5db"), 0.05, 0.18, true)
		var brow := _add_box_instance(Vector3(eye_x, 1.94, 0.59), Vector3(0.29, 0.105, 0.085), Color("#141c27"), 0.35, 0.32)
		brow.rotation.z = -side * 0.22

	# Nariz chanfrado e boca funda com dentes.
	_add_sphere(Vector3(x, 1.42, 0.62), Vector3(0.12, 0.16, 0.1), Color("#8c4a2e"), 0.22, 0.38)
	_add_box(Vector3(x, 0.91, 0.59), Vector3(0.57, 0.39, 0.09), Color("#090d14"), 0.15, 0.24)
	for tooth in range(5):
		var tx := x - 0.22 + float(tooth) * 0.11
		_add_cone(Vector3(tx, 1.025, 0.66), Vector3(0.105, 0.17, 0.08), Color("#f5e8cf"), true)
		_add_cone(Vector3(tx, 0.79, 0.66), Vector3(0.09, 0.14, 0.075), Color("#c9d2dc"))
	_add_box(Vector3(x, 0.57, 0.56), Vector3(0.46, 0.055, 0.04), phase_color, 0.2, 0.25, true)

	# Fissuras luminosas e marcas de desgaste sobre a pedra.
	var crack_a := _add_box_instance(Vector3(x - 0.29, 2.2, 0.57), Vector3(0.035, 0.38, 0.035), phase_color, 0.1, 0.38, true)
	crack_a.rotation.z = -0.42
	var crack_b := _add_box_instance(Vector3(x + 0.29, 1.18, 0.57), Vector3(0.03, 0.31, 0.035), phase_color, 0.1, 0.38, true)
	crack_b.rotation.z = 0.55

func _add_sphere(pos: Vector3, size: Vector3, color: Color, metallic: float, roughness: float, emissive: bool = false) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.scale = size
	instance.material_override = _material(color, metallic, roughness, emissive)
	add_child(instance)
	return instance

func _add_box_instance(pos: Vector3, size: Vector3, color: Color, metallic: float = 0.4, roughness: float = 0.4, emissive: bool = false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = _material(color, metallic, roughness, emissive)
	add_child(instance)
	return instance

func _add_spike_wall(x: float, low: bool) -> void:
	var y := 0.36 if low else 1.22
	var h := 0.66 if low else 2.4
	_add_box(Vector3(x, y - h * 0.5, 0), Vector3(1.04, 0.12, 0.92), Color("#303e4e"), 0.88, 0.3)
	for i in range(5):
		var sx := x - 0.43 + float(i) * 0.215
		_add_cone(Vector3(sx, y + h * 0.13, 0), Vector3(0.22, h * 0.72, 0.28), Color("#cbd6e2"))
	_add_warning_strip(x, y + h * 0.48)

func _add_laser_gate(x: float, center_y: float) -> void:
	var beam_color := Color("#ff4a57")
	_add_box(Vector3(x, center_y, 0), Vector3(0.16, 2.3 if center_y > 1.0 else 0.6, 0.2), beam_color, 0.15, 0.08, true)
	_add_box(Vector3(x, center_y + 1.18 if center_y > 1.0 else 0.34, 0), Vector3(0.92, 0.16, 0.8), Color("#39485b"), 0.9, 0.28)
	_add_box(Vector3(x, center_y - 1.18 if center_y > 1.0 else -0.02, 0), Vector3(0.92, 0.16, 0.8), Color("#39485b"), 0.9, 0.28)

func _add_saw(x: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.42
	mesh.bottom_radius = 0.42
	mesh.height = 0.12
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = Vector3(x, 1.22, 0.54)
	instance.rotation_degrees.x = 90.0
	instance.material_override = _material(Color("#c5d0dc"), 0.95, 0.2)
	add_child(instance)
	_saw = instance
	_add_box(Vector3(x, 1.22, 0.61), Vector3(0.16, 0.16, 0.13), Color("#e9473f"), 0.65, 0.22)

func _add_warning_strip(x: float, y: float) -> void:
	_add_box(Vector3(x, y, 0.49), Vector3(0.82, 0.09, 0.035), Color("#ffbd35"), 0.2, 0.32, true)

func _add_cone(pos: Vector3, size: Vector3, color: Color, invert: bool = false) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = size.x * 0.5
	mesh.height = size.y
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	if invert:
		instance.rotation_degrees.z = 180.0
	instance.material_override = _material(color, 0.7, 0.24)
	add_child(instance)

func _add_box(pos: Vector3, size: Vector3, color: Color, metallic: float = 0.4, roughness: float = 0.4, emissive: bool = false) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = _material(color, metallic, roughness, emissive)
	add_child(instance)

func _material(color: Color, metallic: float, roughness: float, emissive: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	if emissive:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 2.4
	return mat

func _process(delta: float) -> void:
	if is_instance_valid(_saw):
		_saw.rotate_object_local(Vector3(0, 0, 1), delta * 9.0)
