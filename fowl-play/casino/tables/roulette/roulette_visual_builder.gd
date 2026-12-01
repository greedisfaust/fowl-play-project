## Binds and animates the authored Roulette wheel, betting layout, chips, and ball.
extends Node3D
class_name RouletteVisualBuilder

const Rules = preload("res://casino/tables/roulette/roulette_rules.gd")

@export_group("Authored Scene")
@export var wheel_assembly_path: NodePath = ^"WheelAssembly"
@export var wheel_rotor_path: NodePath = ^"WheelAssembly/WheelRotor"
@export var ball_spawn_path: NodePath = ^"WheelAssembly/BallSpawn"
@export var pocket_anchors_path: NodePath = ^"WheelAssembly/WheelRotor"
@export var betting_spots_root_path: NodePath = ^"BettingLayout"
@export var spin_button_path: NodePath = ^"WheelAssembly/SpinControl/TerminalButton"
@export var result_text_path: NodePath = ^"WheelAssembly/ResultPlaque/ResultText"
@export var wheel_glow_path: NodePath = ^"WheelAssembly/WheelGlow"

@export_group("Ball Physics")
@export_range(0.01, 0.15, 0.001) var ball_radius: float = 0.026
@export_range(0.01, 0.3, 0.005) var ball_mass: float = 0.045
@export_range(2.0, 18.0, 0.1) var initial_ball_speed: float = 4.4
@export_range(0.1, 3.0, 0.05) var initial_ball_lift: float = 0.12
@export_range(0.5, 20.0, 0.1) var initial_rotor_speed: float = 5.4
@export_range(0.1, 3.0, 0.05) var rotor_deceleration: float = 0.42
@export_range(0.02, 0.15, 0.005) var pocket_capture_distance: float = 0.055
@export_range(0.0, 0.2, 0.01) var ball_speed_variation: float = 0.08
@export_range(0.0, 0.2, 0.01) var rotor_speed_variation: float = 0.08
@export_range(0.0, 0.5, 0.01) var spawn_angle_variation: float = 0.2

var wheel_assembly: Node3D
var wheel_rotor: Node3D
var ball_spawn: Node3D
var spin_interactable: Interactable
var bet_spots: Array[Dictionary] = []
var pocket_anchors: Array[Node3D] = []
var ball: RigidBody3D
var rotor_angular_speed: float = 0.0
var _chip_records: Array[Dictionary] = []
var _chip_base_instance: MultiMeshInstance3D
var _chip_rim_instance: MultiMeshInstance3D
var _chip_center_instance: MultiMeshInstance3D
var _chip_base_mesh: CylinderMesh
var _chip_rim_mesh: TorusMesh
var _chip_center_mesh: CylinderMesh
var _bound: bool = false
var _result_text: MeshInstance3D
var _wheel_glow: OmniLight3D
var _ball_physics_material: PhysicsMaterial
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _remote_snapshot_received: bool = false
var _remote_target_ball_transform: Transform3D = Transform3D.IDENTITY
var _remote_target_rotor_angle: float = 0.0
var _ball_spin_elapsed: float = 0.0
var _ball_spin_duration: float = 9.0
var _ball_spin_start_angle: float = 0.0
var _ball_spin_start_radius: float = 0.88
var _ball_spin_direction: float = 1.0
var _ball_target_number: int = -1
@export_range(4.0, 30.0, 0.5) var remote_smoothing_rate: float = 18.0


func _ready() -> void:
	_rng.randomize()
	bind_scene()


func _process(delta: float) -> void:
	if not _remote_snapshot_received or not is_instance_valid(ball) or not is_instance_valid(wheel_rotor):
		return
	var blend: float = 1.0 - exp(-remote_smoothing_rate * delta)
	ball.global_transform = ball.global_transform.interpolate_with(_remote_target_ball_transform, blend)
	wheel_rotor.rotation.y = lerp_angle(wheel_rotor.rotation.y, _remote_target_rotor_angle, blend)


func bind_scene() -> bool:
	if _bound:
		return true
	wheel_assembly = get_node_or_null(wheel_assembly_path) as Node3D
	wheel_rotor = get_node_or_null(wheel_rotor_path) as Node3D
	ball_spawn = get_node_or_null(ball_spawn_path) as Node3D
	var spots_root: Node3D = get_node_or_null(betting_spots_root_path) as Node3D
	var pocket_root: Node3D = get_node_or_null(pocket_anchors_path) as Node3D
	var spin_button: Node3D = get_node_or_null(spin_button_path) as Node3D
	_result_text = get_node_or_null(result_text_path) as MeshInstance3D
	_wheel_glow = get_node_or_null(wheel_glow_path) as OmniLight3D
	if not is_instance_valid(wheel_assembly) or not is_instance_valid(wheel_rotor) or not is_instance_valid(ball_spawn):
		push_error("RouletteVisualBuilder requires WheelAssembly, WheelRotor and BallSpawn scene references.")
		return false
	if not (wheel_rotor is AnimatableBody3D):
		push_error("Roulette WheelRotor must be an AnimatableBody3D so its collision assembly moves correctly during the spin.")
		return false
	(wheel_rotor as AnimatableBody3D).sync_to_physics = true
	if not is_instance_valid(spots_root) or not is_instance_valid(pocket_root):
		push_error("RouletteVisualBuilder requires BettingLayout and WheelRotor/PocketAnchors.")
		return false
	if is_instance_valid(spin_button):
		spin_interactable = spin_button.get("interactable") as Interactable
	if not is_instance_valid(spin_interactable):
		push_error("Roulette requires a TerminalButton with an Interactable at SpinControl/TerminalButton.")
		return false
	_configure_terminal_bet_buttons(spots_root)
	_bind_betting_spots(spots_root)
	if not _validate_complete_betting_layout():
		return false
	_bind_pocket_anchors(pocket_root)
	_reinforce_ball_containment()
	_refine_wheel_track_visuals()
	if bet_spots.is_empty() or pocket_anchors.size() != Rules.POCKET_COUNT:
		push_error("Roulette needs valid betting spots and exactly 37 numbered pocket anchors.")
		return false
	_create_chip_batch()
	_create_betting_board_surface(spots_root)
	_create_ball()
	spin_interactable.prompt_text = "START ROULETTE"
	set_spin_ready(false, false)
	clear_result()
	_bound = true
	return true


func _configure_terminal_bet_buttons(root: Node3D) -> void:
	var buttons: Array[Node] = []
	_collect_terminal_buttons(root, buttons)
	for button: Node in buttons:
		var button_id: String = str(button.get("button_id")).to_upper()
		var parts: PackedStringArray = button_id.split("_")
		if parts.size() < 2 or parts[0] != "BET":
			continue
		var bet_type: StringName = &""
		var selection: Variant = null
		if parts[1] == "STRAIGHT" and parts.size() == 3 and parts[2].is_valid_int():
			bet_type = &"straight"
			selection = int(parts[2])
		elif parts[1] == "DOZEN" and parts.size() == 3 and parts[2].is_valid_int():
			bet_type = &"dozen"
			selection = int(parts[2])
		elif parts.size() == 2 and ["RED", "BLACK", "ODD", "EVEN", "LOW", "HIGH"].has(parts[1]):
			bet_type = StringName(parts[1].to_lower())
		if bet_type == &"" or not Rules.is_valid_bet(bet_type, selection):
			push_warning("Roulette ignored unrecognized terminal button ID '%s'." % button_id)
			continue
		var interactable: Interactable = button.get_node_or_null("Interactable") as Interactable
		if not is_instance_valid(interactable):
			push_warning("Roulette button '%s' has no Interactable child." % button_id)
			continue
		interactable.set_meta("roulette_bet_type", String(bet_type))
		interactable.set_meta("roulette_selection", selection)
		interactable.set_meta("roulette_spot_id", button_id.trim_prefix("BET_").to_lower())
		_style_betting_button(button, bet_type, selection)
		var chip_anchor := button.get_node_or_null("ChipAnchor") as Node3D
		if not is_instance_valid(chip_anchor):
			chip_anchor = Node3D.new()
			chip_anchor.name = "ChipAnchor"
			button.add_child(chip_anchor)
		chip_anchor.position = Vector3(0.0, 0.057, 0.0)


func _collect_terminal_buttons(parent_node: Node, output: Array[Node]) -> void:
	for child: Node in parent_node.get_children():
		if child.has_method("get_interaction_world_position"):
			output.append(child)
		_collect_terminal_buttons(child, output)


func _style_betting_button(button: Node, bet_type: StringName, selection: Variant) -> void:
	# Preserve the shared TerminalButton geometry, label proportions and collision.
	var key_mesh := button.get_node_or_null("Visuals/ButtonKey/KeyMesh") as MeshInstance3D
	var housing := button.get_node_or_null("Visuals/ButtonHousing") as MeshInstance3D
	# Use the authored scene transforms for the intended button sizes.
	var face_color := Color("#173c35")
	if bet_type == &"straight":
		match Rules.pocket_color(int(selection)):
			&"green": face_color = Color("#168653")
			&"red": face_color = Color("#b52c38")
			_: face_color = Color("#20242b")
	elif bet_type == &"red":
		face_color = Color("#b52c38")
	elif bet_type == &"black":
		face_color = Color("#20242b")
	elif bet_type == &"odd" or bet_type == &"even" or bet_type == &"low" or bet_type == &"high":
		# Muted rose outside-bet keys, matching the clear secondary zones in the reference.
		face_color = Color("#a97889")
	elif bet_type == &"dozen":
		# Dozens are a separate rose band above the number grid, not more green number keys.
		face_color = [Color("#a97889"), Color("#b78392"), Color("#a97889")][clampi(int(selection) - 1, 0, 2)]
	if is_instance_valid(key_mesh):
		var key_material := StandardMaterial3D.new()
		key_material.albedo_color = face_color
		key_material.metallic = 0.28
		key_material.roughness = 0.27
		key_material.emission_enabled = true
		key_material.emission = face_color * 0.32
		key_material.emission_energy_multiplier = 0.42
		key_mesh.material_override = key_material
	var label := button.get_node_or_null("Visuals/ButtonKey/ButtonLabel") as MeshInstance3D
	if is_instance_valid(label):
		var label_material := StandardMaterial3D.new()
		label_material.albedo_color = Color("#fff1d2")
		label_material.emission_enabled = true
		label_material.emission = Color("#f4d89a")
		label_material.emission_energy_multiplier = 0.45
		label.material_override = label_material
	if is_instance_valid(housing):
		var housing_material := StandardMaterial3D.new()
		housing_material.albedo_color = Color("#17191d")
		housing_material.metallic = 0.68
		housing_material.roughness = 0.3
		housing.material_override = housing_material


func _bind_betting_spots(root: Node3D) -> void:
	bet_spots.clear()
	var seen_ids: Dictionary = {}
	var interactables: Array[Node] = []
	_collect_interactables(root, interactables)
	for node: Node in interactables:
		var interactable: Interactable = node as Interactable
		if not interactable.has_meta("roulette_bet_type"):
			continue
		var bet_type: StringName = StringName(str(interactable.get_meta("roulette_bet_type", "")))
		var selection: Variant = interactable.get_meta("roulette_selection") if interactable.has_meta("roulette_selection") else null
		if not Rules.is_valid_bet(bet_type, selection):
			push_warning("Roulette ignored invalid betting spot '%s' (%s)." % [str(interactable.get_path()), String(bet_type)])
			continue
		var anchor: Node3D = interactable.get_parent() as Node3D
		if not is_instance_valid(anchor):
			continue
		var chip_anchor := anchor.get_node_or_null("ChipAnchor") as Node3D
		if not is_instance_valid(chip_anchor):
			continue
		var spot_id: String = str(interactable.get_meta("roulette_spot_id", anchor.name)).strip_edges()
		if spot_id.is_empty() or seen_ids.has(spot_id):
			push_warning("Roulette ignored empty or duplicate spot ID '%s'." % spot_id)
			continue
		seen_ids[spot_id] = true
		bet_spots.append({
			"spot_id": spot_id,
			"bet_type": bet_type,
			"selection": selection,
			"interactable": interactable,
			"anchor": anchor,
			"chip_anchor": chip_anchor,
		})
		interactable.prompt_text = "BET %s" % spot_id.replace("_", " ").to_upper()


func _collect_interactables(parent_node: Node, output: Array[Node]) -> void:
	for child: Node in parent_node.get_children():
		if child is Interactable:
			output.append(child)
		_collect_interactables(child, output)


func _validate_complete_betting_layout() -> bool:
	var actual_keys: Dictionary = {}
	for spot: Dictionary in bet_spots:
		var key: String = Rules.bet_placement_key(
			StringName(str(spot.get("bet_type", ""))),
			spot.get("selection", null)
		)
		if actual_keys.has(key):
			push_error("Roulette betting layout has duplicate coverage for %s." % key)
			return false
		actual_keys[key] = true
	var expected_keys: Array[String] = Rules.expected_table_bet_placement_keys()
	var missing_keys: Array[String] = []
	for expected_key: String in expected_keys:
		if not actual_keys.has(expected_key):
			missing_keys.append(expected_key)
	if not missing_keys.is_empty():
		push_error("Roulette betting layout is incomplete: missing %d of %d standard positions. First missing: %s" % [
			missing_keys.size(),
			expected_keys.size(),
			str(missing_keys.slice(0, mini(missing_keys.size(), 8))),
		])
		return false
	return true


func _bind_pocket_anchors(root: Node3D) -> void:
	# The authored scene uses each numbered PocketSurface as its pocket center.
	# Bind those existing nodes directly; there is no separate PocketAnchors group.
	pocket_anchors.clear()
	var by_number: Array[Node3D] = []
	by_number.resize(Rules.POCKET_COUNT)
	for child: Node in root.get_children():
		if not child is Node3D:
			continue
		var number: int = -1
		if child.has_meta("roulette_number"):
			number = int(child.get_meta("roulette_number", -1))
		elif str(child.name).begins_with("PocketSurface_"):
			var suffix: String = str(child.name).trim_prefix("PocketSurface_")
			if suffix.is_valid_int():
				number = int(suffix)
		if not Rules.is_valid_number(number) or is_instance_valid(by_number[number]):
			continue
		by_number[number] = child as Node3D
	for number: int in range(Rules.POCKET_COUNT):
		if not is_instance_valid(by_number[number]):
			push_error("Roulette is missing its authored PocketSurface_%02d." % number)
			return
		pocket_anchors.append(by_number[number])


func _reinforce_ball_containment() -> void:
	# Keep the authored physical bowl and track. The wheel assembly is scaled
	# uniformly by 0.64, so collision dimensions remain in its local space.
	var outer_track: StaticBody3D = get_node_or_null("WheelAssembly/OuterTrack") as StaticBody3D
	if not is_instance_valid(outer_track):
		return
	for child: Node in outer_track.get_children():
		if child is CollisionShape3D and str(child.name).begins_with("OuterRail_"):
			var rail: CollisionShape3D = child as CollisionShape3D
			if rail.shape is BoxShape3D:
				var rail_shape: BoxShape3D = (rail.shape as BoxShape3D).duplicate() as BoxShape3D
				rail_shape.size.y = 0.52
				rail.shape = rail_shape
				rail.position.y = 0.26


func _refine_wheel_track_visuals() -> void:
	# WheelAssembly is the authored, approved roulette model. Keep its meshes,
	# numbered pocket surfaces, labels, rotor hub and collision nodes intact.
	# Earlier generated replacements deleted this model and caused the runtime
	# empty-bowl mismatch. The visual builder now binds/animates this assembly;
	# it does not generate or replace the wheel geometry.
	var assembly: Node3D = get_node_or_null("WheelAssembly") as Node3D
	var rotor: Node3D = get_node_or_null("WheelAssembly/WheelRotor") as Node3D
	if not is_instance_valid(assembly) or not is_instance_valid(rotor):
		push_error("Roulette requires the authored WheelAssembly/WheelRotor.")
		return
	for generated_name: String in ["ClassicRouletteBowl", "ClassicNumberedWheelhead"]:
		var generated: Node = assembly.get_node_or_null(generated_name)
		if not is_instance_valid(generated):
			generated = rotor.get_node_or_null(generated_name)
		if is_instance_valid(generated):
			generated.get_parent().remove_child(generated)
			generated.queue_free()
	for child: Node in rotor.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).visible = true
		elif child is CollisionShape3D:
			(child as CollisionShape3D).disabled = false
	var outer_track: Node3D = get_node_or_null("WheelAssembly/OuterTrack") as Node3D
	if is_instance_valid(outer_track):
		for child: Node in outer_track.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).visible = true
			elif child is CollisionShape3D:
				(child as CollisionShape3D).disabled = false

func get_ball_tracking_number() -> int:
	if not is_instance_valid(ball) or not is_instance_valid(wheel_rotor) or pocket_anchors.size() != Rules.POCKET_COUNT:
		return -1
	var ball_local: Vector3 = wheel_rotor.to_local(ball.global_position)
	var ball_angle: float = atan2(ball_local.x, ball_local.z)
	var closest_number: int = -1
	var closest_angle: float = INF
	for number: int in range(pocket_anchors.size()):
		var anchor_local: Vector3 = wheel_rotor.to_local(pocket_anchors[number].global_position)
		var pocket_angle: float = atan2(anchor_local.x, anchor_local.z)
		var angle_delta: float = absf(wrapf(ball_angle - pocket_angle, -PI, PI))
		if angle_delta < closest_angle:
			closest_angle = angle_delta
			closest_number = number
	return closest_number


func is_spin_active() -> bool:
	return is_instance_valid(ball) and ball.visible and _ball_spin_duration > 0.0 and absf(rotor_angular_speed) > 0.1


func _create_ball() -> void:
	if is_instance_valid(ball):
		ball.queue_free()
	_ball_physics_material = PhysicsMaterial.new()
	_ball_physics_material.friction = 0.08
	_ball_physics_material.bounce = 0.08
	ball = RigidBody3D.new()
	ball.name = "RouletteBall_Runtime"
	ball.mass = ball_mass
	ball.gravity_scale = 1.0
	ball.linear_damp = 0.08
	ball.angular_damp = 0.65
	ball.physics_material_override = _ball_physics_material
	ball.collision_layer = 1
	ball.collision_mask = 1
	ball.continuous_cd = true
	ball.contact_monitor = true
	ball.max_contacts_reported = 6
	ball.freeze = true
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = ball_radius
	sphere_mesh.height = ball_radius * 2.0
	var ball_mesh := MeshInstance3D.new()
	ball_mesh.name = "BallMesh"
	ball_mesh.mesh = sphere_mesh
	var ball_material := StandardMaterial3D.new()
	ball_material.albedo_color = Color("#f4eee0")
	ball_material.metallic = 0.32
	ball_material.roughness = 0.19
	ball_material.emission_enabled = true
	ball_material.emission = Color("#fff1d2")
	ball_material.emission_energy_multiplier = 0.8
	ball_mesh.material_override = ball_material
	ball.add_child(ball_mesh)
	var collision := CollisionShape3D.new()
	collision.name = "BallCollision"
	var sphere_shape := SphereShape3D.new()
	sphere_shape.radius = ball_radius
	collision.shape = sphere_shape
	ball.add_child(collision)
	# Keep the RigidBody3D under Visuals, outside the uniformly scaled wheel assembly.
	# Godot physics bodies should not inherit the wheel's 0.64 transform scale.
	add_child(ball)
	var spawn_transform: Transform3D = ball_spawn.global_transform
	spawn_transform.basis = spawn_transform.basis.orthonormalized()
	ball.global_transform = spawn_transform
	ball.freeze = true
	# Keep the physical ball visible at rest as well as during a spin.
	ball.visible = true


func _create_chip_batch() -> void:
	_chip_base_mesh = CylinderMesh.new()
	_chip_base_mesh.top_radius = 0.026
	_chip_base_mesh.bottom_radius = 0.026
	_chip_base_mesh.height = 0.012
	_chip_base_mesh.radial_segments = 24
	_chip_rim_mesh = TorusMesh.new()
	_chip_rim_mesh.inner_radius = 0.022
	_chip_rim_mesh.outer_radius = 0.028
	_chip_rim_mesh.rings = 6
	_chip_rim_mesh.ring_segments = 24
	_chip_center_mesh = CylinderMesh.new()
	_chip_center_mesh.top_radius = 0.015
	_chip_center_mesh.bottom_radius = 0.015
	_chip_center_mesh.height = 0.004
	_chip_center_mesh.radial_segments = 20
	_chip_base_instance = _make_chip_instance("RouletteChips_Base", _chip_base_mesh)
	_chip_rim_instance = _make_chip_instance("RouletteChips_Rim", _chip_rim_mesh)
	_chip_center_instance = _make_chip_instance("RouletteChips_Center", _chip_center_mesh)


func _create_betting_board_surface(spots_root: Node3D) -> void:
	# One simple felt surface under the existing shared TerminalButtons.
	var felt_material := StandardMaterial3D.new()
	felt_material.albedo_color = Color("#07513b")
	felt_material.metallic = 0.025
	felt_material.roughness = 0.88
	var felt_mesh := BoxMesh.new()
	felt_mesh.size = Vector3(1.86, 0.04, 3.0)
	var felt := MeshInstance3D.new()
	felt.name = "BoardFelt"
	felt.mesh = felt_mesh
	felt.material_override = felt_material
	felt.position = Vector3(0.0, -0.065, 0.195)
	spots_root.add_child(felt)


func _make_chip_instance(instance_name: String, mesh: Mesh) -> MultiMeshInstance3D:
	var instance := MultiMeshInstance3D.new()
	instance.name = instance_name
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = 0
	instance.multimesh = multimesh
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.metallic = 0.48
	material.roughness = 0.28
	instance.material_override = material
	add_child(instance)
	return instance


func set_chip_snapshot(records: Array[Dictionary]) -> void:
	_chip_records = records.duplicate(true)
	_rebuild_chip_batch()


func add_chip_record(record: Dictionary) -> void:
	_chip_records.append(record.duplicate(true))
	_rebuild_chip_batch()


func clear_chips() -> void:
	_chip_records.clear()
	_rebuild_chip_batch()


func _rebuild_chip_batch() -> void:
	if not is_instance_valid(_chip_base_instance):
		return
	var stack_counts: Dictionary = {}
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for record: Dictionary in _chip_records:
		var spot_id: String = str(record.get("spot_id", ""))
		var peer_id: int = int(record.get("peer_id", 0))
		var anchor: Node3D = _get_spot_anchor(spot_id)
		if not is_instance_valid(anchor) or peer_id <= 0:
			continue
		var stack_key: String = "%s:%d" % [spot_id, peer_id]
		var stack_index: int = int(stack_counts.get(stack_key, 0))
		stack_counts[stack_key] = stack_index + 1
		var player_color: Color = record.get("player_color", Color.WHITE)
		var peer_slot: int = int(record.get("peer_slot", posmod(peer_id - 1, 4)))
		var peer_offset: Vector3 = Vector3.ZERO
		match posmod(peer_slot, 4):
			0: peer_offset = Vector3(-0.027, 0.0, -0.027)
			1: peer_offset = Vector3(0.027, 0.0, -0.027)
			2: peer_offset = Vector3(-0.027, 0.0, 0.027)
			3: peer_offset = Vector3(0.027, 0.0, 0.027)
		var stack_height: float = minf(float(stack_index), 8.0) * 0.014
		var chip_transform: Transform3D = anchor.global_transform
		chip_transform.basis = anchor.global_basis.orthonormalized()
		chip_transform.origin += anchor.global_basis.x.normalized() * peer_offset.x
		chip_transform.origin += anchor.global_basis.z.normalized() * peer_offset.z
		chip_transform.origin += anchor.global_basis.y.normalized() * (0.008 + stack_height)
		transforms.append(global_transform.affine_inverse() * chip_transform)
		colors.append(player_color)
	_set_multimesh_data(_chip_base_instance, transforms, colors, 0.0)
	_set_multimesh_data(_chip_rim_instance, transforms, colors, 0.014)
	_set_multimesh_data(_chip_center_instance, transforms, colors, 0.016)


func _set_multimesh_data(instance: MultiMeshInstance3D, transforms: Array[Transform3D], colors: Array[Color], normal_offset: float) -> void:
	var multimesh: MultiMesh = instance.multimesh
	multimesh.instance_count = transforms.size()
	for index: int in range(transforms.size()):
		var transform_value: Transform3D = transforms[index]
		transform_value.origin += transform_value.basis.y * normal_offset
		multimesh.set_instance_transform(index, transform_value)
		multimesh.set_instance_color(index, colors[index])


func _get_spot_anchor(spot_id: String) -> Node3D:
	for spot: Dictionary in bet_spots:
		if str(spot.get("spot_id", "")) == spot_id:
			return spot.get("chip_anchor") as Node3D
	return null


func set_spin_ready(ready: bool, spinning: bool) -> void:
	if is_instance_valid(spin_interactable):
		spin_interactable.enabled = ready and not spinning
		spin_interactable.prompt_text = "WHEEL SPINNING" if spinning else ("START ROULETTE" if ready else "PLACE A BET FIRST")


func begin_authoritative_spin(direction: float = -1.0) -> void:
	_remote_snapshot_received = false
	if not is_instance_valid(ball) or not is_instance_valid(ball_spawn) or not is_instance_valid(wheel_rotor):
		return
	# The previous free rigid-body launch was unstable against the overlapping
	# legacy track colliders: the ball could tunnel through the race or escape
	# the bowl. Keep the visible ball collisionless and drive a controlled,
	# deterministic roulette path in wheel-local space instead.
	ball.freeze = true
	ball.sleeping = false
	ball.collision_layer = 0
	ball.collision_mask = 0
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	ball.visible = true
	var spawn_local: Vector3 = wheel_assembly.to_local(ball_spawn.global_position)
	_ball_spin_start_angle = atan2(spawn_local.x, spawn_local.z) + _rng.randf_range(-spawn_angle_variation, spawn_angle_variation)
	_ball_spin_start_radius = clampf(Vector2(spawn_local.x, spawn_local.z).length(), 0.79, 0.94)
	_ball_spin_direction = signf(direction)
	_ball_spin_elapsed = 0.0
	_ball_spin_duration = _rng.randf_range(8.0, 10.0)
	_ball_target_number = _rng.randi_range(0, Rules.POCKET_COUNT - 1)
	var rotor_speed: float = initial_rotor_speed * _rng.randf_range(1.0 - rotor_speed_variation, 1.0 + rotor_speed_variation)
	rotor_angular_speed = -signf(direction) * rotor_speed
	_update_controlled_ball(0.0)
	if is_instance_valid(_wheel_glow):
		_wheel_glow.light_energy = 2.0


func advance_ball(delta: float) -> void:
	if not is_instance_valid(ball) or not ball.visible or _ball_spin_duration <= 0.0:
		return
	if _ball_spin_elapsed >= _ball_spin_duration:
		_update_controlled_ball(0.0)
		return
	_ball_spin_elapsed = minf(_ball_spin_elapsed + delta, _ball_spin_duration)
	_update_controlled_ball(delta)


func _update_controlled_ball(_delta: float) -> void:
	if not is_instance_valid(ball) or not is_instance_valid(wheel_rotor):
		return
	var progress: float = clampf(_ball_spin_elapsed / maxf(_ball_spin_duration, 0.001), 0.0, 1.0)
	# Multiple fast revolutions slow naturally, then the ball spirals inward.
	var revolutions: float = 7.0 * progress - 2.2 * progress * progress
	var angle: float = _ball_spin_start_angle + TAU * revolutions * _ball_spin_direction
	var radius: float = lerpf(_ball_spin_start_radius, 0.655, smoothstep(0.48, 1.0, progress))
	# The ball is outside the wheel's uniformly 0.64-scaled assembly, so
	# convert its world-space radius into wheel-local units. Its center must sit
	# one full radius ABOVE every running surface or it visibly clips through.
	var wheel_scale: float = maxf(wheel_assembly.global_basis.y.length(), 0.001)
	var local_ball_radius: float = ball_radius / wheel_scale
	var height: float = lerpf(0.155, 0.062, smoothstep(0.55, 1.0, progress))
	if progress >= 1.0 and _ball_target_number >= 0 and _ball_target_number < pocket_anchors.size():
		# The ball now rides the selected pocket while the rotor completes its
		# deceleration, then remains centered in that pocket for settlement.
		var target_anchor: Node3D = pocket_anchors[_ball_target_number]
		var wheel_up: Vector3 = wheel_assembly.global_basis.y.normalized()
		ball.global_position = target_anchor.global_position + wheel_up * ball_radius
		return
	# Orbit in the stationary assembly's coordinate space. Using WheelRotor
	# here made the opposite-moving rotor cancel the ball's world-space motion.
	ball.global_position = wheel_assembly.to_global(Vector3(sin(angle) * radius, height, cos(angle) * radius))
	ball.rotate_object_local(Vector3.UP, _delta * 18.0 * (1.0 - progress * 0.8))


func begin_remote_spin() -> void:
	_remote_snapshot_received = false
	if not is_instance_valid(ball):
		return
	ball.freeze = true
	ball.visible = true
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO


func advance_rotor(delta: float) -> void:
	if not is_instance_valid(wheel_rotor):
		return
	wheel_rotor.rotate_y(rotor_angular_speed * delta)
	rotor_angular_speed = move_toward(rotor_angular_speed, 0.0, rotor_deceleration * delta)


func is_ball_settled(_linear_threshold: float, _angular_threshold: float) -> bool:
	return is_instance_valid(ball) and _ball_spin_duration > 0.0 and _ball_spin_elapsed >= _ball_spin_duration and absf(rotor_angular_speed) <= 0.12


func get_landed_number() -> int:
	if not is_instance_valid(ball) or not is_instance_valid(wheel_rotor):
		return -1
	var ball_local: Vector3 = wheel_rotor.to_local(ball.global_position)
	var closest_number: int = -1
	var closest_distance: float = INF
	for number: int in range(pocket_anchors.size()):
		var anchor: Node3D = pocket_anchors[number]
		var pocket_local: Vector3 = wheel_rotor.to_local(anchor.global_position)
		var distance: float = ball_local.distance_to(pocket_local)
		if distance < closest_distance:
			closest_distance = distance
			closest_number = number
	if closest_distance > pocket_capture_distance:
		return -1
	return closest_number


func get_ball_transform() -> Transform3D:
	return ball.global_transform if is_instance_valid(ball) else Transform3D.IDENTITY


func get_rotor_angle() -> float:
	return wheel_rotor.rotation.y if is_instance_valid(wheel_rotor) else 0.0


func apply_remote_snapshot(ball_transform: Transform3D, rotor_angle: float, snap: bool = false) -> void:
	if not is_instance_valid(ball) or not is_instance_valid(wheel_rotor):
		return
	ball.freeze = true
	_remote_target_ball_transform = ball_transform
	_remote_target_rotor_angle = rotor_angle
	_remote_snapshot_received = true
	if snap:
		ball.global_transform = ball_transform
		wheel_rotor.rotation.y = rotor_angle


func freeze_ball() -> void:
	_remote_snapshot_received = false
	if is_instance_valid(ball):
		ball.linear_velocity = Vector3.ZERO
		ball.angular_velocity = Vector3.ZERO
		ball.freeze = true
	_ball_spin_elapsed = _ball_spin_duration
	rotor_angular_speed = 0.0


func show_result(number: int) -> void:
	if not Rules.is_valid_number(number):
		return
	if is_instance_valid(_result_text):
		var source_mesh: TextMesh = _result_text.mesh as TextMesh
		if is_instance_valid(source_mesh):
			var unique_mesh: TextMesh = source_mesh.duplicate() as TextMesh
			unique_mesh.text = "LANDED ON  %02d  /  %s" % [number, String(Rules.pocket_color(number)).to_upper()]
			_result_text.mesh = unique_mesh
	if is_instance_valid(_wheel_glow):
		_wheel_glow.light_color = Color("#39d98a") if number == 0 else (Color("#df4a43") if Rules.pocket_color(number) == &"red" else Color("#d8dce4"))
		_wheel_glow.light_energy = 2.3


func clear_result() -> void:
	if is_instance_valid(_result_text):
		var source_mesh: TextMesh = _result_text.mesh as TextMesh
		if is_instance_valid(source_mesh):
			var unique_mesh: TextMesh = source_mesh.duplicate() as TextMesh
			unique_mesh.text = "EUROPEAN ROULETTE  /  0–36"
			_result_text.mesh = unique_mesh
	if is_instance_valid(_wheel_glow):
		_wheel_glow.light_color = Color("#e3b45d")
		_wheel_glow.light_energy = 0.8


func _exit_tree() -> void:
	if is_instance_valid(ball):
		ball.queue_free()
