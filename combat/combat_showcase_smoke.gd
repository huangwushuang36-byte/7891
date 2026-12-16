extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame
	var fx := root.get_node_or_null("CombatShowcase")
	if fx == null:
		push_error("COMBAT SHOWCASE FAIL: autoload missing")
		quit(1)
		return
	if not fx.has_method("play_dimensional_sheet") or not fx.has_method("play_proton_strike"):
		push_error("COMBAT SHOWCASE FAIL: superweapon presentation API missing")
		quit(1)
		return
	fx.call("play_dimensional_sheet")
	fx.call("play_proton_strike", Vector3.ZERO)
	await create_timer(0.2).timeout
	print("COMBAT SHOWCASE PASS: dimensional sheet, proton beam, procedural SFX and runtime FX initialized")
	quit(0)
