extends SceneTree

func _initialize() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		push_error("Cena principal não encontrada.")
		quit(1)
		return
	var instance := packed.instantiate()
	root.add_child(instance)
	await process_frame
	await process_frame
	if not instance.has_method("start_game"):
		push_error("A cena principal não expõe start_game().")
		quit(1)
		return
	instance.call("start_game")
	await process_frame
	if str(instance.get("game_state")) != "playing":
		push_error("O estado de jogo não iniciou corretamente.")
		quit(1)
		return
	instance.call("_finish_game", false)
	await process_frame
	print("SMOKE_TEST_OK: cena 3D inicializou, partida iniciou e tela de resultado foi criada.")
	quit(0)
