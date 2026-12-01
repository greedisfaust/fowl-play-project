## Binds the editor-authored Roulette wheel and betting layout.
## Static geometry/collision belongs to the scene; this script creates only live chips and the physical ball.
extends Node3D
class_name RouletteVisualBuilder

const Rules = preload("res://casino/tables/roulette/roulette_rules.gd")

@export_group("Authored Scene")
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
@export_range(2.0, 18.0, 0.1) var initial_ball_speed: float = 5.2
@export_range(0.1, 3.0, 0.05) var initial_ball_lift: float = 0.18
@export_range(0.5, 20.0, 0.1) var initial_rotor_speed: float = 6.4
@export_range(0.1, 3.0, 0.05) var rotor_deceleration: float = 0.62
@export_range(0.02, 0.15, 0.005) var pocket_capture_distance: float = 0.055
@export_range(0.0, 0.2, 0.01) var ball_speed_variation: float = 0.08
@export_range(0.0, 0.2, 0.01) var rotor_speed_variation: float = 0.08
@export_range(0.0, 0.5, 0.01) var spawn_angle_variation: float = 0.2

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
	wheel_rotor = get_node_or_null(wheel_rotor_path) as Node3D
	ball_spawn = get_node_or_null(ball_spawn_path) as Node3D
	var spots_root: Node3D = get_node_or_null(betting_spots_root_path) as Node3D
	var pocket_root: Node3D = get_node_or_null(pocket_anchors_path) as Node3D
	var spin_button: Node3D = get_node_or_null(spin_button_path) as Node3D
	_result_text = get_node_or_null(result_text_path) as MeshInstance3D
	_wheel_glow = get_node_or_null(wheel_glow_path) as OmniLight3D
	if not is_instance_valid(wheel_rotor) or not is_instance_valid(ball_spawn):
		push_error("RouletteVisualBuilder requires WheelRotor and BallSpawn scene references.")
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
	# The ball path must be a continuous physical bowl, not 37 disconnected
	# floor tiles. Keep the authored outer wall colliders and add a lightweight
	# overlapping annular floor plus a low inner curb so the ball stays in the
	# race until the deflectors send it down toward the numbered pockets.
	var inner_core: CollisionShape3D = get_node_or_null("WheelAssembly/WheelRotor/InnerCore") as CollisionShape3D
	if is_instance_valid(inner_core) and inner_core.shape is CylinderShape3D:
		var core_shape: CylinderShape3D = (inner_core.shape as CylinderShape3D).duplicate() as CylinderShape3D
		core_shape.height = 0.60
		inner_core.shape = core_shape
		inner_core.position.y = 0.30
	var outer_track: StaticBody3D = get_node_or_null("WheelAssembly/OuterTrack") as StaticBody3D
	if not is_instance_valid(outer_track):
		return
	for child: Node in outer_track.get_children():
		if child is CollisionShape3D and str(child.name).begins_with("OuterRail_"):
			var rail: CollisionShape3D = child as CollisionShape3D
			if rail.shape is BoxShape3D:
				var rail_shape: BoxShape3D = (rail.shape as BoxShape3D).duplicate() as BoxShape3D
				rail_shape.size.y = 0.60
				rail.shape = rail_shape
				rail.position.y = 0.30
		elif child is MeshInstance3D and str(child.name).begins_with("TrackRailVisual_"):
			# These are the authored curved rail sections. They were hidden in
			# the previous pass, leaving the track visibly naked despite colliders.
			var rail_visual: MeshInstance3D = child as MeshInstance3D
			rail_visual.visible = true
			rail_visual.scale.y = 1.45
			var rail_material := _wheel_material(Color("#b88a43"), 0.78, 0.24)
			rail_visual.material_override = rail_material
	_add_continuous_track_floor(outer_track)
	_add_inner_track_curb(outer_track)


func _add_continuous_track_floor(outer_track: StaticBody3D) -> void:
	if outer_track.get_node_or_null("ContinuousBallRaceFloor") != null:
		return
	var floor_body := StaticBody3D.new()
	floor_body.name = "ContinuousBallRaceFloor"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	outer_track.add_child(floor_body)
	var floor_material := _wheel_material(Color("#202326"), 0.72, 0.3)
	var floor_mesh := _make_wheel_annulus(0.715, 0.945, 144)
	var floor_visual := MeshInstance3D.new()
	floor_visual.name = "ContinuousBallRaceSurface"
	floor_visual.mesh = floor_mesh
	floor_visual.material_override = floor_material
	floor_visual.position.y = 0.081
	floor_body.add_child(floor_visual)
	# 72 overlapping radial floor shoes close the seams between the original
	# 37 collision tiles. Their top is aligned with the authored track floor.
	for index: int in range(72):
		var angle: float = float(index) / 72.0 * TAU
		var shoe := CollisionShape3D.new()
		shoe.name = "RaceFloor_%02d" % index
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.092, 0.08, 0.23)
		shoe.shape = shape
		shoe.position = Vector3(sin(angle) * 0.83, 0.04, cos(angle) * 0.83)
		shoe.rotation.y = angle
		floor_body.add_child(shoe)


func _add_inner_track_curb(outer_track: StaticBody3D) -> void:
	if outer_track.get_node_or_null("InnerBallRaceCurb") != null:
		return
	var curb_body := StaticBody3D.new()
	curb_body.name = "InnerBallRaceCurb"
	curb_body.collision_layer = 1
	curb_body.collision_mask = 0
	outer_track.add_child(curb_body)
	var curb_material := _wheel_material(Color("#d0a65d"), 0.82, 0.22)
	var visual_ring := _make_wheel_torus(0.715, 0.022, 96)
	_add_wheel_mesh(curb_body, "InnerCurbBrassRail", visual_ring, curb_material, Vector3(0.0, 0.115, 0.0))
	for index: int in range(72):
		var angle: float = float(index) / 72.0 * TAU
		var segment := CollisionShape3D.new()
		segment.name = "InnerCurb_%02d" % index
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.092, 0.10, 0.045)
		segment.shape = shape
		segment.position = Vector3(sin(angle) * 0.715, 0.10, cos(angle) * 0.715)
		segment.rotation.y = angle
		curb_body.add_child(segment)


func _refine_wheel_track_visuals() -> void:
	# Complete the visible bowl, pocket compartments, and central rotor.
	# Keep authored track rail meshes visible: hiding them was what left the
	# ball path looking unfinished even though their colliders still existed.
	var generated_rim: Node = get_node_or_null("WheelAssembly/RouletteTrackRim")
	if is_instance_valid(generated_rim):
		generated_rim.queue_free()
	_build_wheel_presentation()
	_build_numbered_pocket_cups()


func _build_wheel_presentation() -> void:
	var assembly: Node3D = get_node_or_null("WheelAssembly") as Node3D
	if not is_instance_valid(assembly) or not is_instance_valid(wheel_rotor):
		return
	if assembly.get_node_or_null("RouletteWheelHousing") != null:
		return

	var housing := Node3D.new()
	housing.name = "RouletteWheelHousing"
	assembly.add_child(housing)
	var center: Vector3 = wheel_rotor.position
	var track_radius: float = 0.82
	var track_y: float = 0.12
	if is_instance_valid(ball_spawn):
		var spawn_local: Vector3 = assembly.to_local(ball_spawn.global_position)
		track_radius = Vector2(spawn_local.x - center.x, spawn_local.z - center.z).length()
		track_y = spawn_local.y - ball_radius * 0.65
	track_radius = maxf(track_radius, 0.76)

	var wood := _wheel_material(Color("#24130d"), 0.32, 0.3)
	var dark_metal := _wheel_material(Color("#17191c"), 0.78, 0.24)
	var brass := _wheel_material(Color("#c69a4c"), 0.78, 0.22)
	var pale_brass := _wheel_material(Color("#f0d28a"), 0.72, 0.2)
	var felt := _wheel_material(Color("#102d25"), 0.08, 0.76)

	# Solid, low-profile base makes the wheel read as a machine rather than a
	# floating ball track. It stays below the ball race and does not add collision.
	var base := CylinderMesh.new()
	base.top_radius = track_radius + 0.105
	base.bottom_radius = track_radius + 0.13
	base.height = 0.15
	base.radial_segments = 64
	_add_wheel_mesh(housing, "WheelTimberBase", base, wood, center + Vector3(0.0, track_y - 0.12, 0.0))

	var lower_trim := _make_wheel_torus(track_radius + 0.105, 0.018, 64)
	_add_wheel_mesh(housing, "WheelLowerBrassTrim", lower_trim, brass, center + Vector3(0.0, track_y - 0.035, 0.0))
	var bowl_wall := _make_cylindrical_wall_mesh(track_radius + 0.12, 0.34, 128)
	_add_wheel_mesh(housing, "RouletteOuterBowlWall", bowl_wall, wood, center + Vector3(0.0, track_y + 0.14, 0.0))
	var bowl_cap := _make_wheel_torus(track_radius + 0.12, 0.026, 128)
	_add_wheel_mesh(housing, "RouletteOuterBowlBrassCap", bowl_cap, brass, center + Vector3(0.0, track_y + 0.31, 0.0))

	# The broad dark race is the visible stage for the ball. The two narrow
	# brass rails frame it without the tall upright ring that previously blocked
	# the view of the numbered rotor.
	var track_surface_y: float = track_y - ball_radius * 0.95
	var race := _make_wheel_annulus(track_radius - 0.065, track_radius + 0.065, 96)
	_add_wheel_mesh(housing, "RouletteBallTrackBed", race, dark_metal, center + Vector3(0.0, track_surface_y, 0.0))
	var inner_rail := _make_wheel_torus(track_radius - 0.067, 0.012, 96)
	_add_wheel_mesh(housing, "RouletteBallTrackInnerRail", inner_rail, pale_brass, center + Vector3(0.0, track_surface_y + 0.012, 0.0))
	var outer_rail := _make_wheel_torus(track_radius + 0.067, 0.014, 96)
	_add_wheel_mesh(housing, "RouletteBallTrackOuterRail", outer_rail, brass, center + Vector3(0.0, track_surface_y + 0.012, 0.0))
	var inner_felt := _make_wheel_annulus(track_radius - 0.15, track_radius - 0.085, 96)
	_add_wheel_mesh(housing, "RouletteTrackInnerFelt", inner_felt, felt, center + Vector3(0.0, track_surface_y - 0.002, 0.0))

	# All moving wheel details are children of the existing AnimatableBody3D,
	# so the visible pocket disc and spindle rotate with the real physics rotor.
	var rotor_disc := CylinderMesh.new()
	rotor_disc.top_radius = 0.705
	rotor_disc.bottom_radius = 0.705
	rotor_disc.height = 0.045
	rotor_disc.radial_segments = 96
	_add_wheel_mesh(wheel_rotor, "RouletteRotorDisc", rotor_disc, wood, Vector3(0.0, -0.035, 0.0))
	var rotor_edge := _make_wheel_torus(0.705, 0.014, 96)
	_add_wheel_mesh(wheel_rotor, "RouletteRotorBrassEdge", rotor_edge, brass, Vector3(0.0, 0.002, 0.0))
	var inner_band := _make_wheel_torus(0.57, 0.009, 96)
	_add_wheel_mesh(wheel_rotor, "RouletteRotorInnerBand", inner_band, pale_brass, Vector3(0.0, 0.025, 0.0))

	var spindle := CylinderMesh.new()
	spindle.top_radius = 0.105
	spindle.bottom_radius = 0.13
	spindle.height = 0.12
	spindle.radial_segments = 48
	_add_wheel_mesh(wheel_rotor, "RouletteWheelSpindle", spindle, brass, Vector3(0.0, 0.085, 0.0))
	var spindle_cap := SphereMesh.new()
	spindle_cap.radius = 0.082
	spindle_cap.height = 0.055
	spindle_cap.radial_segments = 32
	spindle_cap.rings = 16
	_add_wheel_mesh(wheel_rotor, "RouletteSpindleCap", spindle_cap, pale_brass, Vector3(0.0, 0.155, 0.0))


func _build_numbered_pocket_cups() -> void:
	if not is_instance_valid(wheel_rotor) or wheel_rotor.get_node_or_null("NumberedPocketCups") != null:
		return
	var cups := Node3D.new()
	cups.name = "NumberedPocketCups"
	wheel_rotor.add_child(cups)
	var red_material := _wheel_material(Color("#8d2028"), 0.22, 0.34)
	var black_material := _wheel_material(Color("#171a20"), 0.32, 0.3)
	var green_material := _wheel_material(Color("#087448"), 0.2, 0.34)
	var brass_material := _wheel_material(Color("#d0a65d"), 0.82, 0.22)
	var half_angle: float = PI / float(Rules.POCKET_COUNT) * 0.88
	var cup_mesh := _make_pocket_wedge_mesh(0.545, 0.735, half_angle, 5)
	for number: int in range(Rules.POCKET_COUNT):
		var pocket: Node3D = wheel_rotor.get_node_or_null("PocketSurface_%02d" % number) as Node3D
		if not is_instance_valid(pocket):
			continue
		var angle: float = atan2(pocket.position.x, pocket.position.z)
		var material: Material = green_material
		match Rules.pocket_color(number):
			&"red": material = red_material
			&"black": material = black_material
		var cup := MeshInstance3D.new()
		cup.name = "PocketCup_%02d" % number
		cup.mesh = cup_mesh
		cup.material_override = material
		cup.position = Vector3(0.0, 0.012, 0.0)
		cup.rotation.y = angle
		cups.add_child(cup)
		var divider_visual := wheel_rotor.get_node_or_null("PocketDividerVisual_%02d" % number) as MeshInstance3D
		if is_instance_valid(divider_visual):
			divider_visual.visible = true
			divider_visual.scale.y = 1.85
			divider_visual.scale.z = 1.18
			divider_visual.material_override = brass_material
	var inner_lip := _make_wheel_torus(0.535, 0.018, 96)
	_add_wheel_mesh(cups, "PocketInnerBrassLip", inner_lip, brass_material, Vector3(0.0, 0.035, 0.0))
	var outer_lip := _make_wheel_torus(0.745, 0.022, 96)
	_add_wheel_mesh(cups, "PocketOuterBrassLip", outer_lip, brass_material, Vector3(0.0, 0.035, 0.0))


func _make_pocket_wedge_mesh(inner_radius: float, outer_radius: float, half_angle: float, arc_steps: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for index: int in range(arc_steps + 1):
		var angle: float = lerpf(-half_angle, half_angle, float(index) / float(arc_steps))
		for radius: float in [inner_radius, outer_radius]:
			vertices.append(Vector3(sin(angle) * radius, 0.0, cos(angle) * radius))
			normals.append(Vector3.UP)
			uvs.append(Vector2(sin(angle), cos(angle)))
	for index: int in range(arc_steps):
		var inner_a: int = index * 2
		var outer_a: int = inner_a + 1
		var inner_b: int = (index + 1) * 2
		var outer_b: int = inner_b + 1
		indices.append_array(PackedInt32Array([inner_a, outer_a, inner_b, outer_a, outer_b, inner_b]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_cylindrical_wall_mesh(radius: float, height: float, segments: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for index: int in range(segments):
		var angle_a: float = float(index) / float(segments) * TAU
		var angle_b: float = float(index + 1) / float(segments) * TAU
		var a_bottom := Vector3(sin(angle_a) * radius, -height * 0.5, cos(angle_a) * radius)
		var a_top := Vector3(sin(angle_a) * radius, height * 0.5, cos(angle_a) * radius)
		var b_bottom := Vector3(sin(angle_b) * radius, -height * 0.5, cos(angle_b) * radius)
		var b_top := Vector3(sin(angle_b) * radius, height * 0.5, cos(angle_b) * radius)
		var base: int = vertices.size()
		vertices.append_array(PackedVector3Array([a_bottom, b_bottom, a_top, b_top]))
		var normal_a := Vector3(sin(angle_a), 0.0, cos(angle_a))
		var normal_b := Vector3(sin(angle_b), 0.0, cos(angle_b))
		normals.append_array(PackedVector3Array([normal_a, normal_b, normal_a, normal_b]))
		uvs.append_array(PackedVector2Array([Vector2(float(index) / segments, 1.0), Vector2(float(index + 1) / segments, 1.0), Vector2(float(index) / segments, 0.0), Vector2(float(index + 1) / segments, 0.0)]))
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base + 1, base + 3, base + 2]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_wheel_annulus(inner_radius: float, outer_radius: float, segments: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for index: int in range(segments):
		var angle: float = float(index) / float(segments) * TAU
		for radius: float in [inner_radius, outer_radius]:
			vertices.append(Vector3(sin(angle) * radius, 0.0, cos(angle) * radius))
			normals.append(Vector3.UP)
			uvs.append(Vector2(sin(angle) * radius, cos(angle) * radius))
		var next_index: int = (index + 1) % segments
		var inner_a: int = index * 2
		var outer_a: int = inner_a + 1
		var inner_b: int = next_index * 2
		var outer_b: int = inner_b + 1
		indices.append_array(PackedInt32Array([inner_a, outer_a, inner_b, outer_a, outer_b, inner_b]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_wheel_torus(major_radius: float, tube_radius: float, segments: int) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(0.01, major_radius - tube_radius)
	mesh.outer_radius = major_radius + tube_radius
	mesh.rings = segments
	mesh.ring_segments = 10
	return mesh


func _wheel_material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material


func _add_wheel_mesh(parent_node: Node3D, mesh_name: String, mesh: Mesh, material: Material, mesh_position: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = mesh_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = mesh_position
	parent_node.add_child(instance)
	return instance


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
	return is_instance_valid(ball) and ball.visible and not ball.freeze and absf(rotor_angular_speed) > 0.1


func _create_ball() -> void:
	if is_instance_valid(ball):
		ball.queue_free()
	_ball_physics_material = PhysicsMaterial.new()
	_ball_physics_material.friction = 0.08
	_ball_physics_material.bounce = 0.02
	ball = RigidBody3D.new()
	ball.name = "RouletteBall_Runtime"
	ball.mass = ball_mass
	ball.gravity_scale = 1.0
	ball.linear_damp = 0.12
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
	ball.freeze = true
	ball.sleeping = false
	var spawn_transform: Transform3D = ball_spawn.global_transform
	spawn_transform.basis = spawn_transform.basis.orthonormalized()
	ball.global_transform = spawn_transform
	var spawn_local: Vector3 = wheel_rotor.to_local(ball_spawn.global_position)
	var spawn_offset: float = _rng.randf_range(-spawn_angle_variation, spawn_angle_variation)
	ball.global_position = wheel_rotor.to_global(Basis(Vector3.UP, spawn_offset) * spawn_local)
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	ball.visible = true
	ball.freeze = false
	var radial: Vector3 = ball.global_position - wheel_rotor.global_position
	radial.y = 0.0
	if radial.length_squared() < 0.0001:
		radial = Vector3(1.0, 0.0, 0.0)
	radial = radial.normalized()
	var tangent: Vector3 = Vector3(radial.z, 0.0, -radial.x) * signf(direction)
	var ball_speed: float = initial_ball_speed * _rng.randf_range(1.0 - ball_speed_variation, 1.0 + ball_speed_variation)
	var ball_lift: float = initial_ball_lift * _rng.randf_range(0.85, 1.15)
	ball.apply_central_impulse(tangent * ball_speed * ball.mass)
	ball.apply_central_impulse(Vector3.UP * ball_lift * ball.mass)
	ball.apply_torque_impulse(Vector3(_rng.randf_range(-0.025, 0.025), _rng.randf_range(-0.008, 0.008), _rng.randf_range(-0.025, 0.025)))
	var rotor_speed: float = initial_rotor_speed * _rng.randf_range(1.0 - rotor_speed_variation, 1.0 + rotor_speed_variation)
	rotor_angular_speed = -signf(direction) * rotor_speed
	if is_instance_valid(_wheel_glow):
		_wheel_glow.light_energy = 2.0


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


func is_ball_settled(linear_threshold: float, angular_threshold: float) -> bool:
	if not is_instance_valid(ball):
		return false
	return ball.linear_velocity.length() <= linear_threshold and ball.angular_velocity.length() <= angular_threshold and absf(rotor_angular_speed) <= 0.12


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
