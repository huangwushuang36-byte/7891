extends Node

const SCAN_INTERVAL := 0.3
var _rng := RandomNumberGenerator.new()
var _scan_clock := 0.0
var _projectiles: Dictionary = {}
var _units: Dictionary = {}
var _fx_root: Node3D
var _hud: CanvasLayer
var _campaign_panel: PanelContainer
var _campaign_status: Label
var _sounds: Dictionary = {}
var _last_sfx_ms := 0
var _campaign_active: bool = false
var _campaign_targets_remaining: int = 0
var _hero_ref: WeakRef
var _map_root: Node3D
var _map_index: int = 0
var _primary_panel: PanelContainer
const BATTLEFIELD_NAMES := ["量子裂谷", "恒星熔炉", "三体黑域", "冰封月海", "星环母舰"]

func _ready() -> void:
	_rng.randomize()
	get_tree().node_added.connect(_on_node_added)
	_fx_root = Node3D.new()
	_fx_root.name = "STARFRONT_CombatFX"
	get_tree().root.add_child.call_deferred(_fx_root)
	_build_sounds()
	call_deferred("_scan_scene")
	call_deferred("_build_hud")
	call_deferred("set_battlefield", 0)

func _process(delta: float) -> void:
	_scan_clock -= delta
	if _scan_clock <= 0.0:
		_scan_clock = SCAN_INTERVAL
		_scan_scene()
	_update_projectiles(delta)
	_update_units()
	if is_instance_valid(_hud):
		_hud.visible = not _units.is_empty()

func _on_node_added(node: Node) -> void:
	if node != self and node != _fx_root:
		call_deferred("_register_node", node)

func _script_path(node: Node) -> String:
	var value: Variant = node.get_script()
	if value is Script:
		return String(value.resource_path).to_lower()
	return ""

func _has_prop(obj: Object, wanted: String) -> bool:
	for item in obj.get_property_list():
		if String(item.name) == wanted:
			return true
	return false

func _number(obj: Object, property_name: String, fallback: float) -> float:
	return float(obj.get(property_name)) if _has_prop(obj, property_name) else fallback

func _scan_scene() -> void:
	var scene := get_tree().current_scene
	if scene != null:
		_scan_tree(scene)
		_hook_weapon_buttons(scene)

func _scan_tree(node: Node) -> void:
	_register_node(node)
	for child in node.get_children():
		_scan_tree(child)

func _register_node(node: Node) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var path := _script_path(node)
	if path.ends_with("/projectile.gd") and node is Node3D:
		_register_projectile(node as Node3D)
	elif path.ends_with("/unit.gd") and node is Node3D:
		_register_unit(node as Node3D)

func _weapon_color(node: Node) -> Color:
	var label := (String(node.name) + " " + _script_path(node)).to_lower()
	if "missile" in label or "rocket" in label or "bomb" in label:
		return Color(1.0, 0.24, 0.045)
	if "laser" in label or "beam" in label or "proton" in label:
		return Color(0.12, 0.82, 1.0)
	if "plasma" in label or "ion" in label:
		return Color(0.5, 0.28, 1.0)
	if "void" in label or "singularity" in label:
		return Color(0.85, 0.18, 1.0)
	return Color(0.13, 0.75, 1.0)

func _material(color: Color, energy: float, alpha: float = 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat

func _register_projectile(node: Node3D) -> void:
	var id := node.get_instance_id()
	if _projectiles.has(id) or _projectiles.size() > 280 or node.has_meta("_sf_combat_vfx"):
		return
	node.set_meta("_sf_combat_vfx", true)
	var color := _weapon_color(node)
	var power := _number(node, "damage", 20.0)
	_projectiles[id] = {"ref": weakref(node), "pos": node.global_position, "color": color, "power": power, "clock": 0.0}
	var radius := clampf(0.16 + power * 0.003, 0.18, 0.85)

	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	core.mesh = sphere
	core.material_override = _material(color, 5.0)
	node.add_child(core)

	var halo := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius * 1.45
	torus.outer_radius = radius * 1.7
	halo.mesh = torus
	halo.material_override = _material(color, 3.0, 0.78)
	halo.rotation_degrees.x = 65.0
	node.add_child(halo)

	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 2.0
	light.omni_range = radius * 7.0
	node.add_child(light)

	var trail := CPUParticles3D.new()
	trail.name = "STARFRONT_Trail"
	trail.amount = int(clampf(24.0 + power * 0.5, 28.0, 100.0))
	trail.lifetime = 0.42
	trail.explosiveness = 0.0
	trail.emitting = true
	trail.local_coords = false
	trail.direction = Vector3(0.0, 0.0, -1.0)
	trail.spread = 40.0
	trail.initial_velocity_min = 0.5
	trail.initial_velocity_max = 2.5 + power * 0.025
	trail.gravity = Vector3.ZERO
	trail.scale_amount_min = 0.06
	trail.scale_amount_max = 0.2 + radius * 0.12
	trail.color = color
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.075
	particle_mesh.height = 0.15
	trail.mesh = particle_mesh
	node.add_child(trail)
	var now := Time.get_ticks_msec()
	if now - _last_sfx_ms > 90:
		_last_sfx_ms = now
		_play_sfx("shot", node.global_position, -13.0)

func _register_unit(node: Node3D) -> void:
	var id := node.get_instance_id()
	if _units.has(id) or _units.size() > 190 or not _has_prop(node, "hp"):
		return
	node.add_to_group("sf_combat_unit")
	_units[id] = {"ref": weakref(node), "hp": _number(node, "hp", 100.0), "dead_fx": false, "flat": false, "campaign_enemy": node.has_meta("sf_campaign_enemy"), "enemy_counted": false}

func _update_projectiles(delta: float) -> void:
	for id in _projectiles.keys():
		var data: Dictionary = _projectiles[id]
		var node: Object = (data.ref as WeakRef).get_ref()
		if not is_instance_valid(node):
			_spawn_impact(data.pos, data.color, data.power)
			_projectiles.erase(id)
			continue
		if node is Node3D:
			data.pos = (node as Node3D).global_position
			data.clock = float(data.clock) + delta
			if float(data.clock) > 0.55:
				data.clock = 0.0
				_micro_spark(data.pos, data.color)

func _update_units() -> void:
	for id in _units.keys():
		var data: Dictionary = _units[id]
		var node: Object = (data.ref as WeakRef).get_ref()
		if not is_instance_valid(node) or not node is Node3D:
			_campaign_enemy_lost(data)
			_units.erase(id)
			continue
		var hp := _number(node, "hp", float(data.hp))
		var old_hp := float(data.hp)
		if hp < old_hp - 0.01:
			var at: Vector3 = (node as Node3D).global_position + Vector3(0.0, 0.85, 0.0)
			_spawn_hit(at, old_hp - hp)
			data.hp = hp
		if hp <= 0.0 and old_hp > 0.0 and not bool(data.dead_fx) and not bool(data.flat):
			data.dead_fx = true
			_campaign_enemy_lost(data)
			_ragdoll(node as Node3D)

func _micro_spark(at: Vector3, color: Color) -> void:
	var spark := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.05
	mesh.height = 0.1
	spark.mesh = mesh
	spark.material_override = _material(color, 2.5)
	_fx_root.add_child(spark)
	spark.global_position = at
	var tween := create_tween()
	tween.tween_property(spark, "scale", Vector3.ZERO, 0.13)
	tween.tween_callback(spark.queue_free)

func _spawn_particles(at: Vector3, color: Color, amount: int, life: float, speed: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.94
	p.randomness = 0.8
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, -9.8, 0.0)
	p.scale_amount_min = 0.045
	p.scale_amount_max = 0.22
	p.color = color
	var mesh := SphereMesh.new()
	mesh.radius = 0.07
	mesh.height = 0.14
	p.mesh = mesh
	_fx_root.add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)

func _spawn_hit(at: Vector3, damage: float) -> void:
	var c := Color(1.0, 0.75, 0.24) if damage < 35.0 else Color(1.0, 0.22, 0.055)
	_spawn_particles(at, c, int(clampf(12.0 + damage, 16.0, 55.0)), 0.36, 3.5 + damage * 0.035)
	_flash(at, c, 2.5, 5.5, 0.12)
	_play_sfx("hit", at, -9.0)

func _spawn_impact(at: Vector3, color: Color, power: float) -> void:
	var radius := clampf(1.3 + power * 0.055, 1.5, 8.5)
	_spawn_particles(at, color, int(clampf(32.0 + power, 36.0, 145.0)), 0.78, 5.5 + power * 0.08)
	_spawn_particles(at, Color(1.0, 0.76, 0.35), int(clampf(14.0 + power * 0.4, 16.0, 58.0)), 0.4, 4.0)
	_pulse(at, color, radius, 0.34)
	_ring(at, color, radius * 1.55, 0.58)
	_flash(at, color, 6.0 + power * 0.08, 13.0 + power * 0.1, 0.2)
	_play_sfx("impact", at, -5.0)

func _pulse(at: Vector3, color: Color, radius: float, duration: float) -> void:
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	node.mesh = mesh
	var mat := _material(color, 5.5, 0.82)
	node.material_override = mat
	_fx_root.add_child(node)
	node.global_position = at
	node.scale = Vector3.ONE * 0.08
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(node, "scale", Vector3.ONE * radius * 2.0, duration)
	tw.tween_property(mat, "albedo_color", Color(color.r, color.g, color.b, 0.0), duration)
	tw.set_parallel(false)
	tw.tween_callback(node.queue_free)

func _ring(at: Vector3, color: Color, size: float, duration: float) -> void:
	var node := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.72
	mesh.outer_radius = 1.0
	node.mesh = mesh
	var mat := _material(color, 4.5, 0.9)
	node.material_override = mat
	_fx_root.add_child(node)
	node.global_position = at + Vector3(0.0, 0.12, 0.0)
	node.scale = Vector3.ONE * 0.15
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(node, "scale", Vector3.ONE * size, duration)
	tw.tween_property(mat, "albedo_color", Color(color.r, color.g, color.b, 0.0), duration)
	tw.set_parallel(false)
	tw.tween_callback(node.queue_free)

func _flash(at: Vector3, color: Color, energy: float, distance: float, duration: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = distance
	_fx_root.add_child(light)
	light.global_position = at
	var tw := create_tween()
	tw.tween_property(light, "light_energy", 0.0, duration)
	tw.tween_callback(light.queue_free)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _ragdoll(unit: Node3D) -> void:
	var skeleton := _find_skeleton(unit)
	if skeleton != null and skeleton.get_bone_count() >= 4 and skeleton.get_node_or_null("STARFRONT_Ragdoll") == null:
		var sim := PhysicalBoneSimulator3D.new()
		sim.name = "STARFRONT_Ragdoll"
		skeleton.add_child(sim)
		var count := 0
		for i in range(skeleton.get_bone_count()):
			var name := skeleton.get_bone_name(i)
			var low := String(name).to_lower()
			if not _is_ragdoll_bone(low):
				continue
			var bone := PhysicalBone3D.new()
			bone.name = "PhysicalBone3D_" + String(name)
			bone.bone_name = name
			bone.mass = 1.2
			bone.joint_type = PhysicalBone3D.JOINT_TYPE_6DOF
			var cs := CollisionShape3D.new()
			var capsule := CapsuleShape3D.new()
			capsule.radius = 0.13
			capsule.height = 0.38
			cs.shape = capsule
			bone.add_child(cs)
			sim.add_child(bone)
			count += 1
		if count >= 3:
			sim.physical_bones_start_simulation()
			_play_sfx("fall", unit.global_position, -4.0)
			return
		sim.queue_free()
	_fallback_ragdoll(unit)

func _is_ragdoll_bone(name: String) -> bool:
	for key in ["pelvis", "spine", "chest", "neck", "head", "arm", "hand", "leg", "foot", "shoulder", "thigh", "calf", "forearm"]:
		if key in name:
			return true
	return false

func _fallback_ragdoll(unit: Node3D) -> void:
	var body := RigidBody3D.new()
	body.name = "STARFRONT_PhysicsKnockdown"
	body.mass = 4.0
	_fx_root.add_child(body)
	body.global_transform = unit.global_transform
	var visual := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.42
	mesh.height = 1.5
	visual.mesh = mesh
	visual.material_override = _material(Color(0.25, 0.48, 0.62), 0.25)
	body.add_child(visual)
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42
	shape.height = 1.5
	collision.shape = shape
	body.add_child(collision)
	body.apply_central_impulse(Vector3(_rng.randf_range(-3.0, 3.0), 4.0, _rng.randf_range(-3.0, 3.0)))
	body.apply_torque_impulse(Vector3(_rng.randf_range(-3.0, 3.0), _rng.randf_range(-3.0, 3.0), _rng.randf_range(-3.0, 3.0)))
	_play_sfx("fall", unit.global_position, -4.0)
	get_tree().create_timer(7.0).timeout.connect(body.queue_free)

func play_dimensional_sheet() -> void:
	var center := _battle_center()
	_play_sfx("dimensional", center, -1.0)
	var sheet := MeshInstance3D.new()
	sheet.name = "STARFRONT_TwoDimensionalFoil"
	var plane := PlaneMesh.new()
	plane.size = Vector2(110.0, 110.0)
	sheet.mesh = plane
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform float sheet_alpha = 0.0;
void fragment() {
	vec2 uv = UV;
	float gx = step(0.965, fract(uv.x * 56.0));
	float gy = step(0.965, fract(uv.y * 56.0));
	float grid = max(gx, gy);
	float pulse = 0.5 + 0.5 * sin((uv.x + uv.y) * 230.0 + TIME * 4.0);
	vec3 c = mix(vec3(0.04, 0.42, 0.82), vec3(0.82, 0.97, 1.0), grid * 0.85 + pulse * 0.15);
	ALBEDO = c;
	EMISSION = c * (2.0 + grid * 3.5);
	ALPHA = sheet_alpha * (0.28 + grid * 0.45);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("sheet_alpha", 0.0)
	sheet.material_override = mat
	_fx_root.add_child(sheet)
	sheet.global_position = center + Vector3(0.0, 0.04, 0.0)
	sheet.scale = Vector3(0.06, 1.0, 0.06)
	var tw := create_tween()
	tw.tween_property(sheet, "scale", Vector3.ONE, 1.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mat, "shader_parameter/sheet_alpha", 0.72, 0.75)
	tw.tween_interval(3.0)
	tw.tween_property(mat, "shader_parameter/sheet_alpha", 0.0, 1.1)
	tw.tween_callback(sheet.queue_free)
	var wave := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(108.0, 0.18, 1.8)
	wave.mesh = bar
	wave.material_override = _material(Color(0.45, 0.88, 1.0), 7.0, 0.9)
	_fx_root.add_child(wave)
	wave.global_position = center + Vector3(0.0, 0.45, -54.0)
	var wave_tw := create_tween()
	wave_tw.tween_property(wave, "global_position:z", center.z + 54.0, 2.8)
	wave_tw.tween_callback(wave.queue_free)
	_ring(center, Color(0.22, 0.78, 1.0), 28.0, 1.4)
	_flash(center, Color(0.12, 0.65, 1.0), 9.0, 42.0, 1.1)
	for data in _units.values():
		var unit_obj: Object = (data.ref as WeakRef).get_ref()
		if not is_instance_valid(unit_obj) or not unit_obj is Node3D:
			continue
		var unit := unit_obj as Node3D
		data.flat = true
		var flattened := unit.scale
		flattened.y = maxf(0.018, flattened.y * 0.025)
		var unit_tw := create_tween()
		unit_tw.tween_property(unit, "scale", flattened, 1.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		unit_tw.tween_callback(_finish_dimensionalization.bind(unit))

func _finish_dimensionalization(unit: Node3D) -> void:
	if not is_instance_valid(unit):
		return
	if unit.has_method("take_damage"):
		unit.call("take_damage", 1000000.0)
	else:
		unit.set_process(false)
		unit.set_physics_process(false)

func play_proton_strike(target: Vector3) -> void:
	_play_sfx("proton", target, 0.0)
	var marker := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 1.1
	ring_mesh.outer_radius = 1.45
	marker.mesh = ring_mesh
	marker.material_override = _material(Color(0.12, 0.86, 1.0), 7.0)
	_fx_root.add_child(marker)
	marker.global_position = target + Vector3(0.0, 0.15, 0.0)
	var mark_tw := create_tween()
	mark_tw.tween_property(marker, "scale", Vector3.ONE * 4.0, 0.65)
	mark_tw.tween_callback(marker.queue_free)
	var beam := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.12
	cylinder.bottom_radius = 1.05
	cylinder.height = 72.0
	beam.mesh = cylinder
	beam.material_override = _material(Color(0.2, 0.88, 1.0), 10.0)
	_fx_root.add_child(beam)
	beam.global_position = target + Vector3(0.0, 36.0, 0.0)
	beam.scale = Vector3(0.05, 1.0, 0.05)
	var beam_tw := create_tween()
	beam_tw.tween_property(beam, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	beam_tw.tween_interval(0.55)
	beam_tw.tween_property(beam, "scale", Vector3(0.02, 1.0, 0.02), 0.42)
	beam_tw.tween_callback(beam.queue_free)
	_flash(target, Color(0.18, 0.84, 1.0), 15.0, 48.0, 0.8)
	_spawn_particles(target, Color(0.16, 0.8, 1.0), 160, 1.2, 14.0)
	_spawn_particles(target + Vector3(0.0, 2.0, 0.0), Color(0.75, 0.96, 1.0), 72, 0.8, 8.5)
	_ring(target, Color(0.16, 0.75, 1.0), 15.0, 1.0)
	for data in _units.values():
		var unit_obj: Object = (data.ref as WeakRef).get_ref()
		if is_instance_valid(unit_obj) and unit_obj is Node3D:
			var unit := unit_obj as Node3D
			var dist := Vector2(unit.global_position.x - target.x, unit.global_position.z - target.z).length()
			if dist <= 8.0 and unit.has_method("take_damage"):
				unit.call("take_damage", 1200.0)

func _battle_center() -> Vector3:
	var center := Vector3.ZERO
	var count := 0
	for data in _units.values():
		var obj: Object = (data.ref as WeakRef).get_ref()
		if is_instance_valid(obj) and obj is Node3D:
			center += (obj as Node3D).global_position
			count += 1
	if count > 0:
		center /= float(count)
	center.y = 0.0
	return center

func _hook_weapon_buttons(node: Node) -> void:
	if node == null:
		return
	if node is Button:
		var button := node as Button
		var label := (button.text + " " + button.tooltip_text).to_lower()
		if ("二向箔" in label or "二维" in label or "dimensional" in label) and not button.has_meta("_sf_dim_hook"):
			button.set_meta("_sf_dim_hook", true)
			button.pressed.connect(play_dimensional_sheet)
		if ("质子" in label or "proton" in label or "orbital" in label) and not button.has_meta("_sf_proton_hook"):
			button.set_meta("_sf_proton_hook", true)
			button.pressed.connect(_on_proton_pressed)
	for child in node.get_children():
		_hook_weapon_buttons(child)

func _on_proton_pressed() -> void:
	play_proton_strike(_battle_center())

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "STARFRONT_BattlePresentationHUD"
	_hud.layer = 28
	get_tree().root.add_child(_hud)
	_primary_panel = PanelContainer.new()
	_primary_panel.anchor_left = 1.0
	_primary_panel.anchor_right = 1.0
	_primary_panel.offset_left = -236.0
	_primary_panel.offset_right = -10.0
	_primary_panel.offset_top = 78.0
	_primary_panel.offset_bottom = 308.0
	_hud.add_child(_primary_panel)
	var column := VBoxContainer.new()
	_primary_panel.add_child(column)
	var title := Label.new()
	title.text = "STARFRONT · 战场指挥"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var dim := Button.new()
	dim.text = "二向箔 · 二维化"
	dim.custom_minimum_size = Vector2(208.0, 34.0)
	dim.pressed.connect(play_dimensional_sheet)
	column.add_child(dim)
	var proton := Button.new()
	proton.text = "质子 · 天基贯穿"
	proton.custom_minimum_size = Vector2(208.0, 34.0)
	proton.pressed.connect(_on_proton_pressed)
	column.add_child(proton)
	var ultimate := Button.new()
	ultimate.text = "皓动神 · 万机归一"
	ultimate.custom_minimum_size = Vector2(208.0, 40.0)
	ultimate.pressed.connect(deploy_haodong_shen)
	column.add_child(ultimate)
	var map_picker := OptionButton.new()
	map_picker.custom_minimum_size = Vector2(208.0, 32.0)
	for map_name in BATTLEFIELD_NAMES:
		map_picker.add_item("战场：" + map_name)
	map_picker.select(_map_index)
	map_picker.item_selected.connect(_on_battlefield_selected)
	column.add_child(map_picker)
	var campaign := Button.new()
	campaign.text = "战役章节 · 8个战场"
	campaign.custom_minimum_size = Vector2(208.0, 34.0)
	campaign.pressed.connect(_toggle_campaign_panel)
	column.add_child(campaign)

	_campaign_panel = PanelContainer.new()
	_campaign_panel.visible = false
	_campaign_panel.anchor_left = 0.0
	_campaign_panel.anchor_right = 0.0
	_campaign_panel.offset_left = 10.0
	_campaign_panel.offset_right = 238.0
	_campaign_panel.offset_top = 78.0
	_campaign_panel.offset_bottom = 340.0
	_hud.add_child(_campaign_panel)
	var missions := VBoxContainer.new()
	_campaign_panel.add_child(missions)
	_campaign_status = Label.new()
	_campaign_status.text = "选择战役章节"
	missions.add_child(_campaign_status)
	var mission_scroll := ScrollContainer.new()
	mission_scroll.custom_minimum_size = Vector2(210.0, 220.0)
	mission_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	missions.add_child(mission_scroll)
	var mission_list := VBoxContainer.new()
	mission_scroll.add_child(mission_list)
	_add_campaign_button(mission_list, "第02章 · 外环封锁", 6)
	_add_campaign_button(mission_list, "第03章 · 泰坦反击", 8)
	_add_campaign_button(mission_list, "第04章 · 奇点遗迹", 10)
	_add_campaign_button(mission_list, "第05章 · 母舰防线", 12)
	_add_campaign_button(mission_list, "第06章 · 皓动神降临", 14)
	_add_campaign_button(mission_list, "第07章 · 黑域歼灭", 16)
	_add_campaign_button(mission_list, "第08章 · 星环终局", 18)

func _toggle_campaign_panel() -> void:
	_campaign_panel.visible = not _campaign_panel.visible

func _add_campaign_button(parent: VBoxContainer, label: String, amount: int) -> void:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(208.0, 34.0)
	button.pressed.connect(_launch_campaign_chapter.bind(label, amount))
	parent.add_child(button)

func _launch_campaign_chapter(label: String, amount: int) -> void:
	var manager := get_tree().get_first_node_in_group("battle_manager")
	if manager == null or not _has_prop(manager, "units"):
		_campaign_status.text = "战场管理器尚未就绪。"
		_play_sfx("deny", _battle_center(), -6.0)
		return
	var manager_units: Array = manager.get("units")

	# Remove the previous mission's remaining reinforcement units before loading a new chapter.
	for index in range(manager_units.size() - 1, -1, -1):
		var old_unit: Object = manager_units[index]
		if is_instance_valid(old_unit) and old_unit is Node and old_unit.has_meta("sf_campaign_enemy"):
			_units.erase(old_unit.get_instance_id())
			manager_units.remove_at(index)
			(old_unit as Node).queue_free()

	var templates: Array[Node3D] = []
	for candidate in manager_units:
		if is_instance_valid(candidate) and candidate is Node3D and _has_prop(candidate, "team") and _has_prop(candidate, "archetype") and int(candidate.get("team")) == 0:
			templates.append(candidate as Node3D)
	if templates.is_empty():
		_campaign_active = false
		_campaign_status.text = "先部署至少一支蓝方机甲部队，再开启战役章节。"
		_play_sfx("deny", _battle_center(), -6.0)
		return

	if "外环" in label:
		set_battlefield(0)
	elif "泰坦" in label:
		set_battlefield(1)
	elif "奇点" in label or "黑域" in label:
		set_battlefield(2)
	elif "母舰" in label or "星环" in label:
		set_battlefield(4)
	elif "皓动神" in label:
		set_battlefield(3)

	var root: Node = get_tree().current_scene
	if root == null:
		root = manager
	if root == null:
		_campaign_status.text = "无法载入战场场景。"
		return
	var unit_script := load("res://scripts/unit.gd") as Script
	if unit_script == null:
		_campaign_status.text = "战役单位资源缺失。"
		return

	var enemy_team := 1
	var created_enemies := 0
	var center := _battle_center()
	for i in range(amount):
		var source: Node3D = templates[i % templates.size()]
		var spawned := unit_script.new() as Node3D
		if spawned == null or not spawned.has_method("setup"):
			continue
		var archetype := String(source.get("archetype"))
		spawned.call("setup", archetype, enemy_team)
		root.add_child(spawned)
		spawned.global_position = center + Vector3(float((i % 6) - 2.5) * 3.6, 0.0, -25.0 - float(i / 6) * 3.4)
		if _has_prop(spawned, "is_air_unit") and bool(spawned.get("is_air_unit")) and _has_prop(spawned, "hover_height"):
			spawned.global_position.y = float(spawned.get("hover_height"))
		spawned.set_meta("sf_campaign_enemy", true)
		spawned.add_to_group("battle_units")
		spawned.set("battle_active", bool(manager.get("battle_started")))
		if _has_prop(spawned, "target"):
			spawned.set("target", null)
		if _has_prop(spawned, "attack_clock"):
			spawned.set("attack_clock", 0.0)
		if _has_prop(spawned, "retarget_clock"):
			spawned.set("retarget_clock", 0.0)
		manager_units.append(spawned)
		if spawned.has_signal("eliminated") and manager.has_method("_on_unit_eliminated"):
			spawned.connect("eliminated", Callable(manager, "_on_unit_eliminated"))
		_register_unit(spawned)
		created_enemies += 1

	if "皓动神" in label:
		deploy_haodong_shen()
	_campaign_targets_remaining = created_enemies
	_campaign_active = created_enemies > 0
	if created_enemies <= 0:
		_campaign_status.text = label + "：敌军生成失败，请重新部署后重试。"
		return
	_campaign_status.text = label + "：敌军 " + str(created_enemies) + " 名 · 全歼目标"
	_campaign_panel.visible = false
	if manager.has_method("_refresh_ui"):
		manager.call("_refresh_ui")
	_play_sfx("launch", _battle_center(), -5.0)

func _campaign_enemy_lost(data: Dictionary) -> void:
	if not _campaign_active or not bool(data.get("campaign_enemy", false)) or bool(data.get("enemy_counted", false)):
		return
	data["enemy_counted"] = true
	_campaign_targets_remaining = maxi(0, _campaign_targets_remaining - 1)
	if is_instance_valid(_campaign_status):
		_campaign_status.text = "战役目标：敌军剩余 " + str(_campaign_targets_remaining)
	if _campaign_targets_remaining <= 0:
		_campaign_active = false
		if is_instance_valid(_campaign_status):
			_campaign_status.text = "章节完成 · " + str(Time.get_datetime_string_from_system(false, true))
		_announce_banner("战役目标完成", "敌方增援已全部歼灭", Color(0.28, 0.95, 0.7))
		_play_sfx("haodong_land", _battle_center(), -3.0)

func _build_sounds() -> void:
	_sounds["shot"] = _make_sound(0.16, 760.0, 240.0, 0.34, 0.14)
	_sounds["hit"] = _make_sound(0.22, 190.0, 72.0, 0.55, 0.42)
	_sounds["impact"] = _make_sound(0.72, 110.0, 36.0, 0.78, 0.9)
	_sounds["fall"] = _make_sound(0.66, 180.0, 45.0, 0.62, 0.65)
	_sounds["dimensional"] = _make_sound(1.8, 54.0, 18.0, 0.84, 0.88)
	_sounds["proton"] = _make_sound(1.2, 180.0, 980.0, 0.76, 0.58)
	_sounds["launch"] = _make_sound(0.38, 260.0, 90.0, 0.45, 0.4)
	_sounds["deny"] = _make_sound(0.16, 160.0, 90.0, 0.2, 0.25)
	_sounds["haodong"] = _make_haodong_sound(3.35)
	_sounds["haodong_land"] = _make_sound(1.45, 72.0, 32.0, 0.9, 0.9)
	_sounds["haodong_fire"] = _make_sound(0.82, 1450.0, 85.0, 0.8, 0.55)

func _make_sound(duration: float, f0: float, f1: float, tone_mix: float, noise_mix: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(duration * float(rate))
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(maxi(1, count - 1))
		var envelope := pow(1.0 - t, 1.8) * minf(1.0, t * 22.0)
		var freq := lerpf(f0, f1, t)
		var tone := sin(TAU * freq * t * duration)
		var noise := _rng.randf_range(-1.0, 1.0)
		var sample := (tone * tone_mix + sin(TAU * freq * 0.47 * t * duration) * 0.22 + noise * noise_mix * (1.0 - t)) * envelope
		bytes.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 28000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = bytes
	return wav

func _play_sfx(kind: String, at: Vector3, volume: float) -> void:
	if not _sounds.has(kind):
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = _sounds[kind]
	player.volume_db = volume
	player.unit_size = 7.0
	player.max_distance = 130.0
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_fx_root.add_child(player)
	player.global_position = at
	player.finished.connect(player.queue_free)
	player.play()

func _on_battlefield_selected(index: int) -> void:
	set_battlefield(index)

func _battlefield_palette(index: int) -> Array:
	match index:
		0:
			return [Color(0.08, 0.52, 0.9), Color(0.2, 0.92, 1.0), Color(0.05, 0.12, 0.24)]
		1:
			return [Color(0.95, 0.31, 0.07), Color(1.0, 0.72, 0.2), Color(0.22, 0.055, 0.025)]
		2:
			return [Color(0.52, 0.16, 0.92), Color(0.86, 0.36, 1.0), Color(0.075, 0.035, 0.16)]
		3:
			return [Color(0.34, 0.72, 0.92), Color(0.82, 0.96, 1.0), Color(0.1, 0.22, 0.36)]
		_:
			return [Color(0.16, 0.72, 0.62), Color(0.55, 1.0, 0.88), Color(0.025, 0.14, 0.16)]

func set_battlefield(index: int) -> void:
	_map_index = posmod(index, BATTLEFIELD_NAMES.size())
	var world: Node = get_tree().current_scene
	if world == null:
		world = get_tree().root
	if is_instance_valid(_map_root):
		_map_root.queue_free()
	_map_root = Node3D.new()
	_map_root.name = "STARFRONT_Battlefield"
	world.add_child(_map_root)
	var palette := _battlefield_palette(_map_index)
	var primary: Color = palette[0]
	var glow: Color = palette[1]
	var dark: Color = palette[2]
	var center := _battle_center()

	var floor_overlay := MeshInstance3D.new()
	floor_overlay.name = "BiomeFloorOverlay"
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(150.0, 150.0)
	floor_overlay.mesh = floor_mesh
	var floor_mat := _material(primary, 0.55, 0.16)
	floor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	floor_overlay.material_override = floor_mat
	_map_root.add_child(floor_overlay)
	floor_overlay.global_position = center + Vector3(0.0, -0.025, 0.0)

	var outer_ring := MeshInstance3D.new()
	outer_ring.name = "ArenaPerimeter"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 47.0
	ring_mesh.outer_radius = 47.7
	outer_ring.mesh = ring_mesh
	outer_ring.material_override = _material(glow, 2.6)
	_map_root.add_child(outer_ring)
	outer_ring.global_position = center + Vector3(0.0, 0.08, 0.0)

	# Peripheral megastructures leave the central deployment zone clear.
	for i in range(22):
		var angle := TAU * float(i) / 22.0 + _rng.randf_range(-0.08, 0.08)
		var radius := _rng.randf_range(39.0, 59.0)
		var height := _rng.randf_range(5.0, 13.0)
		var position := center + Vector3(cos(angle) * radius, height * 0.5, sin(angle) * radius)
		var tower := MeshInstance3D.new()
		var tower_mesh := CylinderMesh.new()
		tower_mesh.top_radius = _rng.randf_range(0.12, 0.48)
		tower_mesh.bottom_radius = _rng.randf_range(0.9, 1.8)
		tower_mesh.height = height
		tower.mesh = tower_mesh
		tower.material_override = _material(dark if i % 3 == 0 else primary.darkened(0.35), 0.75)
		_map_root.add_child(tower)
		tower.global_position = position
		tower.rotation.y = angle
		var crown := MeshInstance3D.new()
		var crown_mesh := TorusMesh.new()
		crown_mesh.inner_radius = 0.8
		crown_mesh.outer_radius = 1.05
		crown.mesh = crown_mesh
		crown.material_override = _material(glow, 3.2)
		_map_root.add_child(crown)
		crown.global_position = position + Vector3(0.0, height * 0.48, 0.0)
		crown.scale = Vector3.ONE * _rng.randf_range(0.8, 1.5)

	# Crystalline pylons and ruins give each biome a different silhouette.
	for i in range(14):
		var angle := TAU * (float(i) + 0.5) / 14.0
		var radius := _rng.randf_range(32.0, 55.0)
		var height := _rng.randf_range(2.5, 7.5)
		var crystal := MeshInstance3D.new()
		var crystal_mesh := CylinderMesh.new()
		crystal_mesh.top_radius = 0.025
		crystal_mesh.bottom_radius = _rng.randf_range(0.45, 1.1)
		crystal_mesh.height = height
		crystal.mesh = crystal_mesh
		crystal.material_override = _material(glow if i % 2 == 0 else primary, 2.7)
		_map_root.add_child(crystal)
		crystal.global_position = center + Vector3(cos(angle) * radius, height * 0.5, sin(angle) * radius)
		crystal.rotation_degrees = Vector3(_rng.randf_range(-12.0, 12.0), rad_to_deg(angle), _rng.randf_range(-14.0, 14.0))

	# Broken plates and energy conduits form readable lanes around the arena.
	for i in range(12):
		var angle := TAU * float(i) / 12.0
		var lane := MeshInstance3D.new()
		var lane_mesh := BoxMesh.new()
		lane_mesh.size = Vector3(13.0, 0.08, 0.18)
		lane.mesh = lane_mesh
		lane.material_override = _material(glow, 2.8)
		_map_root.add_child(lane)
		lane.global_position = center + Vector3(cos(angle) * 23.0, 0.09, sin(angle) * 23.0)
		lane.rotation.y = angle

	for i in range(5):
		var light := OmniLight3D.new()
		light.light_color = glow
		light.light_energy = 1.3
		light.omni_range = 22.0
		_map_root.add_child(light)
		var angle := TAU * float(i) / 5.0
		light.global_position = center + Vector3(cos(angle) * 34.0, 9.0, sin(angle) * 34.0)

	_build_battlefield_landmark(center, primary, glow, dark)
	_build_battlefield_cover(center, primary, glow, dark)
	var subtitle := "地形环带已重构 · 中央布阵区保持开放"
	_announce_banner("战场切换 · " + BATTLEFIELD_NAMES[_map_index], subtitle, glow)

func _announce_banner(heading: String, subheading: String, color: Color) -> void:
	if not is_instance_valid(_hud):
		return
	var panel := VBoxContainer.new()
	panel.name = "STARFRONT_Announcement"
	panel.anchor_left = 0.12
	panel.anchor_right = 0.88
	panel.anchor_top = 0.12
	panel.anchor_bottom = 0.12
	panel.offset_top = 0.0
	panel.offset_bottom = 78.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(panel)
	var title := Label.new()
	title.text = heading
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 27)
	title.add_theme_color_override("font_color", color)
	title.add_theme_color_override("font_outline_color", Color(0.01, 0.025, 0.07, 1.0))
	title.add_theme_constant_override("outline_size", 7)
	panel.add_child(title)
	var detail := Label.new()
	detail.text = subheading
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.add_theme_font_size_override("font_size", 13)
	detail.add_theme_color_override("font_color", Color(0.78, 0.9, 1.0))
	panel.add_child(detail)
	panel.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.22)
	tween.tween_interval(1.8)
	tween.tween_property(panel, "modulate:a", 0.0, 0.7)
	tween.tween_callback(panel.queue_free)

func deploy_haodong_shen() -> void:
	if _hero_ref != null:
		var previous: Object = _hero_ref.get_ref()
		if is_instance_valid(previous):
			if _has_prop(previous, "hp") and float(previous.get("hp")) > 0.0:
				_announce_banner("皓动神已在战场", "万机归一核心保持在线", Color(0.2, 0.94, 1.0))
				return
	var world: Node = get_tree().current_scene
	if world == null:
		world = get_tree().root
	var hero_script := load("res://scripts/haodong_shen_unit.gd") as Script
	if hero_script == null:
		push_error("HAODONG SHEN: unit script missing")
		return
	var hero := hero_script.new() as CharacterBody3D
	if hero == null:
		push_error("HAODONG SHEN: unit instance failed")
		return
	hero.set("team", 0)
	world.add_child(hero)
	var landing := _battle_center() + Vector3(0.0, 0.0, -4.0)
	hero.global_position = landing + Vector3(0.0, 27.0, 0.0)
	_hero_ref = weakref(hero)
	_haodong_arrival(hero, landing)

func _haodong_arrival(hero: CharacterBody3D, landing: Vector3) -> void:
	_play_sfx("haodong", landing + Vector3(0.0, 12.0, 0.0), -1.0)
	var column := MeshInstance3D.new()
	var column_mesh := CylinderMesh.new()
	column_mesh.top_radius = 0.22
	column_mesh.bottom_radius = 5.2
	column_mesh.height = 30.0
	column.mesh = column_mesh
	column.material_override = _material(Color(0.22, 0.86, 1.0), 8.0, 0.72)
	_fx_root.add_child(column)
	column.global_position = landing + Vector3(0.0, 14.0, 0.0)
	column.scale = Vector3(0.06, 1.0, 0.06)
	var column_tween := create_tween()
	column_tween.tween_property(column, "scale", Vector3.ONE, 0.42).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	column_tween.tween_interval(1.35)
	column_tween.tween_property(column, "scale", Vector3(0.02, 1.0, 0.02), 0.45)
	column_tween.tween_callback(column.queue_free)
	_ring(landing, Color(0.23, 0.86, 1.0), 24.0, 2.0)
	_ring(landing + Vector3(0.0, 4.5, 0.0), Color(0.8, 0.42, 1.0), 13.0, 1.8)
	_ring(landing + Vector3(0.0, 8.5, 0.0), Color(1.0, 0.76, 0.25), 8.0, 1.55)
	_spawn_particles(landing, Color(0.25, 0.9, 1.0), 170, 1.8, 15.0)
	_spawn_particles(landing + Vector3(0.0, 9.0, 0.0), Color(0.88, 0.55, 1.0), 80, 1.15, 8.5)
	_flash(landing + Vector3(0.0, 7.0, 0.0), Color(0.25, 0.9, 1.0), 18.0, 42.0, 1.35)
	var landing_tween := create_tween()
	landing_tween.tween_property(hero, "global_position", landing, 2.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	landing_tween.tween_callback(_haodong_landed.bind(hero, landing))
	_announce_banner("皓动神 · 万机归一", "所有机甲协议融合完成 / 终极战斗体已降临", Color(0.32, 0.94, 1.0))

func _haodong_landed(hero: CharacterBody3D, landing: Vector3) -> void:
	if not is_instance_valid(hero):
		return
	if hero.has_method("finish_deployment"):
		hero.call("finish_deployment")
	_play_sfx("haodong_land", landing, -1.0)
	_spawn_particles(landing, Color(0.28, 0.9, 1.0), 230, 1.25, 19.0)
	_spawn_particles(landing + Vector3(0.0, 2.5, 0.0), Color(1.0, 0.72, 0.25), 110, 0.9, 12.0)
	_ring(landing, Color(0.22, 0.86, 1.0), 34.0, 1.25)
	_ring(landing, Color(1.0, 0.68, 0.22), 18.0, 0.95)
	_flash(landing, Color(0.24, 0.88, 1.0), 22.0, 56.0, 0.65)

func hero_attack(attacker: Node3D, target: Node3D) -> void:
	if not is_instance_valid(attacker) or not is_instance_valid(target):
		return
	var origin := attacker.global_position + Vector3(0.0, 6.0, -0.9)
	var destination := target.global_position + Vector3(0.0, 2.5, 0.0)
	var direction := destination - origin
	var length := maxf(1.0, direction.length())
	for shot in range(3):
		var beam := MeshInstance3D.new()
		var beam_mesh := BoxMesh.new()
		beam_mesh.size = Vector3(0.42 - float(shot) * 0.06, 0.42 - float(shot) * 0.06, length)
		beam.mesh = beam_mesh
		var beam_color := Color(0.2, 0.88, 1.0) if shot != 1 else Color(1.0, 0.72, 0.24)
		beam.material_override = _material(beam_color, 7.5)
		_fx_root.add_child(beam)
		beam.global_position = origin + direction * (0.5 + float(shot - 1) * 0.035)
		beam.look_at(destination + Vector3(0.0, float(shot - 1) * 0.35, 0.0), Vector3.UP)
		var tween := create_tween()
		tween.tween_interval(0.18 + float(shot) * 0.04)
		tween.tween_callback(beam.queue_free)
	_spawn_particles(destination, Color(0.25, 0.9, 1.0), 42, 0.55, 9.0)
	_flash(destination, Color(0.23, 0.89, 1.0), 7.5, 18.0, 0.28)
	_ring(destination, Color(0.8, 0.42, 1.0), 5.0, 0.48)
	_play_sfx("haodong_fire", origin, -2.0)
	if target.has_method("receive_damage"):
		target.call("receive_damage", 2600.0)
	elif target.has_method("take_damage"):
		target.call("take_damage", 2600.0)

func _make_haodong_sound(duration: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(duration * float(rate))
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(maxi(1, count - 1))
		var fade_in := minf(1.0, t * 5.0)
		var envelope := fade_in * pow(1.0 - t, 0.72)
		var low_freq := 42.0 + 18.0 * sin(t * 2.4)
		var chord := sin(TAU * (110.0 + 26.0 * t) * t)
		var overtone := sin(TAU * (220.0 + 70.0 * t) * t + 0.4)
		var choir := sin(TAU * 329.63 * t) * 0.24 + sin(TAU * 440.0 * t) * 0.18
		var sub := sin(TAU * low_freq * t) * 0.5
		var shimmer := sin(TAU * (760.0 + 340.0 * t) * t) * 0.11
		var sample := (sub + chord * 0.48 + overtone * 0.32 + choir + shimmer) * envelope * 0.82
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 27000.0))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = rate
	wave.stereo = false
	wave.data = data
	return wave

func _build_battlefield_landmark(center: Vector3, primary: Color, glow: Color, dark: Color) -> void:
	match _map_index:
		0:
			# Quantum Rift: twin vertical phase gates and a segmented bridge spine.
			for side in [-1.0, 1.0]:
				var gate := MeshInstance3D.new()
				var gate_mesh := TorusMesh.new()
				gate_mesh.inner_radius = 9.0
				gate_mesh.outer_radius = 9.7
				gate.mesh = gate_mesh
				gate.material_override = _material(glow, 4.2)
				_map_root.add_child(gate)
				gate.global_position = center + Vector3(side * 42.0, 12.0, -52.0)
				gate.rotation_degrees = Vector3(90.0, 0.0, side * 12.0)
				var pylon := MeshInstance3D.new()
				var pylon_mesh := BoxMesh.new()
				pylon_mesh.size = Vector3(1.3, 24.0, 1.5)
				pylon.mesh = pylon_mesh
				pylon.material_override = _material(primary, 1.1)
				_map_root.add_child(pylon)
				pylon.global_position = center + Vector3(side * 42.0, 12.0, -52.0)
			for i in range(9):
				var shard := MeshInstance3D.new()
				var shard_mesh := BoxMesh.new()
				shard_mesh.size = Vector3(3.0, 0.35, 1.15)
				shard.mesh = shard_mesh
				shard.material_override = _material(glow, 2.4)
				_map_root.add_child(shard)
				shard.global_position = center + Vector3(0.0, 1.0 + float(i % 3) * 0.5, -34.0 - float(i) * 2.0)
				shard.rotation.y = float(i) * 0.16
		1:
			# Stellar Forge: furnace stack, molten conduits and exhaust crowns.
			var furnace := MeshInstance3D.new()
			var furnace_mesh := CylinderMesh.new()
			furnace_mesh.top_radius = 3.0
			furnace_mesh.bottom_radius = 6.5
			furnace_mesh.height = 24.0
			furnace.mesh = furnace_mesh
			furnace.material_override = _material(dark, 0.6)
			_map_root.add_child(furnace)
			furnace.global_position = center + Vector3(0.0, 12.0, -55.0)
			for i in range(4):
				var conduit := MeshInstance3D.new()
				var conduit_mesh := CylinderMesh.new()
				conduit_mesh.top_radius = 0.28
				conduit_mesh.bottom_radius = 0.42
				conduit_mesh.height = 19.0
				conduit.mesh = conduit_mesh
				conduit.material_override = _material(glow, 3.6)
				_map_root.add_child(conduit)
				var angle := TAU * float(i) / 4.0
				conduit.global_position = center + Vector3(cos(angle) * 7.5, 10.0, -55.0 + sin(angle) * 7.5)
			var furnace_ring := MeshInstance3D.new()
			var furnace_ring_mesh := TorusMesh.new()
			furnace_ring_mesh.inner_radius = 6.0
			furnace_ring_mesh.outer_radius = 6.7
			furnace_ring.mesh = furnace_ring_mesh
			furnace_ring.material_override = _material(Color(1.0, 0.36, 0.08), 5.0)
			_map_root.add_child(furnace_ring)
			furnace_ring.global_position = center + Vector3(0.0, 18.0, -55.0)
		2:
			# Three-Body Dark Domain: a suspended singularity with tilted orbit rings.
			var singularity := MeshInstance3D.new()
			var singularity_mesh := SphereMesh.new()
			singularity_mesh.radius = 5.1
			singularity_mesh.height = 10.2
			singularity.mesh = singularity_mesh
			singularity.material_override = _material(Color(0.015, 0.005, 0.035), 2.2)
			_map_root.add_child(singularity)
			singularity.global_position = center + Vector3(0.0, 17.0, -54.0)
			for i in range(3):
				var orbit := MeshInstance3D.new()
				var orbit_mesh := TorusMesh.new()
				orbit_mesh.inner_radius = 8.8 + float(i) * 1.7
				orbit_mesh.outer_radius = orbit_mesh.inner_radius + 0.42
				orbit.mesh = orbit_mesh
				orbit.material_override = _material(glow if i != 1 else Color(0.9, 0.36, 1.0), 3.5)
				_map_root.add_child(orbit)
				orbit.global_position = singularity.global_position
				orbit.rotation_degrees = Vector3(25.0 + float(i) * 37.0, float(i) * 48.0, 12.0)
			for i in range(8):
				var shard := MeshInstance3D.new()
				var shard_mesh := CylinderMesh.new()
				shard_mesh.top_radius = 0.02
				shard_mesh.bottom_radius = 0.85
				shard_mesh.height = 4.5
				shard.mesh = shard_mesh
				shard.material_override = _material(glow, 2.5)
				_map_root.add_child(shard)
				var angle := TAU * float(i) / 8.0
				shard.global_position = center + Vector3(cos(angle) * 14.0, 14.0 + sin(angle * 2.0) * 3.0, -54.0 + sin(angle) * 14.0)
				shard.rotation_degrees = Vector3(0.0, rad_to_deg(angle), 18.0)
		3:
			# Frozen Moon Sea: a towering crystal and a ring of fractured ice plates.
			var ice_spire := MeshInstance3D.new()
			var ice_mesh := CylinderMesh.new()
			ice_mesh.top_radius = 0.04
			ice_mesh.bottom_radius = 5.0
			ice_mesh.height = 31.0
			ice_spire.mesh = ice_mesh
			ice_spire.material_override = _material(glow, 3.6)
			_map_root.add_child(ice_spire)
			ice_spire.global_position = center + Vector3(0.0, 15.5, -54.0)
			for i in range(12):
				var ice_plate := MeshInstance3D.new()
				var ice_plate_mesh := BoxMesh.new()
				ice_plate_mesh.size = Vector3(_rng.randf_range(2.5, 5.0), _rng.randf_range(4.0, 9.0), 0.65)
				ice_plate.mesh = ice_plate_mesh
				ice_plate.material_override = _material(primary, 1.7)
				_map_root.add_child(ice_plate)
				var angle := TAU * float(i) / 12.0
				ice_plate.global_position = center + Vector3(cos(angle) * 18.0, 2.5 + _rng.randf_range(0.0, 3.0), -54.0 + sin(angle) * 18.0)
				ice_plate.rotation_degrees = Vector3(_rng.randf_range(-12.0, 12.0), rad_to_deg(angle), _rng.randf_range(-18.0, 18.0))
		4:
			# Ring Carrier: a colossal overhead dread-carrier silhouette above the far edge.
			var hull := MeshInstance3D.new()
			var hull_mesh := BoxMesh.new()
			hull_mesh.size = Vector3(34.0, 4.2, 13.0)
			hull.mesh = hull_mesh
			hull.material_override = _material(dark, 0.9)
			_map_root.add_child(hull)
			hull.global_position = center + Vector3(0.0, 37.0, -58.0)
			var prow := MeshInstance3D.new()
			var prow_mesh := CylinderMesh.new()
			prow_mesh.top_radius = 0.12
			prow_mesh.bottom_radius = 5.0
			prow_mesh.height = 15.0
			prow.mesh = prow_mesh
			prow.material_override = _material(primary, 1.0)
			_map_root.add_child(prow)
			prow.global_position = center + Vector3(0.0, 36.5, -48.0)
			prow.rotation_degrees.x = 90.0
			for side in [-1.0, 1.0]:
				var wing := MeshInstance3D.new()
				var wing_mesh := BoxMesh.new()
				wing_mesh.size = Vector3(20.0, 0.8, 5.0)
				wing.mesh = wing_mesh
				wing.material_override = _material(primary, 1.2)
				_map_root.add_child(wing)
				wing.global_position = center + Vector3(side * 20.0, 35.0, -60.0)
				wing.rotation_degrees.z = side * -7.0
				var engine := MeshInstance3D.new()
				var engine_mesh := CylinderMesh.new()
				engine_mesh.top_radius = 1.15
				engine_mesh.bottom_radius = 1.4
				engine_mesh.height = 2.3
				engine.mesh = engine_mesh
				engine.material_override = _material(glow, 4.6)
				_map_root.add_child(engine)
				engine.global_position = center + Vector3(side * 13.0, 34.8, -65.0)

func _add_battlefield_cover(center: Vector3, offset: Vector3, size: Vector3, tint: Color, yaw: float = 0.0) -> void:
	var body := StaticBody3D.new()
	body.name = "BattlefieldCover"
	body.collision_layer = 1
	body.collision_mask = 2
	_map_root.add_child(body)
	body.global_position = center + offset + Vector3(0.0, size.y * 0.5, 0.0)
	body.rotation.y = yaw
	var collision := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	collision.shape = box_shape
	body.add_child(collision)
	var shell := MeshInstance3D.new()
	var shell_mesh := BoxMesh.new()
	shell_mesh.size = size
	shell.mesh = shell_mesh
	shell.material_override = _material(tint, 0.7)
	body.add_child(shell)
	var light_strip := MeshInstance3D.new()
	var strip_mesh := BoxMesh.new()
	strip_mesh.size = Vector3(maxf(0.3, size.x * 0.84), 0.12, maxf(0.18, size.z * 0.88))
	light_strip.mesh = strip_mesh
	light_strip.position.y = size.y * 0.31
	light_strip.material_override = _material(Color(0.18, 0.88, 1.0), 3.0)
	body.add_child(light_strip)

func _build_battlefield_cover(center: Vector3, primary: Color, glow: Color, dark: Color) -> void:
	# Solid cover sits on the outer lanes, preserving a wide, simple deployment zone.
	match _map_index:
		0:
			for side in [-1.0, 1.0]:
				_add_battlefield_cover(center, Vector3(side * 24.0, 0.0, -13.0), Vector3(3.6, 8.0, 13.0), dark, side * -0.12)
				_add_battlefield_cover(center, Vector3(side * 24.0, 0.0, 13.0), Vector3(3.6, 6.0, 10.0), primary.darkened(0.28), side * 0.12)
		1:
			for side in [-1.0, 1.0]:
				for fore in [-1.0, 1.0]:
					_add_battlefield_cover(center, Vector3(side * 23.0, 0.0, fore * 21.0), Vector3(5.2, 10.0, 5.2), dark, side * fore * 0.18)
		2:
			for i in range(8):
				var angle := TAU * float(i) / 8.0
				var radius := 21.0 + float(i % 2) * 2.0
				var offset := Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
				_add_battlefield_cover(center, offset, Vector3(4.2, 2.8 + float(i % 3), 6.5), dark if i % 2 == 0 else primary.darkened(0.3), angle)
		3:
			for side in [-1.0, 1.0]:
				for segment in range(3):
					var z := -16.0 + float(segment) * 16.0
					_add_battlefield_cover(center, Vector3(side * 26.0, 0.0, z), Vector3(4.4, 7.5, 12.0), primary, side * 0.08)
		4:
			for side in [-1.0, 1.0]:
				_add_battlefield_cover(center, Vector3(side * 24.0, 0.0, -20.0), Vector3(11.0, 6.0, 4.5), dark, side * -0.06)
				_add_battlefield_cover(center, Vector3(side * 24.0, 0.0, 17.0), Vector3(8.0, 5.0, 4.0), primary.darkened(0.28), side * 0.08)
