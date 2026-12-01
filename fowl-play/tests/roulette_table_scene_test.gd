## Headless scene contract checks for the authored European Roulette table.
extends SceneTree

const TABLE_SCENE: PackedScene = preload("res://casino/tables/roulette/roulette_table.tscn")
const RULES = preload("res://casino/tables/roulette/roulette_rules.gd")
const BUILDER = preload("res://casino/tables/roulette/roulette_visual_builder.gd")
const TABLE = preload("res://casino/tables/roulette/roulette_table.gd")
var _failed: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var instance: Node = TABLE_SCENE.instantiate()
	_check(is_instance_valid(instance), "Roulette table scene instantiates")
	if not is_instance_valid(instance):
		quit(1)
		return
	root.add_child(instance)
	_check(instance.get_script() == TABLE, "Roulette scene root uses RouletteTable")
	var visuals: Node = instance.get_node_or_null("Visuals")
	_check(is_instance_valid(visuals) and visuals.get_script() == BUILDER, "Visuals uses RouletteVisualBuilder")
	if is_instance_valid(visuals):
		var roulette_ball: RigidBody3D = visuals.get("ball") as RigidBody3D
		_check(is_instance_valid(roulette_ball) and roulette_ball.get_parent() == visuals, "Physics ball is parented outside the scaled wheel assembly")
		_check(is_instance_valid(roulette_ball) and roulette_ball.visible, "Physical roulette ball is visible before the first spin")
		if is_instance_valid(roulette_ball):
			_check(is_equal_approx(roulette_ball.global_basis.x.length(), 1.0) and is_equal_approx(roulette_ball.global_basis.y.length(), 1.0) and is_equal_approx(roulette_ball.global_basis.z.length(), 1.0), "Physics ball uses an unscaled world-space basis")
	_check(instance.get_node_or_null("ProximityArea") is Area3D, "Table proximity Area3D exists")
	var table_collision: Node = instance.get_node_or_null("Visuals/TableCollision")
	_check(table_collision is StaticBody3D and table_collision.get_child_count() == 6, "Physical table body, tabletop, and four legs have collision")
	var table_top: MeshInstance3D = instance.get_node_or_null("Visuals/TableTop") as MeshInstance3D
	var table_top_shape: CollisionShape3D = instance.get_node_or_null("Visuals/TableCollision/TableTopShape") as CollisionShape3D
	var table_body_shape: CollisionShape3D = instance.get_node_or_null("Visuals/TableCollision/TableBodyShape") as CollisionShape3D
	_check(is_instance_valid(table_top) and table_top.position.y > 0.9 and table_top.position.z > 1.0, "Tabletop remains raised over the wheel-and-board assembly")
	_check(is_instance_valid(table_top) and table_top.mesh is BoxMesh and (table_top.mesh as BoxMesh).size.x > 1.5 and (table_top.mesh as BoxMesh).size.z > 3.0, "Walnut tabletop spans the roulette assembly")
	_check(is_instance_valid(table_top_shape) and table_top_shape.shape is BoxShape3D and (table_top_shape.shape as BoxShape3D).size.x > 1.5 and (table_top_shape.shape as BoxShape3D).size.z > 3.0, "Tabletop collision covers the extended furniture surface")
	_check(is_instance_valid(table_body_shape) and table_body_shape.shape is BoxShape3D and is_equal_approx((table_body_shape.shape as BoxShape3D).size.z, 3.5), "Table body collision supports the full extended top")
	var betting_layout: Node3D = instance.get_node_or_null("Visuals/BettingLayout") as Node3D
	var dozens_group: Node3D = instance.get_node_or_null("Visuals/BettingLayout/Dozens") as Node3D
	var numbers_group: Node3D = instance.get_node_or_null("Visuals/BettingLayout/NumberButtons") as Node3D
	var outside_group: Node3D = instance.get_node_or_null("Visuals/BettingLayout/OutsideBets") as Node3D
	_check(is_instance_valid(dozens_group) and dozens_group.get_child_count() == 3, "All three dozen buttons are grouped under Dozens")
	_check(is_instance_valid(numbers_group) and numbers_group.get_child_count() == 37, "All 37 number buttons are grouped under NumberButtons")
	_check(is_instance_valid(outside_group) and outside_group.get_child_count() == 6, "All six outside bets are grouped under OutsideBets")
	_check(is_instance_valid(betting_layout) and betting_layout.position.y > 1.0 and betting_layout.basis.x.length() > 0.85 and betting_layout.basis.x.length() < 1.0, "Betting layout remains aligned to the tabletop transform")
	var board_felt: MeshInstance3D = instance.get_node_or_null("Visuals/BettingLayout/BoardFelt") as MeshInstance3D
	_check(is_instance_valid(board_felt) and board_felt.mesh is BoxMesh and (board_felt.mesh as BoxMesh).size.is_equal_approx(Vector3(1.86, 0.04, 3.0)), "Emerald betting felt is fitted to the complete button layout")
	_check(is_instance_valid(board_felt) and board_felt.position.is_equal_approx(Vector3(0.0, -0.065, 0.195)), "Betting felt sits directly beneath the terminal buttons")
	_check((instance.get_node("Visuals/TableTop").get("mesh") as BoxMesh).size.z > 3.0, "Visible tabletop spans the roulette betting board")
	_check(instance.get_node_or_null("Visuals/BettingLayout/NumberRowGuide_0") == null, "No extra generated betting-grid guide lines are added")
	_check(instance.get_node_or_null("Visuals/RoulettePremiumTableTrim") == null, "No extra runtime table trim is generated")
	var wheel_rotor: Node = instance.get_node_or_null("Visuals/WheelAssembly/WheelRotor")
	_check(wheel_rotor is AnimatableBody3D, "Wheel rotor is a physics-synchronized AnimatableBody3D")
	_check(instance.get_node_or_null("Visuals/WheelAssembly/OuterTrack") is StaticBody3D, "Outer ball track remains stationary")
	var outer_track: Node = instance.get_node_or_null("Visuals/WheelAssembly/OuterTrack")
	_check(is_instance_valid(outer_track), "Outer track node exists")
	if is_instance_valid(outer_track):
		_check(outer_track.find_children("OuterRail_*", "CollisionShape3D", false, false).size() == 37, "Outer track has 37 continuous rail segments")
		var outer_rail: CollisionShape3D = outer_track.get_node_or_null("OuterRail_00") as CollisionShape3D
		_check(is_instance_valid(outer_rail) and outer_rail.shape is BoxShape3D and is_equal_approx((outer_rail.shape as BoxShape3D).size.y, 0.60) and is_equal_approx(outer_rail.position.y, 0.30), "Outer rail collider is tall enough to contain a deflector bounce")
		_check(outer_track.find_children("TrackFloor_*", "CollisionShape3D", false, false).size() == 37, "Outer track has 37 overlapping floor segments")
		_check(outer_track.find_children("TrackDeflector_*", "CollisionShape3D", false, false).size() == 6, "Six physical deflectors scatter the ball toward the wheel pockets")
	if is_instance_valid(wheel_rotor):
		_check(bool(wheel_rotor.get("sync_to_physics")), "Rotor collision moves on physics ticks")
		_check(wheel_rotor.get_child_count() >= 37, "Wheel rotor contains its rotating pocket assembly")
		var inner_core: CollisionShape3D = wheel_rotor.get_node_or_null("InnerCore") as CollisionShape3D
		_check(is_instance_valid(inner_core) and inner_core.shape is CylinderShape3D, "Single rotating inner core confines the ball to the pocket ring")
		_check(is_instance_valid(inner_core) and inner_core.shape is CylinderShape3D and is_equal_approx((inner_core.shape as CylinderShape3D).height, 0.60) and is_equal_approx(inner_core.position.y, 0.30), "Inner core collider contains deflector-launched ball trajectories")
		_check(wheel_rotor.find_children("PocketFloor_*", "CollisionShape3D", false, false).size() == 37, "All 37 recessed pocket floors exist")
		_check(wheel_rotor.find_children("PocketLip_*", "CollisionShape3D", false, false).size() == 37, "All 37 pocket entry lips exist")
		_check(wheel_rotor.find_children("PocketDivider_*", "CollisionShape3D", false, false).size() == 37, "All 37 pocket separators exist")
		_check(wheel_rotor.find_children("PocketSurface_*", "MeshInstance3D", false, false).size() == 37, "All 37 colored pocket surfaces exist")
		_check(wheel_rotor.find_children("PocketLabel_*", "Label3D", false, false).size() == 37, "All 37 pocket numbers are visible")
	_check(instance.get_node_or_null("SlimWorldScreen") != null, "Shared SlimWorldScreen is connected")
	_check(instance.get_node_or_null("BettingKeypad") != null, "Shared BettingKeypad is connected")
	_check(instance.get_node_or_null("BettingTerminalDisplay") != null, "Betting terminal display exists")
	if is_instance_valid(visuals):
		_check(visuals.get_node_or_null("BettingLayout/NumberButtons/Number_36") != null, "TerminalButton betting layout is present")
	var zero_label: MeshInstance3D = instance.get_node_or_null("Visuals/BettingLayout/NumberButtons/Number_00/Visuals/ButtonKey/ButtonLabel") as MeshInstance3D
	var red_label: MeshInstance3D = instance.get_node_or_null("Visuals/BettingLayout/OutsideBets/Outside_red/Visuals/ButtonKey/ButtonLabel") as MeshInstance3D
	var dozen_label: MeshInstance3D = instance.get_node_or_null("Visuals/BettingLayout/Dozens/Dozen_1/Visuals/ButtonKey/ButtonLabel") as MeshInstance3D
	var high_label: MeshInstance3D = instance.get_node_or_null("Visuals/BettingLayout/OutsideBets/Outside_high/Visuals/ButtonKey/ButtonLabel") as MeshInstance3D
	_check(is_instance_valid(zero_label) and (zero_label.mesh as TextMesh).text == "0", "Zero pocket is visibly labelled on its physical button")
	_check(is_instance_valid(red_label) and (red_label.mesh as TextMesh).text == "RED", "Red outside bet is visibly labelled on its physical button")
	_check(is_instance_valid(dozen_label) and (dozen_label.mesh as TextMesh).text == "1ST 12", "First dozen uses the requested physical button label")
	_check(is_instance_valid(high_label) and (high_label.mesh as TextMesh).text == "19-36", "High outside bet is presented as 19-36")
	var wide_bet: Node3D = instance.get_node_or_null("Visuals/BettingLayout/OutsideBets/Outside_red") as Node3D
	var wide_face: MeshInstance3D = wide_bet.get_node_or_null("Visuals/ButtonKey/KeyMesh") as MeshInstance3D if is_instance_valid(wide_bet) else null
	var wide_hit: CollisionShape3D = wide_bet.get_node_or_null("InteractionBody/CollisionShape3D") as CollisionShape3D if is_instance_valid(wide_bet) else null
	var number_button: Node3D = instance.get_node_or_null("Visuals/BettingLayout/NumberButtons/Number_01") as Node3D
	_check(is_instance_valid(wide_face) and is_instance_valid(wide_hit) and wide_hit.shape is BoxShape3D, "Wide outside bets retain the shared TerminalButton mesh and collision")
	_check(is_instance_valid(number_button) and number_button.scale.is_equal_approx(Vector3(1.28, 1.28, 1.28)), "Number buttons retain their original authored scale")
	_check(is_instance_valid(wide_bet) and wide_bet.scale.is_equal_approx(Vector3(2.72, 1.36, 1.36)), "Wide bets retain their authored two-button scene scale")
	_check(is_instance_valid(wide_bet) and is_equal_approx(absf(wide_bet.rotation.y), PI * 0.5), "Wide outside bets rotate to follow the long horizontal board axis")
	var zero_button: Node3D = instance.get_node("Visuals/BettingLayout/NumberButtons/Number_00") as Node3D
	var number_01: Node3D = instance.get_node("Visuals/BettingLayout/NumberButtons/Number_01") as Node3D
	var number_02: Node3D = instance.get_node("Visuals/BettingLayout/NumberButtons/Number_02") as Node3D
	var number_03: Node3D = instance.get_node("Visuals/BettingLayout/NumberButtons/Number_03") as Node3D
	var number_04: Node3D = instance.get_node("Visuals/BettingLayout/NumberButtons/Number_04") as Node3D
	var number_34: Node3D = instance.get_node("Visuals/BettingLayout/NumberButtons/Number_34") as Node3D
	var number_36: Node3D = instance.get_node("Visuals/BettingLayout/NumberButtons/Number_36") as Node3D
	_check(zero_button.position.z < number_01.position.z, "Green zero sits before the first number column")
	_check(number_01.position.z == number_02.position.z and number_02.position.z == number_03.position.z, "Each roulette column groups three consecutive numbers")
	_check(number_01.position.x < number_02.position.x and number_02.position.x < number_03.position.x, "Each column reads 1-2-3 across the three rows")
	_check(number_34.position.z > number_01.position.z and number_36.position.z == number_34.position.z, "The number grid spans twelve aligned columns")
	var dozen_1: Node3D = instance.get_node("Visuals/BettingLayout/Dozens/Dozen_1") as Node3D
	var dozen_2: Node3D = instance.get_node("Visuals/BettingLayout/Dozens/Dozen_2") as Node3D
	var dozen_3: Node3D = instance.get_node("Visuals/BettingLayout/Dozens/Dozen_3") as Node3D
	_check(dozen_1.position.x > number_03.position.x and dozen_2.position.x == dozen_1.position.x and dozen_3.position.x == dozen_1.position.x, "Dozen controls form one aligned band above the number grid")
	_check(dozen_1.position.z < dozen_2.position.z and dozen_2.position.z < dozen_3.position.z, "Dozen controls align over the three number groups")
	var low_bet: Node3D = instance.get_node("Visuals/BettingLayout/OutsideBets/Outside_low") as Node3D
	var even_bet: Node3D = instance.get_node("Visuals/BettingLayout/OutsideBets/Outside_even") as Node3D
	var red_bet: Node3D = instance.get_node("Visuals/BettingLayout/OutsideBets/Outside_red") as Node3D
	var black_bet: Node3D = instance.get_node("Visuals/BettingLayout/OutsideBets/Outside_black") as Node3D
	var odd_bet: Node3D = instance.get_node("Visuals/BettingLayout/OutsideBets/Outside_odd") as Node3D
	var high_bet: Node3D = instance.get_node("Visuals/BettingLayout/OutsideBets/Outside_high") as Node3D
	_check(low_bet.position.x < number_01.position.x and high_bet.position.x == low_bet.position.x, "Outside bets form one aligned band below the number grid")
	_check(low_bet.position.z < even_bet.position.z and even_bet.position.z < red_bet.position.z and red_bet.position.z < black_bet.position.z and black_bet.position.z < odd_bet.position.z and odd_bet.position.z < high_bet.position.z, "Outside bets follow the 1-18, EVEN, RED, BLACK, ODD, 19-36 order")

	_check(instance.get_node_or_null("Visuals/BettingLayout/Spot_column_1") == null, "Column betting buttons are removed from the board")
	_check(instance.get_node_or_null("Visuals/BettingLayout/Spot_split_1_2") == null, "Split betting labels and hit zones are removed from the board")

	var pocket_root: Node3D = wheel_rotor as Node3D
	var pocket_numbers: Dictionary = {}
	var pocket_nodes: Dictionary = {}
	if is_instance_valid(pocket_root):
		for pocket_number: int in range(RULES.POCKET_COUNT):
			var pocket: Node3D = pocket_root.get_node_or_null("PocketSurface_%02d" % pocket_number) as Node3D
			_check(is_instance_valid(pocket), "Authored pocket surface %02d exists" % pocket_number)
			if not is_instance_valid(pocket):
				continue
			_check(RULES.is_valid_number(pocket_number), "Pocket surface uses a valid European number")
			pocket_numbers[pocket_number] = true
			pocket_nodes[pocket_number] = pocket
	_check(pocket_numbers.size() == RULES.POCKET_COUNT, "All 37 authored pocket surfaces are present")
	if is_instance_valid(wheel_rotor):
		for number: int in range(RULES.POCKET_COUNT):
			var pocket_label: Label3D = wheel_rotor.get_node_or_null("PocketLabel_%02d" % number) as Label3D
			_check(is_instance_valid(pocket_label) and pocket_label.text == str(number), "Wheel rim visibly labels pocket %d" % number)
	var european_order: Array[int] = [0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10, 5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26]
	for pocket_index: int in range(european_order.size()):
		var number: int = european_order[pocket_index]
		var pocket: Node3D = pocket_nodes.get(number) as Node3D
		var angle: float = float(pocket_index) / float(european_order.size()) * TAU
		var expected_position: Vector3 = Vector3(sin(angle) * 0.66, 0.021, cos(angle) * 0.66)
		_check(is_instance_valid(pocket) and pocket.position.distance_to(expected_position) < 0.002, "European wheel order places pocket %d correctly" % number)


	var interactables: Array[Node] = []
	_collect_interactables(instance, interactables)
	var actual_keys: Dictionary = {}
	var actual_spot_ids: Dictionary = {}
	var spot_bounds: Array[Dictionary] = []
	var type_counts: Dictionary = {}
	for interactable: Node in interactables:
		if not interactable.has_meta("roulette_bet_type"):
			continue
		var bet_type: StringName = StringName(str(interactable.get_meta("roulette_bet_type")))
		var selection: Variant = interactable.get_meta("roulette_selection") if interactable.has_meta("roulette_selection") else null
		var key: String = RULES.bet_placement_key(bet_type, selection)
		_check(RULES.is_valid_bet(bet_type, selection), "Every authored betting position is a valid roulette bet")
		_check(not actual_keys.has(key), "Betting positions do not duplicate a standard coverage")
		var spot_anchor: Node3D = interactable.get_parent() as Node3D
		var hit_shape: CollisionShape3D = spot_anchor.get_node_or_null("InteractionBody/CollisionShape3D") as CollisionShape3D
		_check(is_instance_valid(hit_shape) and hit_shape.shape is BoxShape3D, "Every betting position has a box-shaped physical hit zone")
		var button_key: MeshInstance3D = spot_anchor.get_node_or_null("Visuals/ButtonKey/KeyMesh") as MeshInstance3D
		var button_label: MeshInstance3D = spot_anchor.get_node_or_null("Visuals/ButtonKey/ButtonLabel") as MeshInstance3D
		_check(is_instance_valid(button_key) and is_instance_valid(button_label) and button_label.mesh is TextMesh, "Every betting position reuses the shared TerminalButton scene")
		_check(spot_anchor.get_node_or_null("Visuals/ButtonHousing") is MeshInstance3D, "Every betting position has the shared TerminalButton housing")
		var spot_id: String = str(interactable.get_meta("roulette_spot_id", spot_anchor.name))
		_check(not actual_spot_ids.has(spot_id), "Every physical betting position has a unique spot ID")
		actual_spot_ids[spot_id] = true
		if is_instance_valid(hit_shape) and hit_shape.shape is BoxShape3D:
			var box: BoxShape3D = hit_shape.shape as BoxShape3D
			var center: Vector3 = spot_anchor.transform * hit_shape.position
			var scaled_width: float = box.size.x * spot_anchor.scale.x
			var scaled_depth: float = box.size.z * spot_anchor.scale.z
			spot_bounds.append({"id": spot_id, "left": center.x - scaled_width * 0.5, "right": center.x + scaled_width * 0.5, "top": center.z - scaled_depth * 0.5, "bottom": center.z + scaled_depth * 0.5})
		actual_keys[key] = true
		type_counts[bet_type] = int(type_counts.get(bet_type, 0)) + 1
	var expected: Array[String] = RULES.expected_table_bet_placement_keys()
	_check(actual_keys.size() == expected.size(), "Exactly 46 simplified betting positions are present")
	_check(actual_spot_ids.size() == 46, "All 46 physical TerminalButton betting IDs are unique")
	for first_index: int in range(spot_bounds.size()):
		for second_index: int in range(first_index + 1, spot_bounds.size()):
			var first: Dictionary = spot_bounds[first_index]
			var second: Dictionary = spot_bounds[second_index]
			var overlap_x: float = minf(float(first.get("right", 0.0)), float(second.get("right", 0.0))) - maxf(float(first.get("left", 0.0)), float(second.get("left", 0.0)))
			var overlap_z: float = minf(float(first.get("bottom", 0.0)), float(second.get("bottom", 0.0))) - maxf(float(first.get("top", 0.0)), float(second.get("top", 0.0)))
			_check(overlap_x <= 0.001 or overlap_z <= 0.001, "Physical button hit zones do not overlap: %s / %s" % [str(first.get("id", "")), str(second.get("id", ""))])
	for expected_key: String in expected:
		_check(actual_keys.has(expected_key), "Authored simplified board includes " + expected_key)
	_check(int(type_counts.get(&"straight", 0)) == 37, "37 number buttons exist")
	_check(int(type_counts.get(&"split", 0)) == 0 and int(type_counts.get(&"street", 0)) == 0 and int(type_counts.get(&"trio", 0)) == 0 and int(type_counts.get(&"corner", 0)) == 0 and int(type_counts.get(&"six_line", 0)) == 0 and int(type_counts.get(&"first_four", 0)) == 0, "Split and intersection bets are removed from the physical board")
	_check(int(type_counts.get(&"dozen", 0)) == 3 and int(type_counts.get(&"column", 0)) == 0, "Three dozen buttons remain and column bets are removed")
	_check(int(type_counts.get(&"red", 0)) == 1 and int(type_counts.get(&"black", 0)) == 1 and int(type_counts.get(&"odd", 0)) == 1 and int(type_counts.get(&"even", 0)) == 1 and int(type_counts.get(&"low", 0)) == 1 and int(type_counts.get(&"high", 0)) == 1, "All six outside bets exist")

	if is_instance_valid(visuals):
		_check(bool(instance.get("_visuals_ready")), "Visual builder binds the complete authored wheel and betting layout")
		_check(visuals.get("bet_spots").size() == 46, "Visual builder binds all 46 betting positions")
		var chip_mesh: CylinderMesh = visuals.get("_chip_base_mesh") as CylinderMesh
		_check(is_instance_valid(chip_mesh) and chip_mesh.top_radius >= 0.026, "Player chips are large enough to read clearly on the betting buttons")
		_check(visuals.get("pocket_anchors").size() == 37, "Visual builder binds all 37 pocket anchors")
		_check(visuals.has_method("get_ball_tracking_number") and visuals.has_method("is_spin_active"), "Wheel exposes live tracking and physical spin-state checks")
		var wheel_assembly: Node3D = instance.get_node("Visuals/WheelAssembly") as Node3D
		_check(wheel_assembly.get_node_or_null("RouletteTrackRim") == null, "No generated upright brass ring obscures the wheel")
		var live_outer_track: Node = wheel_assembly.get_node_or_null("OuterTrack")
		var visible_rail_count: int = 0
		if is_instance_valid(live_outer_track):
			for track_child: Node in live_outer_track.get_children():
				if track_child is MeshInstance3D and str(track_child.name).begins_with("TrackRailVisual_") and (track_child as MeshInstance3D).visible:
					visible_rail_count += 1
		_check(visible_rail_count == 37, "All 37 authored ball-track rail segments are visible")
		_check(is_instance_valid(live_outer_track) and live_outer_track.find_children("BallTrackRampSupport_*", "CollisionShape3D", false, false).size() == 72, "Outer ball race has 72 physical ramp supports")
		var first_track_support: CollisionShape3D = live_outer_track.get_node_or_null("BallTrackRampSupport_00") as CollisionShape3D if is_instance_valid(live_outer_track) else null
		_check(is_instance_valid(first_track_support) and first_track_support.shape is BoxShape3D and first_track_support.transform.basis.z.y > 0.1, "Outer ball race collision slopes down toward the wheel center")
		var classic_bowl: Node3D = wheel_assembly.get_node_or_null("ClassicRouletteBowl") as Node3D
		_check(is_instance_valid(classic_bowl), "Wheel has a dedicated fixed wooden bowl assembly")
		for bowl_part: String in ["BowlTimberBase", "BowlOuterTimberLip", "BowlOuterBrassInlay", "ContinuousBallTrackVisual", "BallTrackInnerBrassGuide", "BallTrackOuterBrassRim", "SlopedRouletteApron"]:
			var bowl_mesh: MeshInstance3D = classic_bowl.get_node_or_null(bowl_part) as MeshInstance3D if is_instance_valid(classic_bowl) else null
			_check(is_instance_valid(bowl_mesh) and bowl_mesh.visible and is_instance_valid(bowl_mesh.mesh), "Classic roulette bowl includes %s" % bowl_part)
		_check(is_instance_valid(classic_bowl) and classic_bowl.find_children("ApronDeflector_*", "MeshInstance3D", false, false).size() == 8, "Eight visible diamond deflectors surround the apron")
		_check(is_instance_valid(live_outer_track) and live_outer_track.find_children("ApronSupport_*", "CollisionShape3D", false, false).size() == 72, "Apron has 72 physical ramp supports beneath the ball")
		var first_apron_support: CollisionShape3D = live_outer_track.get_node_or_null("ApronSupport_00") as CollisionShape3D if is_instance_valid(live_outer_track) else null
		_check(is_instance_valid(first_apron_support) and first_apron_support.shape is BoxShape3D and first_apron_support.transform.basis.z.y > 0.4, "Apron support collision is tilted inward to guide the ball down the slope")
		var apron_surface: MeshInstance3D = classic_bowl.get_node_or_null("SlopedRouletteApron") as MeshInstance3D if is_instance_valid(classic_bowl) else null
		var apron_mesh: ArrayMesh = apron_surface.mesh as ArrayMesh if is_instance_valid(apron_surface) else null
		var apron_has_height_change: bool = false
		if is_instance_valid(apron_mesh) and apron_mesh.get_surface_count() > 0:
			var apron_arrays: Array = apron_mesh.surface_get_arrays(0)
			var apron_vertices: PackedVector3Array = apron_arrays[Mesh.ARRAY_VERTEX]
			var apron_min_y: float = INF
			var apron_max_y: float = -INF
			for apron_vertex: Vector3 in apron_vertices:
				apron_min_y = minf(apron_min_y, apron_vertex.y)
				apron_max_y = maxf(apron_max_y, apron_vertex.y)
			apron_has_height_change = apron_max_y - apron_min_y > 0.05
		_check(apron_has_height_change, "Green apron mesh is physically shaped as an inward slope")
		_check(is_instance_valid(live_outer_track) and live_outer_track.find_children("ApronDeflectorCollision_*", "CollisionShape3D", false, false).size() == 8, "Eight deflectors have matching physical collision")
		var classic_rotor: Node3D = wheel_rotor.get_node_or_null("ClassicNumberedWheelhead") as Node3D
		_check(is_instance_valid(classic_rotor) and classic_rotor.find_children("NumberedCup_*", "MeshInstance3D", false, false).size() == 37, "Rotor has 37 individual colored pocket compartments")
		var wheelhead_backing: MeshInstance3D = classic_rotor.get_node_or_null("NumberedWheelhead/NumberedWheelheadBacking") as MeshInstance3D if is_instance_valid(classic_rotor) else null
		var backing_cylinder: CylinderMesh = wheelhead_backing.mesh as CylinderMesh if is_instance_valid(wheelhead_backing) else null
		_check(is_instance_valid(backing_cylinder) and backing_cylinder.top_radius < 0.585, "Central wooden backing does not cover the 37 numbered pockets")
		_check(is_instance_valid(classic_rotor) and classic_rotor.find_children("NumberedFret_*", "MeshInstance3D", false, false).size() == 37, "Rotor has 37 visible metal pocket separators")
		_check(wheel_rotor.find_children("NumberedPocketFloor_*", "CollisionShape3D", false, false).size() == 37, "All 37 numbered pockets have physical collision floors")
		var zero_pocket_floor: CollisionShape3D = wheel_rotor.get_node_or_null("NumberedPocketFloor_00") as CollisionShape3D
		_check(is_instance_valid(zero_pocket_floor) and zero_pocket_floor.shape is BoxShape3D and (zero_pocket_floor.shape as BoxShape3D).size.x > 0.08, "Pocket floor is wide enough to physically catch the roulette ball")
		_check(is_instance_valid(classic_rotor) and classic_rotor.get_node_or_null("NumberedWheelheadBacking") is MeshInstance3D, "New wheelhead has its own solid timber backing plate")
		_check(wheel_rotor.get_node_or_null("RotorVisualDisc") == null and wheel_rotor.get_node_or_null("WheelHub") == null, "Legacy flat rotor disc and block hub are removed, not layered underneath")
		var legacy_surface: MeshInstance3D = wheel_rotor.get_node_or_null("PocketSurface_00") as MeshInstance3D
		_check(is_instance_valid(legacy_surface) and legacy_surface.mesh == null and not legacy_surface.visible, "Legacy square pocket tile mesh is removed while its physics anchor remains")
		var zero_plaque: Label3D = wheel_rotor.get_node_or_null("PocketLabel_00") as Label3D
		_check(is_instance_valid(zero_plaque) and zero_plaque.visible and zero_plaque.font_size >= 72, "Wheelhead has clearly readable number plaques")
		var live_ball: RigidBody3D = visuals.get("ball") as RigidBody3D
		_check(is_instance_valid(live_ball), "Roulette has a physical ball body")
		if is_instance_valid(live_ball):
			var initial_ball_position: Vector3 = live_ball.global_position
			visuals.call("begin_authoritative_spin", -1.0)
			for frame: int in range(36):
				visuals.call("advance_rotor", 1.0 / 60.0)
				await create_timer(1.0 / 60.0).timeout
			var ball_local_after_spin: Vector3 = wheel_rotor.to_local(live_ball.global_position)
			var ball_track_radius: float = Vector2(ball_local_after_spin.x, ball_local_after_spin.z).length()
			_check(live_ball.global_position.distance_to(initial_ball_position) > 0.08, "Physical roulette ball travels after spin launch")
			_check(ball_track_radius > 0.54 and ball_track_radius < 1.02, "Ball remains inside the track-to-pocket physical path")
			_check(ball_local_after_spin.y > -0.08 and ball_local_after_spin.y < 0.48, "Ball remains above the wheel assembly instead of falling through")
		_check(float(visuals.get("ball_radius")) >= 0.026, "Roulette ball is visibly enlarged")
		var divider: CollisionShape3D = wheel_rotor.get_node("PocketDivider_00") as CollisionShape3D
		var divider_shape: BoxShape3D = divider.shape as BoxShape3D
		var ball_radius: float = float(visuals.get("ball_radius"))
		var ball_diameter_local: float = 2.0 * ball_radius / wheel_assembly.scale.x
		var pocket_spacing: float = TAU * 0.66 / float(RULES.POCKET_COUNT)
		var clear_separator_gap: float = pocket_spacing - divider_shape.size.x
		_check(ball_diameter_local < clear_separator_gap, "World-scale roulette ball fits through the scaled pocket separator gap")

	var spin_button: Node = instance.get_node_or_null("Visuals/WheelAssembly/SpinControl/TerminalButton")
	_check(is_instance_valid(spin_button), "Physical spin terminal button exists")
	if is_instance_valid(spin_button):
		_check(spin_button.get("interactable") == spin_button.get_node_or_null("Interactable"), "Spin button is connected to its Interactable")
	var display: Node = instance.get_node_or_null("BettingTerminalDisplay")
	if is_instance_valid(display):
		_check(display.get("table") == instance, "Terminal display references the table root")
		_check(display.get("screen_text") == instance.get_node_or_null("SlimWorldScreen/WorldScreen/SubViewport/ScreenText"), "Terminal display references the screen text")

	var remote_snapshot: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.24, 0.18, -0.31))
	instance.call("_rpc_begin_spin", 1)
	instance.call("_rpc_sync_spin_snapshot", 1, remote_snapshot, 1.25)
	_check(bool(visuals.get("_remote_snapshot_received")), "Client replication handler accepts host spin snapshots")
	_check((visuals.get("_remote_target_ball_transform") as Transform3D).is_equal_approx(remote_snapshot), "Client stores the host ball transform without simulating a second result")
	_check(is_equal_approx(float(visuals.get("_remote_target_rotor_angle")), 1.25), "Client stores the host rotor angle")
	instance.call("_rpc_show_round_result", 12, remote_snapshot, 1.25, "ROUND WIN", "LANDED ON 12 RED", "RETURN 20", &"success")
	var replicated_ball: RigidBody3D = visuals.get("ball") as RigidBody3D
	_check(not bool(instance.get("_spinning")), "Replicated host result closes the client spin")
	_check(is_instance_valid(replicated_ball) and replicated_ball.freeze, "Client freezes the ball after the host result")
	_check(is_instance_valid(replicated_ball) and replicated_ball.global_transform.is_equal_approx(remote_snapshot), "Client snaps to the host's final physical ball transform")

	instance.free()
	if _failed:
		quit(1)
		return
	print("ROULETTE SCENE PASS: physical scene contract, 37 pockets, 46 TerminalButton bets, terminal, keypad, and spin control")
	quit(0)


func _collect_interactables(parent: Node, output: Array[Node]) -> void:
	for child: Node in parent.get_children():
		if child is Interactable:
			output.append(child)
		_collect_interactables(child, output)


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		push_error("ROULETTE SCENE FAIL: " + label)
