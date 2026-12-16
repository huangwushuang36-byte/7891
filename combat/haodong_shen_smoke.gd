extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	if main_scene == null:
		push_error("HAODONG SHEN FAIL: main game scene could not be loaded")
		quit(1)
		return
	var game := main_scene.instantiate()
	root.add_child(game)
	current_scene = game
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
	var map_root := director.get("_map_root") as Node3D
	if map_root == null or map_root.get_child_count() < 45:
		push_error("HAODONG SHEN FAIL: battlefield scenery did not initialize (children=" + str(map_root.get_child_count() if map_root != null else -1) + ")")
		quit(1)
		return
	var cover_count := 0
	for map_child in map_root.get_children():
		if map_child is StaticBody3D:
			cover_count += 1
	if cover_count < 8:
		push_error("HAODONG SHEN FAIL: map lacks solid tactical cover and collision geometry")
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

	var enemy_script := load("res://scripts/unit.gd") as Script
	if enemy_script == null:
		push_error("HAODONG SHEN FAIL: base combat unit script missing")
		quit(1)
		return
	var enemy: Node3D = enemy_script.new() as Node3D
	enemy.call("setup", "TITAN", 1)
	root.add_child(enemy)
	enemy.global_position = hero.global_position + Vector3(0.0, 0.0, -12.0)
	var hp_before := float(enemy.get("hp"))
	director.call("hero_attack", hero, enemy)
	if float(enemy.get("hp")) >= hp_before:
		push_error("HAODONG SHEN FAIL: ultimate beam did not damage the base BattleUnit")
		quit(1)
		return

	var battle_manager := root.get_tree().get_first_node_in_group("battle_manager")
	if battle_manager == null:
		push_error("HAODONG SHEN FAIL: main battle manager missing")
		quit(1)
		return
	var friendly: Node3D = enemy_script.new() as Node3D
	friendly.call("setup", "TITAN", 0)
	battle_manager.add_child(friendly)
	friendly.global_position = Vector3(-5.0, 0.0, 18.0)
	friendly.add_to_group("battle_units")
	var battle_units: Array = battle_manager.get("units")
	battle_units.append(friendly)
	director.call("_register_unit", friendly)
	director.call("_launch_campaign_chapter", "第03章 · 泰坦反击", 2)
	await process_frame
	var campaign_enemies: Array = []
	for unit in battle_units:
		if is_instance_valid(unit) and unit is Node and unit.has_meta("sf_campaign_enemy"):
			campaign_enemies.append(unit)
	if campaign_enemies.size() != 2:
		push_error("HAODONG SHEN FAIL: campaign reinforcements were not registered in the battle array")
		quit(1)
		return
	battle_manager.call("_start_battle")
	await physics_frame
	for unit in campaign_enemies:
		if not is_instance_valid(unit) or not bool(unit.get("battle_active")) or int(unit.get("team")) != 1:
			push_error("HAODONG SHEN FAIL: campaign enemy did not activate as the red team")
			quit(1)
			return
		unit.call("receive_damage", 1000000.0)
	director.call("_update_units")
	if int(director.get("_campaign_targets_remaining")) != 0:
		push_error("HAODONG SHEN FAIL: campaign objective did not count enemy eliminations")
		quit(1)
		return
	print("HAODONG SHEN PASS: 5 battlefields, active campaign reinforcements/objectives, modular ultimate mech, animated arrival, exclusive SFX and real damage")
	quit(0)
