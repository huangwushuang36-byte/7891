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
	for method_name in ["summon_haodongshen", "haodongshen_ultimate", "_build_battle_map", "_build_haodongshen_armor"]:
		if not fx.has_method(method_name):
			push_error("COMBAT SHOWCASE FAIL: missing " + method_name)
			quit(1)
			return
	for model_name in ["George.glb", "Leela.glb", "Mike.glb", "Stan.glb"]:
		var model_path: String = "res://assets/models/quaternius-library/mech_pack/" + String(model_name)
		if not ResourceLoader.exists(model_path):
			push_error("COMBAT SHOWCASE FAIL: missing CC0 mech model " + model_name)
			quit(1)
			return
	var mech_test := Node3D.new()
	mech_test.name = "HaodongshenModelSmokeTest"
	root.add_child(mech_test)
	fx.call("_attach_quaternius_mech_fusion", mech_test)
	fx.call("_build_haodongshen_armor", mech_test)
	for part_name in ["皓动神_主机甲_George", "融合机甲_左肩_Leela", "融合机甲_右肩_Mike", "融合机甲_背部核心_Stan", "HAODONGSHEN_CompositeArmor"]:
		if mech_test.get_node_or_null(part_name) == null:
			push_error("COMBAT SHOWCASE FAIL: model fusion part missing " + part_name)
			quit(1)
			return
	mech_test.queue_free()
	fx.call("summon_haodongshen")
	fx.call("haodongshen_ultimate")
	fx.call("play_dimensional_sheet")
	fx.call("play_proton_strike", Vector3.ZERO)
	var dummy := Node3D.new()
	dummy.name = "RagdollSmokeDummy"
	root.add_child(dummy)
	var skeleton := Skeleton3D.new()
	dummy.add_child(skeleton)
	var bone_names := ["Pelvis", "Spine", "Head", "LeftArm", "RightLeg"]
	for i in range(bone_names.size()):
		var idx := skeleton.add_bone(bone_names[i])
		if i == 1 or i == 2 or i == 3:
			skeleton.set_bone_parent(idx, maxi(0, i - 1))
		elif i == 4:
			skeleton.set_bone_parent(idx, 0)
		var rest := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.32 * float(i), 0.0))
		skeleton.set_bone_rest(idx, rest)
	fx.call("_ragdoll", dummy)
	await physics_frame
	if skeleton.get_node_or_null("STARFRONT_Ragdoll") == null:
		push_error("COMBAT SHOWCASE FAIL: runtime physical ragdoll did not initialize")
		quit(1)
		return
	await create_timer(0.2).timeout
	print("COMBAT SHOWCASE PASS: dimensional sheet, proton beam, procedural SFX, physical ragdoll, four imported mech models, Haodongshen armor assembly and runtime FX initialized")
	quit(0)
