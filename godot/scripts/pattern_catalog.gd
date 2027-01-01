extends RefCounted
class_name PatternCatalog

var _data: Dictionary = {}

func _init() -> void:
	var file := FileAccess.open("res://data/game_balance.json", FileAccess.READ)
	if file == null:
		push_error("Não foi possível abrir data/game_balance.json")
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		_data = parsed
	else:
		push_error("game_balance.json está inválido.")

func get_lives() -> int:
	return int(_data.get("lives", 4))

func get_base_wall_count() -> int:
	return int(_data.get("base_wall_count", 50))

func get_phase_for_wall(wall_num: int) -> Dictionary:
	var phases: Array = _data.get("phases", [])
	if wall_num <= 11:
		return phases[0].duplicate(true)
	if wall_num <= 22:
		return phases[1].duplicate(true)
	if wall_num <= 32:
		return phases[2].duplicate(true)
	if wall_num <= 50:
		return phases[3].duplicate(true)
	var cycle := int(floor(float(wall_num - 51) / 15.0)) % 4
	var phase: Dictionary = phases[cycle].duplicate(true)
	var wave := int(floor(float(wall_num - 51) / 15.0)) + 1
	var ramp := int(floor(float(wall_num - 51) / 20.0))
	phase["bannerTop"] = "INFINITO · ONDA %d" % wave
	phase["bannerMain"] = "SEM PARAR!"
	phase["speed"] = minf(5.2, 3.85 + ramp * 0.2)
	phase["spacing"] = maxf(3.65, 4.1 - int(floor(float(wall_num - 51) / 25.0)) * 0.08)
	phase["show_arrows"] = false
	phase["bpm"] = mini(182, 160 + int(floor(float(wall_num - 51) / 25.0)) * 4)
	phase["id"] = 5
	phase["color"] = ["#ffb72b", "#48d1ff", "#e080ff", "#ff644d"][cycle]
	return phase

func create_wall(wall_num: int) -> Dictionary:
	var phase := get_phase_for_wall(wall_num)
	var kind := "totem"
	var hole := "left"
	var slides := false
	var slide_speed := 3.3

	if wall_num == 1:
		hole = "left"
	elif wall_num == 2:
		hole = "right"
	elif wall_num == 3:
		hole = "left"
	elif wall_num <= 11:
		var seq := ["left", "right", "jump", "duck", "left", "right"]
		hole = seq[wall_num % seq.size()]
		if hole == "jump":
			kind = "low_spikes"
		elif wall_num >= 8 and wall_num % 3 == 0:
			kind = "spikes_side"
	elif wall_num <= 22:
		var seq := ["right", "jump", "left", "duck", "left", "right"]
		hole = seq[wall_num % seq.size()]
		if hole == "jump":
			kind = "low_spikes" if wall_num % 2 == 0 else "low_laser"
		elif wall_num % 4 == 0:
			kind = "spikes_top" if hole == "duck" else "spikes_side"
		elif wall_num % 5 == 0:
			kind = "laser"
	elif wall_num <= 32:
		var seq := ["left", "right", "jump", "duck"]
		hole = seq[wall_num % seq.size()]
		if hole == "jump":
			kind = "low_totem"
		elif hole == "duck":
			kind = "spikes_top"
		else:
			kind = "saw_slide" if wall_num % 4 == 0 else "totem"
			slides = true
		slide_speed = 3.3
	elif wall_num <= 50:
		var seq := ["left", "jump", "right", "duck", "right", "left"]
		hole = seq[wall_num % seq.size()]
		if hole == "jump":
			kind = "low_spikes" if wall_num % 3 == 0 else "low_laser"
		elif hole == "duck":
			kind = "spikes_top" if wall_num % 8 == 0 else "laser"
		else:
			kind = "spikes_side" if wall_num % 3 == 0 else "totem"
			slides = wall_num % 3 != 0
		slide_speed = 3.7
	else:
		var patterns: Array = _data.get("infinite_patterns", [])
		if patterns.is_empty():
			return {}
		var pattern: Dictionary = patterns[(wall_num - 51) % patterns.size()]
		kind = str(pattern.get("kind", "totem"))
		hole = str(pattern.get("hole", "left"))
		slides = bool(pattern.get("slides", false))
		slide_speed = float(pattern.get("slide_speed", 3.3))

	return {
		"num": wall_num,
		"phase": phase,
		"kind": kind,
		"hole": hole,
		"slides": slides,
		"slide_speed": slide_speed,
		"slide_phase": float(wall_num) * 1.731
	}
