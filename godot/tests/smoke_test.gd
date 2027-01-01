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
	var menu_panel: PanelContainer = instance.get("menu_panel")
	if menu_panel == null or menu_panel.visible:
		push_error("O painel inicial permaneceu aberto após pressionar JOGAR.")
		quit(1)
		return
	var stats_panel: PanelContainer = instance.get("top_stats")
	if stats_panel == null or not stats_panel.visible or stats_panel.size.y < 72.0:
		push_error("O HUD não foi exibido no formato multilinha esperado.")
		quit(1)
		return
	var phase_label: Label = instance.get("phase_label")
	if phase_label == null or phase_label.autowrap_mode != TextServer.AUTOWRAP_OFF:
		push_error("O HUD ainda permite quebrar palavras em letras.")
		quit(1)
		return
	var touch_down := InputEventScreenTouch.new()
	touch_down.pressed = true
	touch_down.position = Vector2(180.0, 600.0)
	instance.call("_unhandled_input", touch_down)
	var finger_drag := InputEventScreenDrag.new()
	finger_drag.position = Vector2(225.0, 600.0)
	instance.call("_unhandled_input", finger_drag)
	if str(instance.get("current_action")) != "right":
		push_error("Arrastar o dedo não controla o movimento lateral.")
		quit(1)
		return
	var audio_channels: Array = instance.get("audio_players")
	if audio_channels.size() != 8:
		push_error("O jogo não criou os oito canais nativos de áudio.")
		quit(1)
		return
	var tone: AudioStreamWAV = instance.call("_make_tone_stream", 440.0, 0.12, "sine", 0.25)
	if tone == null or tone.data.size() < 1000:
		push_error("O sintetizador nativo não gerou áudio PCM.")
		quit(1)
		return
	var has_non_silent_sample := false
	for byte_offset in range(0, mini(tone.data.size(), 256), 2):
		if tone.data.decode_s16(byte_offset) != 0:
			has_non_silent_sample = true
			break
	if not has_non_silent_sample:
		push_error("O fluxo de áudio gerado está silencioso.")
		quit(1)
		return
	instance.call("_finish_game", false)
	await process_frame
	print("SMOKE_TEST_OK: jogo inicia, menu fecha, HUD aparece e áudio PCM é gerado.")
	quit(0)
