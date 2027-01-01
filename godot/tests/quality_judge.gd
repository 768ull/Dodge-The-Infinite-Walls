extends SceneTree

const CatalogScript = preload("res://scripts/pattern_catalog.gd")
const ObstacleScript = preload("res://scripts/obstacle_3d.gd")

func _initialize() -> void:
	await process_frame
	print("QUALITY_JUDGE_STARTED")
	var catalog = CatalogScript.new()
	var action_set := {"left": true, "right": true, "jump": true, "duck": true}
	var kind_counts: Dictionary = {}
	var representative_defs: Dictionary = {}
	var phase_ids: Array[int] = []
	var tested_walls := 0

	# 250 definições são verificadas; malhas são construídas apenas uma vez por tipo.
	for wall_number in range(1, 251):
		var definition: Dictionary = catalog.create_wall(wall_number)
		if definition.is_empty():
			_fail("Definição vazia na parede %d." % wall_number)
			return
		var safe_action := str(definition.get("hole", ""))
		if not action_set.has(safe_action):
			_fail("Ação segura inválida na parede %d: %s." % [wall_number, safe_action])
			return
		var kind := str(definition.get("kind", ""))
		kind_counts[kind] = int(kind_counts.get(kind, 0)) + 1
		if not representative_defs.has(kind):
			representative_defs[kind] = definition.duplicate(true)

		var phase: Dictionary = definition.get("phase", {})
		if phase.is_empty():
			_fail("Fase vazia na parede %d." % wall_number)
			return
		if wall_number in [1, 12, 23, 33, 51, 66, 81, 96]:
			phase_ids.append(int(phase.get("id", -1)))
		tested_walls += 1

	var expected_phase_ids := [1, 2, 3, 4, 1, 2, 3, 4]
	if phase_ids != expected_phase_ids:
		_fail("As fases não alternam corretamente no infinito: %s" % str(phase_ids))
		return

	var required_kinds := ["totem", "spikes_side", "spikes_top", "laser", "saw_slide", "low_spikes", "low_laser", "low_totem"]
	var mesh_instances := 0
	for kind in required_kinds:
		if not representative_defs.has(kind):
			_fail("Tipo de obstáculo não aparece nas 250 paredes: %s." % kind)
			return
		var obstacle := Node3D.new()
		obstacle.set_script(ObstacleScript)
		obstacle.call("setup", representative_defs[kind])
		var count := _count_mesh_instances(obstacle)
		obstacle.free()
		if count <= 0:
			_fail("O tipo %s não construiu malhas 3D." % kind)
			return
		mesh_instances += count

	var report := {
		"status": "PASS",
		"wall_definitions_checked": tested_walls,
		"obstacle_types_instantiated": required_kinds.size(),
		"mesh_instances_created": mesh_instances,
		"obstacle_type_occurrences": kind_counts,
		"infinite_phase_ids": phase_ids,
		"checks": [
			"250 definições consecutivas criadas",
			"todas as ações seguras são válidas",
			"todos os oito tipos de obstáculo constroem malhas 3D",
			"o modo infinito alterna os quatro temas",
			"não existem definições vazias ou fases ausentes"
		]
	}
	var file := FileAccess.open("res://quality-report.json", FileAccess.WRITE)
	if file == null:
		_fail("Não foi possível escrever quality-report.json.")
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("QUALITY_JUDGE_PASS: " + JSON.stringify(report))
	quit(0)

func _count_mesh_instances(node: Node) -> int:
	var total := 1 if node is MeshInstance3D else 0
	for child in node.get_children():
		total += _count_mesh_instances(child)
	return total

func _fail(message: String) -> void:
	push_error("QUALITY_JUDGE_FAIL: " + message)
	quit(1)
