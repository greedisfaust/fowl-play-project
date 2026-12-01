@tool
## Binds the authored Roulette table and builds its numbered wheel, bowl collision, chips, and physical ball.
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
@export_range(2.0, 18.0, 0.1) var initial_ball_speed: float = 4.4
@export_range(0.1, 3.0, 0.05) var initial_ball_lift: float = 0.12
@export_range(0.5, 20.0, 0.1) var initial_rotor_speed: float = 5.4
@export_range(0.1, 3.0, 0.05) var rotor_deceleration: float = 0.42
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
var _ball_spin_elapsed: float = 0.0
var _ball_spin_duration: float = 9.0
var _ball_spin_start_angle: float = 0.0
var _ball_spin_start_radius: float = 0.88
var _ball_spin_direction: float = 1.0
var _ball_target_number: int = -1
@export_range(4.0, 30.0, 0.5) var remote_smoothing_rate: float = 18.0


func _ready() -> void:
	_rng.randomize()
	if Engine.is_editor_hint():
		# The editor preview and the runtime wheel use the exact same builder.
		# Do not bind gameplay interactables, create chips, or spawn physics here.
		call_deferred("_build_editor_wheel_preview")
		return
	bind_scene()


func _build_editor_wheel_preview() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	_refine_wheel_track_visuals()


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
	# Remove the previous generated wire/ring experiments if this script is
	# hot-reloaded in an existing editor session. The redo is a classic wheel:
	# fixed wooden bowl, visible ball track, sloped apron, deflectors, numbered
	# pocket cups, metal frets, and a central turret.
	var assembly: Node3D = get_node_or_null("WheelAssembly") as Node3D
	var rotor: Node3D = get_node_or_null("WheelAssembly/WheelRotor") as Node3D
	var outer_track: Node3D = get_node_or_null("WheelAssembly/OuterTrack") as Node3D
	if not is_instance_valid(assembly) or not is_instance_valid(rotor) or not is_instance_valid(outer_track):
		return
	for old_name: String in ["RouletteWheelHousing", "RouletteTrackRim", "NumberedPocketCups", "ContinuousBallRaceFloor", "InnerBallRaceCurb"]:
		var old_node: Node = assembly.get_node_or_null(old_name)
		if is_instance_valid(old_node):
			old_node.queue_free()
	# Restore the original authored track/floor/deflector artwork. Earlier
	# experiments hid these pieces, which removed the actual roulette silhouette.
	for child: Node in outer_track.get_children():
		if child is MeshInstance3D:
			var visual: MeshInstance3D = child as MeshInstance3D
			visual.visible = true
			if str(visual.name).begins_with("TrackRailVisual_"):
				visual.material_override = _roulette_material(Color("#b88b4a"), 0.82, 0.22)
			elif str(visual.name).begins_with("TrackFloorVisual_"):
				visual.material_override = _roulette_material(Color("#24282a"), 0.58, 0.3)
			elif str(visual.name).begins_with("TrackDeflectorVisual_"):
				# Replace the old six oversized track blocks with eight classic
				# diamonds on the sloped apron below the ball race.
				visual.visible = false
		elif child is CollisionShape3D and str(child.name).begins_with("TrackDeflector_"):
			(child as CollisionShape3D).disabled = true
	# These two calls are the sole source of truth for wheel appearance.
	# Clear generated geometry synchronously before rebuilding so there is no
	# stale editor/runtime copy and no frame with duplicate wheel assemblies.
	_build_classic_bowl(assembly, outer_track)
	_build_classic_rotor(rotor)
	_validate_generated_wheel(assembly, rotor)


func _validate_generated_wheel(assembly: Node3D, rotor: Node3D) -> void:
	var bowl: Node3D = assembly.get_node_or_null("ClassicRouletteBowl") as Node3D
	var wheelhead: Node3D = rotor.get_node_or_null("ClassicNumberedWheelhead") as Node3D
	if not is_instance_valid(bowl) or not is_instance_valid(wheelhead):
		push_error("Roulette centralized builder failed to create the bowl and numbered wheelhead.")
		return
	var cups: int = wheelhead.find_children("NumberedCup_*", "MeshInstance3D", false, false).size()
	var frets: int = wheelhead.find_children("NumberedFret_*", "MeshInstance3D", false, false).size()
	var floors: int = rotor.find_children("NumberedPocketFloor_*", "CollisionShape3D", false, false).size()
	if cups != Rules.POCKET_COUNT or frets != Rules.POCKET_COUNT or floors != Rules.POCKET_COUNT:
		push_error("Roulette wheel build incomplete: %d cups, %d frets, %d pocket floors; expected 37 of each." % [cups, frets, floors])


func _build_classic_bowl(assembly: Node3D, outer_track: Node3D) -> void:
	# Always rebuild from this builder's specification. Never trust a stale
	# generated node left by an earlier scene/script revision.
	var previous_bowl: Node = assembly.get_node_or_null("ClassicRouletteBowl")
	if is_instance_valid(previous_bowl):
		assembly.remove_child(previous_bowl)
		previous_bowl.queue_free()
	var bowl := Node3D.new()
	bowl.name = "ClassicRouletteBowl"
	assembly.add_child(bowl)
	var timber := _roulette_material(Color("#321b11"), 0.12, 0.3)
	var dark_track := _roulette_material(Color("#202326"), 0.72, 0.24)
	var brass := _roulette_material(Color("#c99c55"), 0.84, 0.2)
	var pale_brass := _roulette_material(Color("#f0d69a"), 0.78, 0.18)
	var green_felt := _roulette_material(Color("#123d30"), 0.08, 0.78)
	# Broad wooden bowl lip and base, kept low so it reads as a machined wheel
	# rather than a tall decorative cage.
	var base := CylinderMesh.new()
	base.top_radius = 1.015
	base.bottom_radius = 1.035
	base.height = 0.115
	base.radial_segments = 128
	_add_roulette_mesh(bowl, "BowlTimberBase", base, timber, Vector3(0.0, -0.055, 0.0))
	var outer_wood := _make_torus(0.985, 0.045, 128)
	_add_roulette_mesh(bowl, "BowlOuterTimberLip", outer_wood, timber, Vector3(0.0, 0.035, 0.0))
	var brass_outer := _make_torus(0.985, 0.012, 128)
	_add_roulette_mesh(bowl, "BowlOuterBrassInlay", brass_outer, brass, Vector3(0.0, 0.072, 0.0))
	# The outer ball race is a continuous inward slope. Its collision ramp is
	# built from overlapping radial supports immediately below.
	var track_surface := _make_sloped_annulus(0.755, 0.965, 144, 0.078, 0.115)
	_add_roulette_mesh(bowl, "ContinuousBallTrackVisual", track_surface, dark_track, Vector3.ZERO)
	var track_inner := _make_torus(0.755, 0.018, 128)
	_add_roulette_mesh(bowl, "BallTrackInnerBrassGuide", track_inner, pale_brass, Vector3(0.0, 0.078, 0.0))
	var track_outer := _make_torus(0.955, 0.022, 128)
	_add_roulette_mesh(bowl, "BallTrackOuterBrassRim", track_outer, brass, Vector3(0.0, 0.115, 0.0))
	var track_ramp_angle: float = -atan2(0.115 - 0.078, 0.965 - 0.755)
	for index: int in range(72):
		var angle: float = float(index) / 72.0 * TAU
		var track_support := CollisionShape3D.new()
		track_support.name = "BallTrackRampSupport_%02d" % index
		var track_shape := BoxShape3D.new()
		track_shape.size = Vector3(0.078, 0.014, 0.23)
		track_support.shape = track_shape
		var track_basis: Basis = Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, track_ramp_angle)
		track_support.transform = Transform3D(track_basis, Vector3(sin(angle) * 0.86, 0.0965, cos(angle) * 0.86))
		outer_track.add_child(track_support)
	# The broad green apron slopes from the ball race down to the numbered rotor.
	var apron := _make_sloped_annulus(0.735, 0.825, 128, 0.022, 0.078)
	_add_roulette_mesh(bowl, "SlopedRouletteApron", apron, green_felt, Vector3.ZERO)
	var apron_inner := _make_torus(0.735, 0.012, 128)
	_add_roulette_mesh(bowl, "ApronInnerBrassEdge", apron_inner, brass, Vector3(0.0, 0.022, 0.0))
	var apron_outer := _make_torus(0.825, 0.012, 128)
	_add_roulette_mesh(bowl, "ApronOuterBrassEdge", apron_outer, brass, Vector3(0.0, 0.078, 0.0))
	# Seventy-two overlapping radial collision tiles form one continuous ramp.
	# Each tile is tilted so gravity carries the ball inward instead of trapping
	# it on a level ring at the outside of the wheel.
	var ramp_angle: float = -atan2(0.078 - 0.022, 0.825 - 0.735)
	for index: int in range(72):
		var angle: float = float(index) / 72.0 * TAU
		var apron_tile := CollisionShape3D.new()
		apron_tile.name = "ApronSupport_%02d" % index
		var apron_shape := BoxShape3D.new()
		apron_shape.size = Vector3(0.078, 0.014, 0.102)
		apron_tile.shape = apron_shape
		var ramp_basis: Basis = Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, ramp_angle)
		apron_tile.transform = Transform3D(ramp_basis, Vector3(sin(angle) * 0.78, 0.05, cos(angle) * 0.78))
		outer_track.add_child(apron_tile)
	# Eight classic metal diamonds/canoes, evenly spaced around the stator.
	for index: int in range(8):
		var angle: float = float(index) / 8.0 * TAU + PI / 8.0
		var diamond := MeshInstance3D.new()
		diamond.name = "ApronDeflector_%02d" % index
		var diamond_mesh := BoxMesh.new()
		diamond_mesh.size = Vector3(0.12, 0.035, 0.052)
		diamond.mesh = diamond_mesh
		diamond.material_override = pale_brass
		diamond.position = Vector3(sin(angle) * 0.785, 0.058, cos(angle) * 0.785)
		diamond.rotation.y = angle
		bowl.add_child(diamond)
	# Add the eight matching fixed diamond collisions to the stator. They
	# replace the disabled legacy blocks and never touch the rotating rotor.
	for index: int in range(8):
		var angle: float = float(index) / 8.0 * TAU + PI / 8.0
		var shape := CollisionShape3D.new()
		shape.name = "ApronDeflectorCollision_%02d" % index
		var box := BoxShape3D.new()
		box.size = Vector3(0.12, 0.055, 0.045)
		shape.shape = box
		shape.position = Vector3(sin(angle) * 0.785, 0.065, cos(angle) * 0.785)
		shape.rotation.y = angle
		outer_track.add_child(shape)


func _build_classic_rotor(rotor: Node3D) -> void:
	# Rebuild the wheelhead every time from the centralized specification.
	# The previous early-return kept stale/empty wheelheads alive at runtime,
	# even when the builder had changed and the editor showed newer geometry.
	var previous_wheelhead: Node = rotor.get_node_or_null("ClassicNumberedWheelhead")
	if is_instance_valid(previous_wheelhead):
		rotor.remove_child(previous_wheelhead)
		previous_wheelhead.queue_free()
	# Pocket floors are generated alongside the wheelhead; remove the prior
	# generation as a set so repeated builds never stack invisible collisions.
	for child: Node in rotor.get_children():
		if str(child.name).begins_with("NumberedPocketFloor_"):
			rotor.remove_child(child)
			child.queue_free()
	# The old scene wheel was a flat disc with small square pocket tiles and a
	# block hub. Remove every legacy rotor mesh, not just the few known names.
	# Keep CollisionShape3D nodes and Label3D number plaques: physics and the
	# standard European pocket anchors remain authored and are still required.
	_hide_legacy_rotor_meshes(rotor)
	var wheelhead := Node3D.new()
	wheelhead.name = "ClassicNumberedWheelhead"
	rotor.add_child(wheelhead)
	var brass := _roulette_material(Color("#d4ad68"), 0.86, 0.18)
	var red := _roulette_material(Color("#a91f2b"), 0.18, 0.34)
	var black := _roulette_material(Color("#11151a"), 0.28, 0.3)
	var green := _roulette_material(Color("#087548"), 0.18, 0.32)
	var ivory := _roulette_material(Color("#f3e7c9"), 0.08, 0.32)
	# Rebuild the rotating wheelhead as a single coherent assembly: dark timber
	# backing, 37 colored pocket cups, brass frets, readable number plaques,
	# and a tapered central turret. No legacy flat-disc artwork remains.
	# The backing is ONLY the central wooden hub. It must not extend under
	# the numbered pocket ring: doing so covers all 37 colored pocket meshes
	# and produces the empty brown disc seen in the in-game screenshot.
	var backing := CylinderMesh.new()
	backing.top_radius = 0.575
	backing.bottom_radius = 0.585
	backing.height = 0.055
	backing.radial_segments = 144
	_add_roulette_mesh(wheelhead, "NumberedWheelheadBacking", backing, _roulette_material(Color("#3a2418"), 0.28, 0.3), Vector3(0.0, 0.005, 0.0))
	var backing_inlay := _make_torus(0.568, 0.009, 128)
	_add_roulette_mesh(wheelhead, "WheelheadOuterBrassInlay", backing_inlay, brass, Vector3(0.0, 0.037, 0.0))
	# Hide the tiny square tiles; replace them with 37 proper radial pocket
	# compartments and retain the authored collision floors/frets.
	for number: int in range(Rules.POCKET_COUNT):
		var old_surface: MeshInstance3D = rotor.get_node_or_null("PocketSurface_%02d" % number) as MeshInstance3D
		if is_instance_valid(old_surface):
			old_surface.visible = false
		var old_divider: MeshInstance3D = rotor.get_node_or_null("PocketDividerVisual_%02d" % number) as MeshInstance3D
		if is_instance_valid(old_divider):
			old_divider.visible = false
		var old_lip: MeshInstance3D = rotor.get_node_or_null("PocketLipVisual_%02d" % number) as MeshInstance3D
		if is_instance_valid(old_lip):
			old_lip.visible = false
		var angle: float = _pocket_angle_for_number(number)
		var material: Material = green if number == 0 else (red if Rules.pocket_color(number) == &"red" else black)
		var cup := MeshInstance3D.new()
		cup.name = "NumberedCup_%02d" % number
		cup.mesh = _make_pocket_prism(0.585, 0.735, angle, TAU / float(Rules.POCKET_COUNT) * 0.46, 0.018)
		cup.material_override = material
		wheelhead.add_child(cup)
		# Each numbered compartment gets a real floor on the rotating body.
		# The ball can pass between the frets, settle on this floor, and be
		# resolved against this exact pocket's existing numbered anchor.
		var pocket_floor := CollisionShape3D.new()
		pocket_floor.name = "NumberedPocketFloor_%02d" % number
		var pocket_floor_shape := BoxShape3D.new()
		pocket_floor_shape.size = Vector3(0.094, 0.014, 0.15)
		pocket_floor.shape = pocket_floor_shape
		pocket_floor.position = Vector3(sin(angle) * 0.66, 0.011, cos(angle) * 0.66)
		pocket_floor.rotation.y = angle
		rotor.add_child(pocket_floor)
		# Brass fret: a narrow raised radial separator at every pocket boundary.
		var fret := MeshInstance3D.new()
		fret.name = "NumberedFret_%02d" % number
		var fret_mesh := BoxMesh.new()
		fret_mesh.size = Vector3(0.012, 0.045, 0.15)
		fret.mesh = fret_mesh
		fret.material_override = brass
		fret.position = Vector3(sin(angle + PI / Rules.POCKET_COUNT) * 0.66, 0.052, cos(angle + PI / Rules.POCKET_COUNT) * 0.66)
		fret.rotation.y = angle + PI / Rules.POCKET_COUNT
		wheelhead.add_child(fret)
		# Number plaques follow the standard European sequence around the rim.
		var label: Label3D = rotor.get_node_or_null("PocketLabel_%02d" % number) as Label3D
		if is_instance_valid(label):
			var label_angle: float = angle
			label.position = Vector3(sin(label_angle) * 0.775, 0.105, cos(label_angle) * 0.775)
			label.rotation = Vector3(PI * 0.5, label_angle, 0.0)
			label.font_size = 72
			label.pixel_size = 0.00115
			label.modulate = Color("#fff3d8")
			label.outline_size = 6
			label.outline_modulate = Color("#17120d")
			label.visible = true
	# Replace the flat cylinder hub with a recognisable central cone and turret.
	var inner_core: CollisionShape3D = rotor.get_node_or_null("InnerCore") as CollisionShape3D
	if is_instance_valid(inner_core) and inner_core.shape is CylinderShape3D:
		var core_shape: CylinderShape3D = (inner_core.shape as CylinderShape3D).duplicate() as CylinderShape3D
		core_shape.radius = 0.52
		core_shape.height = 0.30
		inner_core.shape = core_shape
		inner_core.position.y = 0.15
	var cone := CylinderMesh.new()
	cone.top_radius = 0.12
	cone.bottom_radius = 0.49
	cone.height = 0.20
	cone.radial_segments = 96
	_add_roulette_mesh(wheelhead, "CentralRouletteCone", cone, timber_material(), Vector3(0.0, 0.075, 0.0))
	var spindle := CylinderMesh.new()
	spindle.top_radius = 0.075
	spindle.bottom_radius = 0.11
	spindle.height = 0.19
	spindle.radial_segments = 48
	_add_roulette_mesh(wheelhead, "CentralTurretStem", spindle, brass, Vector3(0.0, 0.22, 0.0))
	var cap := SphereMesh.new()
	cap.radius = 0.105
	cap.height = 0.08
	cap.radial_segments = 32
	cap.rings = 16
	_add_roulette_mesh(wheelhead, "CentralTurretCap", cap, ivory, Vector3(0.0, 0.34, 0.0))
	var crown := _make_torus(0.12, 0.012, 48)
	_add_roulette_mesh(wheelhead, "TurretGoldCollar", crown, brass, Vector3(0.0, 0.265, 0.0))


func _hide_legacy_rotor_meshes(rotor: Node) -> void:
	for child: Node in rotor.get_children():
		if child is MeshInstance3D:
			# PocketSurface nodes are the stable numbered anchors used by the
			# physics/result resolver. Keep the nodes but remove their old square
			# tile meshes. All other legacy rotor artwork is obsolete and deleted.
			if str(child.name).begins_with("PocketSurface_"):
				(child as MeshInstance3D).visible = false
				(child as MeshInstance3D).mesh = null
			else:
				rotor_child_detach_and_free(child)
		elif child is Node:
			_hide_legacy_rotor_meshes(child)


func rotor_child_detach_and_free(child: Node) -> void:
	var parent_node: Node = child.get_parent()
	if is_instance_valid(parent_node):
		parent_node.remove_child(child)
	child.queue_free()


func _pocket_angle_for_number(number: int) -> float:
	var order: Array[int] = [0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10, 5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26]
	var index: int = order.find(number)
	return float(index) / float(order.size()) * TAU


func _make_pocket_prism(inner_radius: float, outer_radius: float, center_angle: float, half_angle: float, height: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var steps: int = 2
	for layer: int in range(2):
		var y: float = 0.018 if layer == 0 else 0.018 + height
		for index: int in range(steps + 1):
			var angle: float = center_angle - half_angle + (2.0 * half_angle) * float(index) / float(steps)
			vertices.append(Vector3(sin(angle) * inner_radius, y, cos(angle) * inner_radius))
			vertices.append(Vector3(sin(angle) * outer_radius, y, cos(angle) * outer_radius))
			normals.append(Vector3.UP)
			normals.append(Vector3.UP)
	for index: int in range(steps):
		var a: int = index * 2
		var b: int = a + 1
		var c: int = (index + 1) * 2
		var d: int = c + 1
		indices.append_array(PackedInt32Array([a, b, c, b, d, c]))
		indices.append_array(PackedInt32Array([c, b, a, c, d, b]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_annulus(inner_radius: float, outer_radius: float, segments: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for index: int in range(segments):
		var a: float = float(index) / float(segments) * TAU
		var b: float = float(index + 1) / float(segments) * TAU
		var base: int = vertices.size()
		vertices.append_array(PackedVector3Array([
			Vector3(sin(a) * inner_radius, 0.0, cos(a) * inner_radius),
			Vector3(sin(a) * outer_radius, 0.0, cos(a) * outer_radius),
			Vector3(sin(b) * inner_radius, 0.0, cos(b) * inner_radius),
			Vector3(sin(b) * outer_radius, 0.0, cos(b) * outer_radius)
		]))
		normals.append_array(PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]))
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base + 1, base + 3, base + 2]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## Build the green apron with a radial height change so it visually matches its
## collision ramp: the outer edge is higher than the inner pocket edge.
func _make_sloped_annulus(inner_radius: float, outer_radius: float, segments: int, inner_y: float, outer_y: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var slope: float = (outer_y - inner_y) / maxf(outer_radius - inner_radius, 0.001)
	for index: int in range(segments):
		var a: float = float(index) / float(segments) * TAU
		var b: float = float(index + 1) / float(segments) * TAU
		var base: int = vertices.size()
		vertices.append_array(PackedVector3Array([
			Vector3(sin(a) * inner_radius, inner_y, cos(a) * inner_radius),
			Vector3(sin(a) * outer_radius, outer_y, cos(a) * outer_radius),
			Vector3(sin(b) * inner_radius, inner_y, cos(b) * inner_radius),
			Vector3(sin(b) * outer_radius, outer_y, cos(b) * outer_radius)
		]))
		normals.append_array(PackedVector3Array([
			Vector3(-sin(a) * slope, 1.0, -cos(a) * slope).normalized(),
			Vector3(-sin(a) * slope, 1.0, -cos(a) * slope).normalized(),
			Vector3(-sin(b) * slope, 1.0, -cos(b) * slope).normalized(),
			Vector3(-sin(b) * slope, 1.0, -cos(b) * slope).normalized()
		]))
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base + 1, base + 3, base + 2]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_torus(radius: float, tube: float, segments: int) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(0.01, radius - tube)
	mesh.outer_radius = radius + tube
	mesh.rings = segments
	mesh.ring_segments = 12
	return mesh


func _roulette_material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material


func timber_material() -> StandardMaterial3D:
	return _roulette_material(Color("#4a2818"), 0.12, 0.32)


func _add_roulette_mesh(parent_node: Node3D, mesh_name: String, mesh: Mesh, material: Material, mesh_position: Vector3) -> MeshInstance3D:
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
	var spawn_local: Vector3 = wheel_rotor.to_local(ball_spawn.global_position)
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
	var wheel_scale: float = maxf(wheel_rotor.global_basis.y.length(), 0.001)
	var local_ball_radius: float = ball_radius / wheel_scale
	var height: float = lerpf(0.155, 0.062, smoothstep(0.55, 1.0, progress))
	if progress >= 1.0 and _ball_target_number >= 0 and _ball_target_number < pocket_anchors.size():
		var target_anchor: Node3D = pocket_anchors[_ball_target_number]
		var target_local: Vector3 = wheel_rotor.to_local(target_anchor.global_position)
		ball.global_position = wheel_rotor.to_global(Vector3(target_local.x, target_local.y + local_ball_radius, target_local.z))
		return
	ball.global_position = wheel_rotor.to_global(Vector3(sin(angle) * radius, height, cos(angle) * radius))
	ball.rotate_object_local(Vector3.UP, delta * 18.0 * (1.0 - progress * 0.8))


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
