extends SceneTree

const CatalogScript = preload("res://scripts/pattern_catalog.gd")
const ObstacleScript = preload("res://scripts/obstacle_3d.gd")

func _initialize() -> void:
	var catalog = CatalogScript.new()
	var action_set := {"left": true, "right": true, "jump": true, "duck": true}
	var kind_counts: Dictionary = {}
	var phase_ids: Array[int] = []
	var tested_walls := 0
	var mesh_instances := 0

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

		var phase: Dictionary = definition.get("phase", {})
		if phase.is_empty():
			_fail("Fase vazia na parede %d." % wall_number)
			return
		if wall_number in [1, 12, 23, 33, 51, 66, 81, 96]:
			phase_ids.append(int(phase.get("id", -1)))

		var obstacle := Node3D.new()
		obstacle.set_script(ObstacleScript)
		obstacle.call("setup", definition)
		var count := _count_mesh_instances(obstacle)
		if count <= 0:
			obstacle.free()
			_fail("Nenhuma malha 3D construída na parede %d (%s)." % [wall_number, kind])
			return
		mesh_instances += count
		obstacle.free()
		tested_walls += 1

	var expected_phase_ids := [1, 2, 3, 4, 1, 2, 3, 4]
	if phase_ids != expected_phase_ids:
		_fail("As fases não estão alternando corretamente no modo infinito: %s" % str(phase_ids))
		return

	var required_kinds := ["totem", "spikes_side", "spikes_top", "laser", "saw_slide", "low_spikes", "low_laser", "low_totem"]
	for kind in required_kinds:
		if not kind_counts.has(kind):
			_fail("Tipo de obstáculo não testado: %s." % kind)
			return

	var report := {
		"status": "PASS",
		"walls_simulated": tested_walls,
		"mesh_instances_created": mesh_instances,
		"obstacle_types": kind_counts,
		"infinite_phase_ids": phase_ids,
		"checks": [
			"250 definições consecutivas criadas",
			"todas as ações seguras são válidas",
			"todos os obstáculos criam malhas 3D",
			"o modo infinito alterna os quatro temas",
			"os oito tipos de obstáculo foram exercitados"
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
