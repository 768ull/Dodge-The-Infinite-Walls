extends SceneTree

const CatalogScript = preload("res://scripts/pattern_catalog.gd")
const FirstPersonGameScript = preload("res://scripts/first_person_game.gd")

func _initialize() -> void:
	await process_frame
	var catalog = CatalogScript.new()
	var valid_actions := {"left": true, "right": true, "jump": true, "duck": true}
	var phase_samples: Array[int] = []
	var kind_counts: Dictionary = {}
	for wall_number in range(1, 251):
		var definition: Dictionary = catalog.create_wall(wall_number)
		if definition.is_empty():
			_fail("Definição de parede vazia em %d." % wall_number)
			return
		var action := str(definition.get("hole", ""))
		if not valid_actions.has(action):
			_fail("Ação de passagem inválida em %d: %s." % [wall_number, action])
			return
		var kind := str(definition.get("kind", ""))
		kind_counts[kind] = int(kind_counts.get(kind, 0)) + 1
		var phase: Dictionary = definition.get("phase", {})
		if phase.is_empty():
			_fail("Fase ausente na parede %d." % wall_number)
			return
		if wall_number in [1, 12, 23, 33, 51, 66, 81, 96]:
			phase_samples.append(int(phase.get("id", -1)))

	var expected_phases := [1, 2, 3, 4, 1, 2, 3, 4]
	if phase_samples != expected_phases:
		_fail("As fases do infinito não alternam: %s" % str(phase_samples))
		return
	for kind in ["totem", "spikes_side", "spikes_top", "laser", "saw_slide", "low_spikes", "low_laser", "low_totem"]:
		if not kind_counts.has(kind):
			_fail("Padrão de obstáculo ausente: %s." % kind)
			return

	var game := FirstPersonGameScript.new()
	root.add_child(game)
	await process_frame
	game.call("start_game")
	await process_frame
	var state: Dictionary = game.call("get_visual_state")
	if str(state.get("camera_mode", "")) != "first_person":
		_fail("A câmera não está em primeira pessoa.")
		return
	if bool(state.get("visible_player_model", true)):
		_fail("O avatar não pode aparecer na tela.")
		return
	if str(state.get("projection", "")) != "perspective":
		_fail("O renderer não está usando projeção em perspectiva.")
		return
	game.call("_set_action", "left", false)
	game.call("_process", 0.08)
	state = game.call("get_visual_state")
	if float(state.get("camera_x", 0.0)) >= 0.0:
		_fail("O desvio à esquerda não desloca a câmera.")
		return
	if game.get_children().filter(func(n): return n is Node3D).size() > 0:
		_fail("A cena ainda contém um personagem/câmera de terceira pessoa.")
		return

	var report := {
		"status": "PASS",
		"wall_definitions_checked": 250,
		"obstacle_kind_occurrences": kind_counts,
		"infinite_phase_ids": phase_samples,
		"native_view": state,
		"checks": [
			"250 paredes e todas as ações seguras verificadas",
			"oito tipos de obstáculo presentes",
			"quatro fases alternam no modo infinito",
			"câmera nativa em primeira pessoa",
			"nenhum avatar 3D visível",
			"desvio lateral move a câmera"
		]
	}
	var file := FileAccess.open("res://quality-report.json", FileAccess.WRITE)
	if file == null:
		_fail("Não foi possível gravar quality-report.json.")
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("FIRST_PERSON_QUALITY_PASS: " + JSON.stringify(report))
	quit(0)

func _fail(message: String) -> void:
	push_error("FIRST_PERSON_QUALITY_FAIL: " + message)
	quit(1)
