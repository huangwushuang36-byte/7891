extends CharacterBody3D

var team: int = 0
var hp: float = 18000.0
var max_hp: float = 18000.0
var display_name: String = "皓动神"
var move_speed: float = 5.2
var attack_range: float = 26.0
var attack_interval: float = 3.0
var _attack_clock: float = 1.1
var _scan_clock: float = 0.0
var _target: Node3D
var _dead: bool = false
var _is_deploying: bool = true
var _visual_root: Node3D

const CORE := Color(0.18, 0.93, 1.0)
const GOLD := Color(1.0, 0.72, 0.25)
const WHITE := Color(0.76, 0.91, 1.0)
const VIOLET := Color(0.68, 0.34, 1.0)
const DARK := Color(0.035, 0.075, 0.13)

func _ready() -> void:
	name = "HAODONG_SHEN"
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.22
	safe_margin = 0.04
	add_to_group("sf_combat_unit")
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 1.35
	capsule.height = 8.6
	collision.shape = capsule
	collision.position.y = 4.35
	add_child(collision)
	_visual_root = Node3D.new()
	_visual_root.name = "HAODONG_SHEN_Model"
	add_child(_visual_root)
	_build_model()
	var director := get_node_or_null("/root/CombatShowcase")
	if director != null:
		director.call_deferred("_register_unit", self)

func finish_deployment() -> void:
	_is_deploying = false

func _physics_process(delta: float) -> void:
	if _dead or _is_deploying:
		return
	_scan_clock -= delta
	if _scan_clock <= 0.0:
		_scan_clock = 0.42
		_acquire_target()
	_attack_clock -= delta
	var move_dir := Vector3.ZERO
	if is_instance_valid(_target):
		var offset := _target.global_position - global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance > attack_range * 0.68:
			move_dir = offset.normalized()
		elif _attack_clock <= 0.0:
			_attack_clock = attack_interval
			var director := get_node_or_null("/root/CombatShowcase")
			if director != null and director.has_method("hero_attack"):
				director.call("hero_attack", self, _target)
		if distance > 0.1:
			rotation.y = lerp_angle(rotation.y, atan2(-offset.x, -offset.z), minf(1.0, delta * 4.5))
	velocity.x = move_toward(velocity.x, move_dir.x * move_speed, delta * 10.0)
	velocity.z = move_toward(velocity.z, move_dir.z * move_speed, delta * 10.0)
	if not is_on_floor():
		velocity.y -= 24.0 * delta
	else:
		velocity.y = 0.0
	move_and_slide()
	if is_instance_valid(_visual_root):
		_visual_root.rotation.z = sin(float(Time.get_ticks_msec()) * 0.0017) * 0.012

func _acquire_target() -> void:
	if is_instance_valid(_target):
		if _has_property(_target, "hp") and float(_target.get("hp")) > 0.0 and _has_property(_target, "team") and int(_target.get("team")) != team:
			return
	_target = null
	var best := INF
	for candidate in get_tree().get_nodes_in_group("sf_combat_unit"):
		if not candidate is Node3D or candidate == self:
			continue
		if not _has_property(candidate, "hp") or not _has_property(candidate, "team"):
			continue
		if int(candidate.get("team")) == team or float(candidate.get("hp")) <= 0.0:
			continue
		var distance := global_position.distance_squared_to((candidate as Node3D).global_position)
		if distance < best:
			best = distance
			_target = candidate as Node3D

func _has_property(object: Object, property_name: String) -> bool:
	for property in object.get_property_list():
		if String(property.name) == property_name:
			return true
	return false

func take_damage(amount: float) -> void:
	if _dead:
		return
	hp = maxf(0.0, hp - maxf(0.0, amount))
	if hp <= 0.0:
		_dead = true
		set_physics_process(false)
		var collider := get_node_or_null("CollisionShape3D") as CollisionShape3D
		if collider != null:
			collider.disabled = true
		var fall := create_tween()
		fall.tween_property(_visual_root, "rotation_degrees:z", 72.0, 1.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		fall.parallel().tween_property(_visual_root, "position:y", -1.4, 1.15)
		fall.tween_interval(2.0)
		fall.tween_callback(queue_free)

func _build_model() -> void:
	# Central armored frame and layered chest.
	_box(_visual_root, "CoreFrame", Vector3(2.9, 3.15, 1.85), Vector3(0.0, 5.35, 0.0), DARK)
	_box(_visual_root, "ChestUpper", Vector3(3.25, 1.15, 1.98), Vector3(0.0, 6.28, -0.05), WHITE, Vector3(0.0, 0.0, 0.0), 0.28)
	_box(_visual_root, "ChestLower", Vector3(2.55, 0.78, 1.72), Vector3(0.0, 4.72, -0.05), Color(0.12, 0.25, 0.36))
	_box(_visual_root, "AbdomenGuard", Vector3(1.78, 1.15, 1.42), Vector3(0.0, 4.05, 0.03), WHITE)
	_box(_visual_root, "PelvisArmor", Vector3(2.75, 0.95, 1.7), Vector3(0.0, 3.55, 0.02), Color(0.12, 0.23, 0.34))
	_box(_visual_root, "ChestChevronL", Vector3(1.35, 0.72, 0.22), Vector3(-0.72, 6.2, -1.08), GOLD, Vector3(0.0, 0.0, -24.0), 1.0)
	_box(_visual_root, "ChestChevronR", Vector3(1.35, 0.72, 0.22), Vector3(0.72, 6.2, -1.08), GOLD, Vector3(0.0, 0.0, 24.0), 1.0)
	_sphere(_visual_root, "FusionHeart", Vector3(0.0, 5.55, -1.12), 0.66, CORE, 3.5, Vector3(1.0, 1.0, 0.52))
	_ring(_visual_root, "FusionHeartHalo", Vector3(0.0, 5.55, -1.2), 0.93, CORE, Vector3(90.0, 0.0, 0.0), 2.4)
	_ring(_visual_root, "FusionHeartGoldRing", Vector3(0.0, 5.55, -1.24), 1.16, GOLD, Vector3(90.0, 0.0, 0.0), 1.7)
	for side in [-1.0, 1.0]:
		_box(_visual_root, "ChestSide_" + str(side), Vector3(0.58, 1.58, 1.22), Vector3(side * 1.47, 5.52, -0.06), Color(0.12, 0.3, 0.43), Vector3(0.0, 0.0, side * -10.0))
		_box(_visual_root, "RibLight_" + str(side), Vector3(0.12, 1.38, 0.1), Vector3(side * 1.64, 5.55, -0.72), CORE, Vector3.ZERO, 2.4)

	# Head: narrow visor, crown, and twin swept horns.
	_box(_visual_root, "HeadHelmet", Vector3(1.28, 1.08, 1.14), Vector3(0.0, 7.73, -0.02), Color(0.035, 0.07, 0.12))
	_box(_visual_root, "Visor", Vector3(1.12, 0.22, 0.13), Vector3(0.0, 7.77, -0.63), CORE, Vector3.ZERO, 4.2)
	_box(_visual_root, "FaceGuard", Vector3(0.7, 0.34, 0.18), Vector3(0.0, 7.46, -0.55), WHITE, Vector3.ZERO, 0.55)
	_box(_visual_root, "CrownSpine", Vector3(0.22, 1.18, 0.24), Vector3(0.0, 8.64, 0.02), GOLD, Vector3(0.0, 0.0, 0.0), 2.0)
	for side in [-1.0, 1.0]:
		_box(_visual_root, "CrownWing_" + str(side), Vector3(0.22, 0.85, 0.24), Vector3(side * 0.55, 8.38, 0.0), WHITE, Vector3(0.0, 0.0, side * -32.0), 1.5)
		_box(_visual_root, "JawGuard_" + str(side), Vector3(0.28, 0.48, 0.32), Vector3(side * 0.43, 7.38, -0.46), GOLD)

	# Massive shoulders and twin integrated particle lances.
	for side in [-1.0, 1.0]:
		_sphere(_visual_root, "ShoulderJoint_" + str(side), Vector3(side * 2.05, 6.55, 0.0), 0.69, Color(0.12, 0.26, 0.38), 0.7, Vector3(1.1, 0.9, 1.0))
		_box(_visual_root, "ShoulderShell_" + str(side), Vector3(1.95, 1.25, 1.7), Vector3(side * 2.43, 6.7, 0.0), WHITE, Vector3(0.0, 0.0, side * -8.0), 0.8)
		_box(_visual_root, "ShoulderGlyph_" + str(side), Vector3(1.25, 0.12, 0.12), Vector3(side * 2.42, 7.36, -0.82), GOLD, Vector3(0.0, 0.0, side * -8.0), 2.2)
		_cylinder(_visual_root, "ShoulderLance_" + str(side), 0.42, 0.58, 1.7, Vector3(side * 2.62, 6.7, -1.12), CORE, Vector3(90.0, 0.0, 0.0), 2.8)
		_cylinder(_visual_root, "LanceMuzzle_" + str(side), 0.5, 0.5, 0.18, Vector3(side * 2.62, 6.7, -2.0), GOLD, Vector3(90.0, 0.0, 0.0), 2.0)

	# Arms, gauntlets and an energy edge on the left arm.
	for side in [-1.0, 1.0]:
		_capsule(_visual_root, "UpperArm_" + str(side), 0.43, 1.72, Vector3(side * 2.12, 5.25, 0.04), Color(0.16, 0.31, 0.43), Vector3(0.0, 0.0, side * 8.0))
		_box(_visual_root, "ForearmArmor_" + str(side), Vector3(1.02, 1.72, 1.15), Vector3(side * 2.28, 4.25, -0.13), WHITE, Vector3(0.0, 0.0, side * -7.0), 0.7)
		_box(_visual_root, "ForearmRail_" + str(side), Vector3(0.14, 1.5, 0.14), Vector3(side * 2.28, 4.22, -0.75), CORE, Vector3(0.0, 0.0, side * -7.0), 2.8)
		_sphere(_visual_root, "Elbow_" + str(side), Vector3(side * 2.22, 3.45, 0.02), 0.38, GOLD, 1.4)
		_box(_visual_root, "Gauntlet_" + str(side), Vector3(0.95, 0.7, 1.05), Vector3(side * 2.3, 3.06, -0.1), Color(0.08, 0.18, 0.29))
	# Long, angular quantum blade on the left side.
	_box(_visual_root, "QuantumBlade", Vector3(0.24, 2.65, 0.18), Vector3(-3.03, 3.75, -0.35), CORE, Vector3(0.0, 0.0, -10.0), 4.8)
	_box(_visual_root, "BladeGuard", Vector3(0.9, 0.15, 0.3), Vector3(-2.96, 2.55, -0.35), GOLD, Vector3(0.0, 0.0, -10.0), 1.4)

	# Heavy legs with visibly separated thigh, knee, shin and foot assemblies.
	for side in [-1.0, 1.0]:
		_sphere(_visual_root, "HipJoint_" + str(side), Vector3(side * 0.78, 3.32, 0.0), 0.48, Color(0.1, 0.22, 0.34))
		_box(_visual_root, "Thigh_" + str(side), Vector3(1.06, 1.82, 1.28), Vector3(side * 0.82, 2.75, 0.04), WHITE, Vector3(0.0, 0.0, side * -4.0), 0.7)
		_box(_visual_root, "ThighInset_" + str(side), Vector3(0.2, 1.25, 0.12), Vector3(side * 0.82, 2.78, -0.68), VIOLET, Vector3(0.0, 0.0, side * -4.0), 2.0)
		_sphere(_visual_root, "Knee_" + str(side), Vector3(side * 0.83, 1.82, -0.02), 0.4, GOLD, 1.2)
		_box(_visual_root, "Shin_" + str(side), Vector3(0.98, 1.55, 1.12), Vector3(side * 0.84, 1.02, 0.05), Color(0.12, 0.25, 0.38))
		_box(_visual_root, "ShinBlade_" + str(side), Vector3(0.2, 1.2, 0.13), Vector3(side * 0.84, 1.12, -0.58), CORE, Vector3.ZERO, 2.8)
		_box(_visual_root, "Foot_" + str(side), Vector3(1.38, 0.56, 1.9), Vector3(side * 0.86, 0.35, -0.28), DARK)
		_box(_visual_root, "ToeArmor_" + str(side), Vector3(1.18, 0.22, 0.45), Vector3(side * 0.86, 0.48, -1.13), GOLD, Vector3.ZERO, 1.0)
		_ring(_visual_root, "AnkleRing_" + str(side), Vector3(side * 0.84, 0.68, 0.05), 0.48, CORE, Vector3.ZERO, 2.2)

	# Multi-reactor spinal pack and six segmented back fins.
	for side in [-1.0, 1.0]:
		_cylinder(_visual_root, "BackReactor_" + str(side), 0.58, 0.78, 2.35, Vector3(side * 1.03, 5.55, 1.18), VIOLET, Vector3.ZERO, 1.7)
		_cylinder(_visual_root, "BackThruster_" + str(side), 0.38, 0.48, 0.42, Vector3(side * 1.03, 4.16, 1.18), CORE, Vector3.ZERO, 3.2)
		for fin in range(3):
			var y := 7.05 - float(fin) * 0.74
			var x: float = float(side) * (2.0 + float(fin) * 0.52)
			_box(_visual_root, "BackWing_" + str(side) + "_" + str(fin), Vector3(1.55, 0.3, 0.62), Vector3(x, y, 1.16 + float(fin) * 0.1), WHITE, Vector3(0.0, 0.0, side * (-16.0 - float(fin) * 7.0)), 0.8)
			_box(_visual_root, "BackWingLight_" + str(side) + "_" + str(fin), Vector3(1.2, 0.07, 0.1), Vector3(x, y + 0.18, 0.82 + float(fin) * 0.1), CORE, Vector3(0.0, 0.0, side * (-16.0 - float(fin) * 7.0)), 3.0)
	_ring(_visual_root, "CrownHalo", Vector3(0.0, 9.22, 0.0), 2.28, GOLD, Vector3.ZERO, 2.2)
	_ring(_visual_root, "BackHalo", Vector3(0.0, 5.9, 1.68), 2.75, CORE, Vector3(75.0, 0.0, 0.0), 1.7)
	_ring(_visual_root, "WaistHalo", Vector3(0.0, 3.52, 0.0), 1.68, VIOLET, Vector3.ZERO, 1.5)

	# Small surface details, reactor vents and illuminated armor seams.
	for side in [-1.0, 1.0]:
		for level in range(3):
			_box(_visual_root, "TorsoVent_" + str(side) + "_" + str(level), Vector3(0.36, 0.08, 0.08), Vector3(side * 0.82, 4.98 + float(level) * 0.22, -0.94), CORE, Vector3.ZERO, 1.7)
	var chest_light := OmniLight3D.new()
	chest_light.light_color = CORE
	chest_light.light_energy = 2.4
	chest_light.omni_range = 8.0
	chest_light.position = Vector3(0.0, 5.55, -1.25)
	_visual_root.add_child(chest_light)
	var rear_light := OmniLight3D.new()
	rear_light.light_color = VIOLET
	rear_light.light_energy = 1.4
	rear_light.omni_range = 7.0
	rear_light.position = Vector3(0.0, 5.2, 1.3)
	_visual_root.add_child(rear_light)

func _material(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.82
	material.roughness = 0.23
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material

func _mesh(parent: Node3D, label: String, mesh: Mesh, position: Vector3, color: Color, rotation: Vector3 = Vector3.ZERO, energy: float = 0.6) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.position = position
	instance.rotation_degrees = rotation
	instance.material_override = _material(color, energy)
	parent.add_child(instance)
	return instance

func _box(parent: Node3D, label: String, size: Vector3, position: Vector3, color: Color, rotation: Vector3 = Vector3.ZERO, energy: float = 0.6) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, label, mesh, position, color, rotation, energy)

func _sphere(parent: Node3D, label: String, position: Vector3, radius: float, color: Color, energy: float = 0.8, stretch: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	var instance := _mesh(parent, label, mesh, position, color, Vector3.ZERO, energy)
	instance.scale = stretch
	return instance

func _cylinder(parent: Node3D, label: String, top_radius: float, bottom_radius: float, height: float, position: Vector3, color: Color, rotation: Vector3 = Vector3.ZERO, energy: float = 0.7) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	return _mesh(parent, label, mesh, position, color, rotation, energy)

func _capsule(parent: Node3D, label: String, radius: float, height: float, position: Vector3, color: Color, rotation: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	return _mesh(parent, label, mesh, position, color, rotation, 0.5)

func _ring(parent: Node3D, label: String, position: Vector3, radius: float, color: Color, rotation: Vector3 = Vector3.ZERO, energy: float = 1.0) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius * 0.89
	mesh.outer_radius = radius
	return _mesh(parent, label, mesh, position, color, rotation, energy)
