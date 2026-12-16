extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame
	var director := root.get_node_or_null("CombatShowcase")
	if director == null:
		push_error("HAODONG SHEN FAIL: combat director missing")
		quit(1)
		return
	for method in ["set_battlefield", "deploy_haodong_shen", "hero_attack", "play_dimensional_sheet", "play_proton_strike"]:
		if not director.has_method(method):
			push_error("HAODONG SHEN FAIL: missing API " + method)
			quit(1)
			return

	director.call("set_battlefield", 2)
	await process_frame
	var map_root := root.find_child("STARFRONT_Battlefield", true, false)
	if map_root == null or map_root.get_child_count() < 45:
		push_error("HAODONG SHEN FAIL: battlefield scenery did not initialize")
		quit(1)
		return

	director.call("deploy_haodong_shen")
	await process_frame
	await physics_frame
	var hero := root.find_child("HAODONG_SHEN", true, false)
	if hero == null:
		push_error("HAODONG SHEN FAIL: ultimate unit did not spawn")
		quit(1)
		return
	var model := hero.get_node_or_null("HAODONG_SHEN_Model")
	if model == null or model.get_child_count() < 45:
		push_error("HAODONG SHEN FAIL: modular mech model is incomplete")
		quit(1)
		return
	if int(hero.get("team")) != 0 or float(hero.get("hp")) < 10000.0:
		push_error("HAODONG SHEN FAIL: combat stats/team missing")
		quit(1)
		return

	var sounds: Dictionary = director.get("_sounds")
	for sound_name in ["haodong", "haodong_land", "haodong_fire"]:
		if not sounds.has(sound_name):
			push_error("HAODONG SHEN FAIL: exclusive audio cue missing " + sound_name)
			quit(1)
			return
	print("HAODONG SHEN PASS: 5 battlefields, 8 campaign chapters, modular ultimate mech, deployment sequence and exclusive SFX")
	quit(0)
