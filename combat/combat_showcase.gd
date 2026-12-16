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
var _campaign_active := false
var _campaign_targets_remaining := 0
var _map_root: Node3D
var _map_index := 0
var _map_button: Button
var _boss_skill_button: Button
var _haodongshen_ref: WeakRef
const BATTLE_MAPS := ["霜环前哨", "熔炉星港", "奇点遗迹", "母舰坞站", "破碎月海", "幽蓝星云", "终焉核心"]

func _ready() -> void:
	_rng.randomize()
	get_tree().node_added.connect(_on_node_added)
	_fx_root = Node3D.new()
	_fx_root.name = "STARFRONT_CombatFX"
	get_tree().root.add_child.call_deferred(_fx_root)
	_build_sounds()
	call_deferred("_scan_scene")
	call_deferred("_build_hud")
	call_deferred("_build_battle_map", 0)

func _process(delta: float) -> void:
	_scan_clock -= delta
	if _scan_clock <= 0.0:
		_scan_clock = SCAN_INTERVAL
		_scan_scene()
	_update_projectiles(delta)
	_update_units()
	if is_instance_valid(_hud):
		_hud.visible = not _units.is_empty()
	var boss_obj: Object = _haodongshen_ref.get_ref() if _haodongshen_ref != null else null
	if _boss_skill_button != null:
		_boss_skill_button.disabled = not is_instance_valid(boss_obj)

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
	var power := _number(node, "damage", _number(node, "base_damage", 20.0))
	if power >= 220.0:
		return Color(1.0, 0.22, 0.055)
	if power >= 100.0:
		return Color(0.9, 0.25, 1.0)
	if power >= 50.0:
		return Color(1.0, 0.72, 0.16)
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
	var label := (String(node.name) + " " + _script_path(node)).to_lower()
	if "missile" in label or "rocket" in label or power >= 220.0:
		var torpedo := CapsuleMesh.new()
		torpedo.radius = radius * 0.48
		torpedo.height = radius * 4.8
		core.mesh = torpedo
		core.rotation_degrees.x = 90.0
	elif "beam" in label or "laser" in label or power >= 100.0:
		var bolt := CylinderMesh.new()
		bolt.top_radius = radius * 0.18
		bolt.bottom_radius = radius * 0.58
		bolt.height = radius * 4.0
		core.mesh = bolt
		core.rotation_degrees.x = 90.0
	else:
		var sphere := SphereMesh.new()
		sphere.radius = radius
		sphere.height = radius * 2.0
		core.mesh = sphere
	core.material_override = _material(color, 5.5)
	node.add_child(core)
	if power >= 100.0:
		for fin_index in range(4):
			var fin := MeshInstance3D.new()
			var fin_mesh := BoxMesh.new()
			fin_mesh.size = Vector3(radius * 1.5, 0.055, radius * 0.46)
			fin.mesh = fin_mesh
			fin.material_override = _material(color, 3.0, 0.86)
			fin.position = Vector3(0.0, radius * 0.22, -radius * 0.75)
			fin.rotation_degrees.y = float(fin_index) * 90.0
			node.add_child(fin)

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
		_play_sfx("launch" if power >= 100.0 else "shot", node.global_position, -13.0)

func _register_unit(node: Node3D) -> void:
	var id := node.get_instance_id()
	if _units.has(id) or _units.size() > 190 or not _has_prop(node, "hp"):
		return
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
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -236.0
	panel.offset_right = -10.0
	panel.offset_top = 82.0
	panel.offset_bottom = 342.0
	_hud.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var title := Label.new()
	title.text = "战场战术 / 超级武器"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var dim := Button.new()
	dim.text = "二向箔 · 二维化"
	dim.custom_minimum_size = Vector2(208.0, 38.0)
	dim.pressed.connect(play_dimensional_sheet)
	column.add_child(dim)
	var proton := Button.new()
	proton.text = "质子 · 天基贯穿"
	proton.custom_minimum_size = Vector2(208.0, 38.0)
	proton.pressed.connect(_on_proton_pressed)
	column.add_child(proton)
	var boss := Button.new()
	boss.text = "皓动神 · 终极降临"
	boss.custom_minimum_size = Vector2(208.0, 38.0)
	boss.pressed.connect(summon_haodongshen)
	column.add_child(boss)
	_boss_skill_button = Button.new()
	_boss_skill_button.text = "万象归一 · 终极领域"
	_boss_skill_button.custom_minimum_size = Vector2(208.0, 34.0)
	_boss_skill_button.disabled = true
	_boss_skill_button.pressed.connect(haodongshen_ultimate)
	column.add_child(_boss_skill_button)
	_map_button = Button.new()
	_map_button.text = "战区：" + BATTLE_MAPS[_map_index] + " · 切换"
	_map_button.custom_minimum_size = Vector2(208.0, 34.0)
	_map_button.pressed.connect(_cycle_battle_map)
	column.add_child(_map_button)
	var campaign := Button.new()
	campaign.text = "战役章节 ▾"
	campaign.custom_minimum_size = Vector2(208.0, 34.0)
	campaign.pressed.connect(_toggle_campaign_panel)
	column.add_child(campaign)
	_campaign_panel = PanelContainer.new()
	_campaign_panel.visible = false
	_campaign_panel.anchor_left = 0.0
	_campaign_panel.anchor_right = 0.0
	_campaign_panel.offset_left = 10.0
	_campaign_panel.offset_right = 236.0
	_campaign_panel.offset_top = 82.0
	_campaign_panel.offset_bottom = 348.0
	_hud.add_child(_campaign_panel)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(218.0, 224.0)
	_campaign_panel.add_child(scroll)
	var missions := VBoxContainer.new()
	scroll.add_child(missions)
	_campaign_status = Label.new()
	_campaign_status.text = "选择战役章节"
	missions.add_child(_campaign_status)
	_add_campaign_button(missions, "第02章 · 外环封锁", 6)
	_add_campaign_button(missions, "第03章 · 泰坦反击", 4)
	_add_campaign_button(missions, "第04章 · 奇点遗迹", 8)
	_add_campaign_button(missions, "第05章 · 母舰防线", 10)
	_add_campaign_button(missions, "第06章 · 破碎月海", 12)
	_add_campaign_button(missions, "第07章 · 幽蓝星云", 14)
	_add_campaign_button(missions, "第08章 · 终焉核心", 16)

func _toggle_campaign_panel() -> void:
	_campaign_panel.visible = not _campaign_panel.visible

func _add_campaign_button(parent: VBoxContainer, label: String, amount: int) -> void:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(208.0, 34.0)
	button.pressed.connect(_launch_campaign_chapter.bind(label, amount))
	parent.add_child(button)

func _campaign_enemy_lost(data: Dictionary) -> void:
	if not _campaign_active or not bool(data.get("campaign_enemy", false)) or bool(data.get("enemy_counted", false)):
		return
	data.enemy_counted = true
	_campaign_targets_remaining = maxi(0, _campaign_targets_remaining - 1)
	if is_instance_valid(_campaign_status):
		_campaign_status.text = "战役目标：剩余敌军 " + str(_campaign_targets_remaining)
	if _campaign_targets_remaining <= 0:
		_campaign_active = false
		if is_instance_valid(_campaign_status):
			_campaign_status.text = "任务完成 · " + str(Time.get_datetime_string_from_system(false, true))
		_play_sfx("launch", _battle_center(), -1.0)

func _launch_campaign_chapter(label: String, amount: int) -> void:
	var chapter_map := 0
	if "泰坦" in label: chapter_map = 1
	elif "奇点" in label: chapter_map = 2
	elif "母舰" in label: chapter_map = 3
	elif "破碎" in label: chapter_map = 4
	elif "幽蓝" in label: chapter_map = 5
	elif "终焉" in label: chapter_map = 6
	_build_battle_map(chapter_map)
	var templates: Array[Node3D] = []
	var friendly_team := 0
	for data in _units.values():
		var obj: Object = (data.ref as WeakRef).get_ref()
		if is_instance_valid(obj) and obj is Node3D and _has_prop(obj, "team"):
			if int(obj.get("team")) == 0:
				templates.append(obj as Node3D)
	if templates.is_empty():
		for data in _units.values():
			var fallback_obj: Object = (data.ref as WeakRef).get_ref()
			if is_instance_valid(fallback_obj) and fallback_obj is Node3D and _has_prop(fallback_obj, "team"):
				templates.append(fallback_obj as Node3D)
				friendly_team = int(fallback_obj.get("team"))
				break
	if templates.is_empty():
		_campaign_status.text = "先部署双方部队，再选择章节。"
		_play_sfx("deny", _battle_center(), -6.0)
		return
	var root := get_tree().current_scene
	if root == null:
		return
	_campaign_active = true
	_campaign_targets_remaining = amount
	_campaign_status.text = label + " · 目标：歼灭全部敌军"
	for i in range(amount):
		var source: Node3D = templates[i % templates.size()]
		var clone: Node = source.duplicate()
		if not clone is Node3D:
			continue
		root.add_child(clone)
		var spawned := clone as Node3D
		spawned.global_position = source.global_position + Vector3(float((i % 5) - 2) * 2.3, 0.0, -16.0 - float(i / 5) * 2.5)
		spawned.set("team", 1 - friendly_team)
		spawned.set_meta("sf_campaign_enemy", true)
		if _has_prop(spawned, "hp") and _has_prop(spawned, "max_hp"):
			spawned.set("hp", spawned.get("max_hp"))
		if spawned.has_method("stop"):
			spawned.call("stop")
		if _has_prop(spawned, "attack_target"):
			spawned.set("attack_target", null)
		if _has_prop(spawned, "path"):
			spawned.set("path", PackedVector3Array())
	_campaign_status.text = label + "：增援部队已加入"
	_campaign_panel.visible = false
	_play_sfx("launch", _battle_center(), -5.0)

func _build_sounds() -> void:
	_sounds["shot"] = _make_sound(0.16, 760.0, 240.0, 0.34, 0.14)
	_sounds["hit"] = _make_sound(0.22, 190.0, 72.0, 0.55, 0.42)
	_sounds["impact"] = _make_sound(0.72, 110.0, 36.0, 0.78, 0.9)
	_sounds["fall"] = _make_sound(0.66, 180.0, 45.0, 0.62, 0.65)
	_sounds["dimensional"] = _make_sound(1.8, 54.0, 18.0, 0.84, 0.88)
	_sounds["proton"] = _make_sound(1.2, 180.0, 980.0, 0.76, 0.58)
	_sounds["launch"] = _make_sound(0.38, 260.0, 90.0, 0.45, 0.4)
	_sounds["deny"] = _make_sound(0.16, 160.0, 90.0, 0.2, 0.25)
	_sounds["haodongshen"] = _make_sound(3.4, 34.0, 880.0, 0.82, 0.66)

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


# ---------------------------------------------------------------------------
# HAO DONG SHEN — ultimate composite war-mech and seven battlefield layouts
# ---------------------------------------------------------------------------
func _boss_material(color: Color, energy: float = 2.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.88
	mat.roughness = 0.19
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat

func _boss_part(parent: Node3D, part_name: String, mesh: Mesh, at: Vector3, tint: Color, glow: float = 1.5) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = _boss_material(tint, glow)
	part.position = at
	parent.add_child(part)
	return part

func _boss_box(parent: Node3D, part_name: String, size: Vector3, at: Vector3, tint: Color, glow: float = 1.5) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _boss_part(parent, part_name, mesh, at, tint, glow)

func _boss_capsule(parent: Node3D, part_name: String, radius: float, height: float, at: Vector3, tint: Color) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	return _boss_part(parent, part_name, mesh, at, tint, 2.2)

func summon_haodongshen() -> void:
	var existing: Object = _haodongshen_ref.get_ref() if _haodongshen_ref != null else null
	if is_instance_valid(existing):
		_play_sfx("deny", _battle_center(), -3.0)
		return
	var templates: Array[Node3D] = []
	for data in _units.values():
		var obj: Object = (data.ref as WeakRef).get_ref()
		if is_instance_valid(obj) and obj is Node3D and _has_prop(obj, "team") and int(obj.get("team")) == 0:
			templates.append(obj as Node3D)
	if templates.is_empty():
		for data in _units.values():
			var obj: Object = (data.ref as WeakRef).get_ref()
			if is_instance_valid(obj) and obj is Node3D and _has_prop(obj, "team"):
				templates.append(obj as Node3D)
				break
	if templates.is_empty():
		_play_sfx("deny", _battle_center(), -2.0)
		if is_instance_valid(_campaign_status):
			_campaign_status.text = "先部署至少一支部队，才能召唤皓动神。"
		return
	var source := templates[0]
	var clone := source.duplicate()
	if not clone is Node3D:
		return
	var boss := clone as Node3D
	boss.name = "HAO_DONG_SHEN_ULTIMATE"
	if _has_prop(boss, "team"):
		boss.set("team", 0)
	if _has_prop(boss, "max_hp"):
		boss.set("max_hp", 24000.0)
	if _has_prop(boss, "hp"):
		boss.set("hp", 24000.0)
	for property_name in ["damage", "base_damage"]:
		if _has_prop(boss, property_name):
			boss.set(property_name, 1800.0)
	for property_name in ["attack_range", "range"]:
		if _has_prop(boss, property_name):
			boss.set(property_name, 34.0)
	if _has_prop(boss, "move_speed"):
		boss.set("move_speed", float(boss.get("move_speed")) * 1.28)
	if _has_prop(boss, "speed"):
		boss.set("speed", float(boss.get("speed")) * 1.28)
	boss.scale = source.scale * 2.35
	var scene := get_tree().current_scene
	if scene == null:
		return
	scene.add_child(boss)
	var center := _battle_center()
	boss.global_position = center + Vector3(0.0, 0.0, 7.5)
	boss.set_meta("sf_haodongshen", true)
	_attach_quaternius_mech_fusion(boss)
	_build_haodongshen_armor(boss)
	_register_unit(boss)
	_haodongshen_ref = weakref(boss)
	_haodongshen_arrival(boss)
	if is_instance_valid(_campaign_status):
		_campaign_status.text = "皓动神已降临 · 万机归一核心上线"
	_play_sfx("haodongshen", boss.global_position, 1.0)

func _build_haodongshen_armor(boss: Node3D) -> void:
	var rig := Node3D.new()
	rig.name = "HAODONGSHEN_CompositeArmor"
	boss.add_child(rig)
	var obsidian := Color(0.035, 0.075, 0.13)
	var titanium := Color(0.22, 0.36, 0.49)
	var gold := Color(0.95, 0.57, 0.16)
	var cyan := Color(0.12, 0.86, 1.0)
	var violet := Color(0.55, 0.22, 1.0)
	# A broad, layered torso with a visible reactor instead of a single block.
	_boss_box(rig, "胸甲_外层", Vector3(1.75, 1.65, 0.82), Vector3(0.0, 1.9, 0.0), obsidian)
	_boss_box(rig, "胸甲_左肩装甲", Vector3(0.72, 0.72, 0.95), Vector3(-1.12, 2.45, 0.0), titanium)
	_boss_box(rig, "胸甲_右肩装甲", Vector3(0.72, 0.72, 0.95), Vector3(1.12, 2.45, 0.0), titanium)
	_boss_box(rig, "胸甲_金色棱线", Vector3(1.35, 0.12, 0.94), Vector3(0.0, 2.58, 0.0), gold, 3.0)
	var reactor_mesh := SphereMesh.new()
	reactor_mesh.radius = 0.43
	reactor_mesh.height = 0.86
	var reactor := _boss_part(rig, "万机融合核心", reactor_mesh, Vector3(0.0, 1.95, 0.53), cyan, 8.0)
	var reactor_ring := TorusMesh.new()
	reactor_ring.inner_radius = 0.52
	reactor_ring.outer_radius = 0.61
	var ring_a := _boss_part(rig, "核心环_一", reactor_ring, Vector3(0.0, 1.95, 0.55), gold, 5.0)
	ring_a.rotation.x = deg_to_rad(90.0)
	var ring_b := _boss_part(rig, "核心环_二", reactor_ring, Vector3(0.0, 1.95, 0.55), violet, 5.0)
	ring_b.rotation = Vector3(deg_to_rad(90.0), deg_to_rad(60.0), 0.0)
	var ring_tw := create_tween().set_loops()
	ring_tw.tween_property(ring_a, "rotation:z", TAU, 3.8)
	ring_tw.parallel().tween_property(ring_b, "rotation:y", TAU + deg_to_rad(60.0), 5.2)
	# Helmet, slit visor and crown fins.
	_boss_box(rig, "头盔", Vector3(0.82, 0.72, 0.78), Vector3(0.0, 3.05, 0.0), titanium)
	_boss_box(rig, "头盔_面罩", Vector3(0.68, 0.16, 0.84), Vector3(0.0, 3.0, 0.39), cyan, 7.0)
	for side in [-1.0, 1.0]:
		var horn := _boss_box(rig, "冠角", Vector3(0.16, 0.85, 0.2), Vector3(side * 0.48, 3.5, -0.02), gold, 4.0)
		horn.rotation.z = side * deg_to_rad(-22.0)
	# Oversized shoulder pauldrons and articulated arms.
	for side in [-1.0, 1.0]:
		var shoulder := _boss_part(rig, "肩部复合装甲", SphereMesh.new(), Vector3(side * 1.25, 2.55, 0.0), gold, 2.5)
		shoulder.scale = Vector3(0.72, 0.55, 0.75)
		var arm := _boss_capsule(rig, "液压臂", 0.27, 1.25, Vector3(side * 1.42, 1.55, 0.0), titanium)
		arm.rotation.z = side * deg_to_rad(-8.0)
		_boss_box(rig, "前臂刃甲", Vector3(0.46, 0.74, 0.62), Vector3(side * 1.46, 1.1, 0.25), obsidian)
		var blade_mesh := BoxMesh.new()
		blade_mesh.size = Vector3(0.13, 1.55, 0.18)
		var blade := _boss_part(rig, "相位长刃", blade_mesh, Vector3(side * 1.67, 0.62, 0.36), cyan, 6.0)
		blade.rotation.z = side * deg_to_rad(-18.0)
	# Heavy legs with visible knee and shin plating.
	for side in [-1.0, 1.0]:
		_boss_capsule(rig, "腿部动力骨架", 0.31, 1.18, Vector3(side * 0.48, 0.35, 0.0), titanium)
		_boss_box(rig, "膝部装甲", Vector3(0.58, 0.38, 0.66), Vector3(side * 0.48, 0.16, 0.28), gold)
		_boss_box(rig, "胫甲", Vector3(0.62, 0.72, 0.72), Vector3(side * 0.48, -0.25, 0.12), obsidian)
	# Four-part back array: fusion reactor, thrusters and floating fins.
	_boss_box(rig, "背部主机匣", Vector3(1.2, 1.55, 0.72), Vector3(0.0, 2.0, -0.72), obsidian)
	for side in [-1.0, 1.0]:
		var wing := _boss_box(rig, "浮游翼片", Vector3(0.22, 2.0, 0.5), Vector3(side * 1.12, 2.5, -0.88), violet, 4.0)
		wing.rotation.z = side * deg_to_rad(-24.0)
		var thruster_mesh := CylinderMesh.new()
		thruster_mesh.top_radius = 0.16
		thruster_mesh.bottom_radius = 0.32
		thruster_mesh.height = 0.72
		var thruster := _boss_part(rig, "矢量推进器", thruster_mesh, Vector3(side * 0.48, 1.35, -1.0), cyan, 8.0)
		thruster.rotation.x = deg_to_rad(90.0)
	# A giant spinal rail cannon and a floating halo crown.
	var cannon := _boss_box(rig, "天穹轨道炮", Vector3(0.48, 2.1, 0.48), Vector3(0.0, 2.65, -1.48), gold, 4.0)
	cannon.rotation.x = deg_to_rad(-16.0)
	var halo_mesh := TorusMesh.new()
	halo_mesh.inner_radius = 1.72
	halo_mesh.outer_radius = 1.84
	var halo := _boss_part(rig, "统御光环", halo_mesh, Vector3(0.0, 3.1, -0.5), cyan, 7.0)
	halo.rotation.x = deg_to_rad(90.0)
	var halo_tw := create_tween().set_loops()
	halo_tw.tween_property(halo, "rotation:y", TAU, 8.0)
	var light := OmniLight3D.new()
	light.light_color = cyan
	light.light_energy = 5.0
	light.omni_range = 15.0
	rig.add_child(light)
	light.position = Vector3(0.0, 2.0, 0.0)
	var exhaust := CPUParticles3D.new()
	exhaust.amount = 44
	exhaust.lifetime = 0.75
	exhaust.emitting = true
	exhaust.direction = Vector3(0.0, -1.0, 0.0)
	exhaust.spread = 24.0
	exhaust.initial_velocity_min = 1.0
	exhaust.initial_velocity_max = 4.5
	exhaust.gravity = Vector3(0.0, -1.5, 0.0)
	exhaust.scale_amount_min = 0.06
	exhaust.scale_amount_max = 0.22
	exhaust.color = cyan
	var exhaust_mesh := SphereMesh.new()
	exhaust_mesh.radius = 0.08
	exhaust_mesh.height = 0.16
	exhaust.mesh = exhaust_mesh
	rig.add_child(exhaust)
	exhaust.position = Vector3(0.0, 0.75, -1.05)
	exhaust.emitting = true
	reactor.name = "HAODONGSHEN_FUSION_CORE"

func _haodongshen_arrival(boss: Node3D) -> void:
	var at := boss.global_position
	_play_sfx("haodongshen", at, 2.0)
	_flash(at + Vector3.UP * 2.0, Color(0.15, 0.78, 1.0), 24.0, 72.0, 1.8)
	_ring(at, Color(0.12, 0.82, 1.0), 34.0, 2.2)
	_ring(at + Vector3.UP * 0.5, Color(0.95, 0.58, 0.18), 23.0, 1.7)
	_spawn_particles(at + Vector3.UP * 1.2, Color(0.16, 0.78, 1.0), 240, 2.2, 18.0)
	var beam := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.45
	cylinder.bottom_radius = 4.5
	cylinder.height = 48.0
	beam.mesh = cylinder
	beam.material_override = _material(Color(0.18, 0.78, 1.0), 12.0, 0.42)
	_fx_root.add_child(beam)
	beam.global_position = at + Vector3.UP * 24.0
	beam.scale = Vector3(0.12, 1.0, 0.12)
	var tw := create_tween()
	tw.tween_property(beam, "scale", Vector3.ONE, 0.48).set_trans(Tween.TRANS_EXPO)
	tw.tween_interval(0.6)
	tw.tween_property(beam, "scale", Vector3(0.01, 1.0, 0.01), 0.7)
	tw.tween_callback(beam.queue_free)
	var boss_scale := boss.scale
	boss.scale = boss_scale * 0.08
	var appear := create_tween()
	appear.tween_property(boss, "scale", boss_scale, 1.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	appear.parallel().tween_property(boss, "global_position:y", at.y + 0.35, 1.25).set_trans(Tween.TRANS_CUBIC)
	_shake_camera(0.9)

func _shake_camera(strength: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var original := camera.position
	var tw := create_tween()
	for i in range(6):
		tw.tween_property(camera, "position", original + Vector3(_rng.randf_range(-strength, strength), _rng.randf_range(-strength, strength), 0.0), 0.045)
	tw.tween_property(camera, "position", original, 0.12)

func haodongshen_ultimate() -> void:
	var boss_obj: Object = _haodongshen_ref.get_ref() if _haodongshen_ref != null else null
	if not is_instance_valid(boss_obj) or not boss_obj is Node3D:
		return
	var boss := boss_obj as Node3D
	_play_sfx("haodongshen", boss.global_position, 1.0)
	_flash(boss.global_position + Vector3.UP * 2.0, Color(0.55, 0.22, 1.0), 26.0, 84.0, 1.2)
	_ring(boss.global_position, Color(0.55, 0.22, 1.0), 56.0, 1.5)
	_spawn_particles(boss.global_position + Vector3.UP * 2.0, Color(0.55, 0.22, 1.0), 280, 1.7, 21.0)
	var affected := 0
	for data in _units.values():
		var obj: Object = (data.ref as WeakRef).get_ref()
		if not is_instance_valid(obj) or not obj is Node3D or obj == boss:
			continue
		var enemy := obj as Node3D
		if _has_prop(enemy, "team") and int(enemy.get("team")) == 0:
			continue
		if enemy.global_position.distance_to(boss.global_position) <= 52.0:
			if enemy.has_method("take_damage"):
				enemy.call("take_damage", 4200.0)
			elif _has_prop(enemy, "hp"):
				enemy.set("hp", 0.0)
			affected += 1
	if is_instance_valid(_campaign_status):
		_campaign_status.text = "万象归一已释放 · 命中目标 " + str(affected)
	_shake_camera(1.5)

func _cycle_battle_map() -> void:
	_map_index = (_map_index + 1) % BATTLE_MAPS.size()
	_build_battle_map(_map_index)

func _build_battle_map(index: int) -> void:
	_map_index = posmod(index, BATTLE_MAPS.size())
	if is_instance_valid(_map_root):
		_map_root.queue_free()
	var scene := get_tree().current_scene
	if scene == null:
		return
	_map_root = Node3D.new()
	_map_root.name = "STARFRONT_MAP_" + str(_map_index)
	scene.add_child(_map_root)
	var cyan := Color(0.08, 0.72, 1.0)
	var amber := Color(1.0, 0.34, 0.08)
	var violet := Color(0.58, 0.18, 1.0)
	var ice := Color(0.42, 0.88, 1.0)
	var colors := [ice, amber, violet, cyan, Color(0.92, 0.42, 0.18), Color(0.18, 0.38, 1.0), Color(1.0, 0.2, 0.34)]
	var accent: Color = colors[_map_index]
	# Perimeter light lanes frame the playable center; the middle remains open.
	for side in [-1.0, 1.0]:
		_map_block(Vector3(side * 29.0, 0.1, 0.0), Vector3(0.24, 0.18, 58.0), accent, false)
		_map_block(Vector3(0.0, 0.1, side * 29.0), Vector3(58.0, 0.18, 0.24), accent, false)
	# Four cover pylons near the outer perimeter.
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			_map_block(Vector3(x * 24.0, 2.4, z * 24.0), Vector3(2.2, 4.8, 2.2), Color(0.12, 0.2, 0.3), true)
	match _map_index:
		0:
			# Frost ring: crystal spires and a broken orbital arch.
			for i in range(12):
				var angle := TAU * float(i) / 12.0
				var crystal := MeshInstance3D.new()
				var mesh := PrismMesh.new()
				mesh.size = Vector3(1.5, _rng.randf_range(3.0, 8.0), 1.5)
				crystal.mesh = mesh
				crystal.material_override = _boss_material(ice, 3.5)
				_map_root.add_child(crystal)
				crystal.position = Vector3(cos(angle) * 26.0, mesh.size.y * 0.5, sin(angle) * 26.0)
			_map_ring(Vector3.ZERO, 18.0, ice)
		1:
			# Forge port: twin industrial towers and molten energy channels.
			for side in [-1.0, 1.0]:
				_map_block(Vector3(side * 18.0, 6.0, -12.0), Vector3(5.0, 12.0, 5.0), amber, true)
				_map_block(Vector3(side * 18.0, 4.0, 12.0), Vector3(4.0, 8.0, 4.0), gold_color(), true)
				_map_block(Vector3(side * 8.0, 0.12, 0.0), Vector3(0.5, 0.18, 44.0), amber, false)
			_map_ring(Vector3(0.0, 0.2, 0.0), 15.0, amber)
		2:
			# Singularity ruins: three concentric suspended rings and monoliths.
			_map_ring(Vector3(0.0, 5.0, 0.0), 12.0, violet)
			_map_ring(Vector3(0.0, 8.0, 0.0), 18.0, cyan)
			for i in range(8):
				var a := TAU * float(i) / 8.0
				_map_block(Vector3(cos(a) * 22.0, 4.0, sin(a) * 22.0), Vector3(1.8, 8.0, 1.8), violet, true)
		3:
			# Carrier dock: flight-deck rails, hangar gantries and tower lights.
			_map_block(Vector3(0.0, 0.12, -20.0), Vector3(42.0, 0.2, 2.0), cyan, false)
			_map_block(Vector3(0.0, 0.12, 20.0), Vector3(42.0, 0.2, 2.0), cyan, false)
			for side in [-1.0, 1.0]:
				_map_block(Vector3(side * 20.0, 5.0, 0.0), Vector3(3.0, 10.0, 40.0), Color(0.1, 0.2, 0.32), true)
				_map_block(Vector3(side * 14.0, 7.0, -14.0), Vector3(1.0, 14.0, 1.0), cyan, true)
			_map_ring(Vector3.ZERO, 11.0, cyan)
		4:
			# Shattered moon: crater rims and jagged rock cover.
			for i in range(10):
				var a := TAU * float(i) / 10.0
				_map_block(Vector3(cos(a) * 21.0, 1.0, sin(a) * 21.0), Vector3(3.0, 2.0, 3.0), Color(0.32, 0.19, 0.15), true)
			_map_ring(Vector3.ZERO, 17.0, Color(0.92, 0.42, 0.18))
		5:
			# Blue nebula: floating beacon columns and luminous orbital arcs.
			for i in range(14):
				var a := TAU * float(i) / 14.0
				_map_block(Vector3(cos(a) * 25.0, _rng.randf_range(2.0, 7.0), sin(a) * 25.0), Vector3(0.8, 8.0, 0.8), Color(0.16, 0.24, 0.58), true)
			_map_ring(Vector3.ZERO, 20.0, Color(0.18, 0.38, 1.0))
		6:
			# Endgame core: a reactor spire surrounded by seven red pylons.
			_map_block(Vector3(0.0, 6.0, -25.0), Vector3(4.0, 12.0, 4.0), Color(0.24, 0.08, 0.18), true)
			_map_ring(Vector3(0.0, 0.2, 0.0), 14.0, Color(1.0, 0.2, 0.34))
			for i in range(7):
				var a := TAU * float(i) / 7.0
				_map_block(Vector3(cos(a) * 19.0, 5.0, sin(a) * 19.0), Vector3(1.6, 10.0, 1.6), Color(0.34, 0.08, 0.2), true)
	if _map_button != null:
		_map_button.text = "战区：" + BATTLE_MAPS[_map_index] + " · 切换"

func gold_color() -> Color:
	return Color(0.92, 0.52, 0.12)

func _map_block(at: Vector3, size: Vector3, tint: Color, solid: bool) -> void:
	var body: Node3D = StaticBody3D.new() if solid else Node3D.new()
	_map_root.add_child(body)
	body.position = at
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = _boss_material(tint, 2.4)
	body.add_child(visual)
	if solid and body is StaticBody3D:
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		body.add_child(collision)

func _map_ring(at: Vector3, radius: float, tint: Color) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.18
	mesh.outer_radius = radius
	var ring := _boss_part(_map_root, "战区能量环", mesh, at, tint, 4.0)
	ring.rotation.x = deg_to_rad(90.0)

func _attach_quaternius_mech_fusion(boss: Node3D) -> void:
	# Use the real CC0 Quaternius Animated Mech Pack as the visual base.
	# The custom armor and weapons are layered on top as the unique fusion shell.
	var base_path := "res://assets/models/quaternius-library/mech_pack/George.glb"
	if not ResourceLoader.exists(base_path):
		return
	_hide_base_unit_meshes(boss)
	_load_mech_model(boss, "George.glb", "皓动神_主机甲_George", Vector3.ZERO, 0.82, Vector3.ZERO)
	# The other three rigs become fused shoulder guardians and a dorsal weapons core.
	_load_mech_model(boss, "Leela.glb", "融合机甲_左肩_Leela", Vector3(-1.55, 2.35, -0.55), 0.24, Vector3(0.0, deg_to_rad(90.0), 0.0))
	_load_mech_model(boss, "Mike.glb", "融合机甲_右肩_Mike", Vector3(1.55, 2.35, -0.55), 0.24, Vector3(0.0, deg_to_rad(-90.0), 0.0))
	_load_mech_model(boss, "Stan.glb", "融合机甲_背部核心_Stan", Vector3(0.0, 3.0, -1.55), 0.28, Vector3(0.0, PI, 0.0))

func _hide_base_unit_meshes(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).visible = false
		else:
			_hide_base_unit_meshes(child)

func _load_mech_model(parent: Node3D, file_name: String, node_name: String, at: Vector3, scale_value: float, rotation_value: Vector3) -> Node3D:
	var path := "res://assets/models/quaternius-library/mech_pack/" + file_name
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("HAODONGSHEN: model import missing: " + path)
		return null
	var instance := packed.instantiate()
	if not instance is Node3D:
		instance.queue_free()
		return null
	var model := instance as Node3D
	model.name = node_name
	parent.add_child(model)
	model.position = at
	model.rotation = rotation_value
	model.scale = Vector3.ONE * scale_value
	var player := _find_animation_player(model)
	if player != null:
		var clips := player.get_animation_list()
		var selected := ""
		for clip in clips:
			if "idle" in String(clip).to_lower():
				selected = String(clip)
				break
		if selected == "" and not clips.is_empty():
			selected = String(clips[0])
		if selected != "":
			player.play(selected)
	return model

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null
