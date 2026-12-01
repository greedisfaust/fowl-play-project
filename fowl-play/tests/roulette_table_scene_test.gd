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
		if is_instance_valid(roulette_ball):
			_check(roulette_ball.global_basis.is_equal_approx(Basis.IDENTITY), "Physics ball uses an unscaled world-space basis")
	_check(instance.get_node_or_null("ProximityArea") is Area3D, "Table proximity Area3D exists")
	var table_collision: Node = instance.get_node_or_null("Visuals/TableCollision")
	_check(table_collision is StaticBody3D and table_collision.get_child_count() == 6, "Physical table body, tabletop, and four legs have collision")
	var table_top: MeshInstance3D = instance.get_node_or_null("Visuals/TableTop") as MeshInstance3D
	var table_top_shape: CollisionShape3D = instance.get_node_or_null("Visuals/TableCollision/TableTopShape") as CollisionShape3D
	var table_body_shape: CollisionShape3D = instance.get_node_or_null("Visuals/TableCollision/TableBodyShape") as CollisionShape3D
	_check(is_instance_valid(table_top) and is_equal_approx(table_top.position.z, 0.42), "Extended tabletop is centered over the full wheel-and-board footprint")
	_check(is_instance_valid(table_top) and table_top.mesh is BoxMesh and is_equal_approx((table_top.mesh as BoxMesh).size.z, 3.5), "Walnut tabletop spans the full roulette assembly")
	_check(is_instance_valid(table_top_shape) and table_top_shape.shape is BoxShape3D and is_equal_approx((table_top_shape.shape as BoxShape3D).size.z, 3.5), "Tabletop collision matches the extended furniture surface")
	_check(is_instance_valid(table_body_shape) and table_body_shape.shape is BoxShape3D and is_equal_approx((table_body_shape.shape as BoxShape3D).size.z, 3.5), "Table body collision supports the full extended top")
	var board_felt: MeshInstance3D = instance.get_node_or_null("Visuals/BettingLayout/BoardFelt") as MeshInstance3D
	_check(is_instance_valid(board_felt) and is_equal_approx(board_felt.scale.x, 11.0) and is_equal_approx(board_felt.scale.z, 37.3), "Betting felt is reshaped around the actual betting grid")
	var premium_trim: Node3D = instance.get_node_or_null("Visuals/RoulettePremiumTableTrim") as Node3D
	var board_trim: Node3D = instance.get_node_or_null("Visuals/BettingLayout/RouletteInsetBoardTrim") as Node3D
	_check(is_instance_valid(premium_trim) and premium_trim.get_child_count() == 4, "Continuous brass perimeter trim finishes the full tabletop")
	_check(is_instance_valid(board_trim) and board_trim.get_child_count() == 4, "Betting board receives a fitted brass inset frame")
	var wheel_rotor: Node = instance.get_node_or_null("Visuals/WheelAssembly/WheelRotor")
	_check(wheel_rotor is AnimatableBody3D, "Wheel rotor is a physics-synchronized AnimatableBody3D")
	_check(instance.get_node_or_null("Visuals/WheelAssembly/OuterTrack") is StaticBody3D, "Outer ball track remains stationary")
	var outer_track: Node = instance.get_node_or_null("Visuals/WheelAssembly/OuterTrack")
	_check(is_instance_valid(outer_track), "Outer track node exists")
	if is_instance_valid(outer_track):
		_check(outer_track.find_children("OuterRail_*", "CollisionShape3D", false, false).size() == 37, "Outer track has 37 continuous rail segments")
		_check(outer_track.find_children("TrackFloor_*", "CollisionShape3D", false, false).size() == 37, "Outer track has 37 overlapping floor segments")
		_check(outer_track.find_children("TrackDeflector_*", "CollisionShape3D", false, false).size() == 6, "Six physical deflectors scatter the ball toward the wheel pockets")
	if is_instance_valid(wheel_rotor):
		_check(bool(wheel_rotor.get("sync_to_physics")), "Rotor collision moves on physics ticks")
		_check(wheel_rotor.get_child_count() >= 37, "Wheel rotor contains its rotating pocket assembly")
		var inner_core: CollisionShape3D = wheel_rotor.get_node_or_null("InnerCore") as CollisionShape3D
		_check(is_instance_valid(inner_core) and inner_core.shape is CylinderShape3D, "Single rotating inner core confines the ball to the pocket ring")
		_check(wheel_rotor.find_children("PocketFloor_*", "CollisionShape3D", false, false).size() == 37, "All 37 recessed pocket floors exist")
		_check(wheel_rotor.find_children("PocketLip_*", "CollisionShape3D", false, false).size() == 37, "All 37 pocket entry lips exist")
		_check(wheel_rotor.find_children("PocketDivider_*", "CollisionShape3D", false, false).size() == 37, "All 37 pocket separators exist")
		_check(wheel_rotor.find_children("PocketSurface_*", "MeshInstance3D", false, false).size() == 37, "All 37 colored pocket surfaces exist")
		_check(wheel_rotor.find_children("PocketLabel_*", "Label3D", false, false).size() == 37, "All 37 pocket numbers are visible")
	_check(instance.get_node_or_null("SlimWorldScreen") != null, "Shared SlimWorldScreen is connected")
	_check(instance.get_node_or_null("BettingKeypad") != null, "Shared BettingKeypad is connected")
	_check(instance.get_node_or_null("BettingTerminalDisplay") != null, "Betting terminal display exists")
	if is_instance_valid(visuals):
		_check(visuals.find_children("Label", "Label3D", true, false).size() == 75, "All number, street, outside, and special-bet labels are authored")
	var zero_label: Label3D = instance.get_node_or_null("Visuals/BettingLayout/Spot_straight_00/Label") as Label3D
	var red_label: Label3D = instance.get_node_or_null("Visuals/BettingLayout/Spot_red/Label") as Label3D
	var street_label: Label3D = instance.get_node_or_null("Visuals/BettingLayout/Spot_street_1/Label") as Label3D
	_check(is_instance_valid(zero_label) and zero_label.text == "0", "Zero pocket is visibly labelled")
	_check(is_instance_valid(zero_label) and zero_label.pixel_size >= 0.0012, "Betting labels use the improved readable size")
	_check(is_instance_valid(zero_label) and zero_label.position.y > 0.01, "Betting labels sit visibly above the felt panel")
	_check(is_instance_valid(red_label) and red_label.text == "RED", "Outside bets are visibly labelled")
	_check(is_instance_valid(street_label) and street_label.position.y < 0.0, "Intersection labels remain printed on the felt beside their gold rings")

	var pocket_root: Node = instance.get_node_or_null("Visuals/WheelAssembly/WheelRotor/PocketAnchors")
	var pocket_numbers: Dictionary = {}
	var pocket_nodes: Dictionary = {}
	if is_instance_valid(pocket_root):
		for pocket: Node in pocket_root.get_children():
			if not pocket.has_meta("roulette_number"):
				continue
			var number: int = int(pocket.get_meta("roulette_number"))
			_check(RULES.is_valid_number(number), "Pocket metadata uses a valid European number")
			_check(not pocket_numbers.has(number), "Pocket numbers are unique")
			pocket_numbers[number] = true
			pocket_nodes[number] = pocket
	_check(pocket_numbers.size() == RULES.POCKET_COUNT, "All 37 European pocket anchors exist")
	if is_instance_valid(wheel_rotor):
		for number: int in range(RULES.POCKET_COUNT):
			var pocket_label: Label3D = wheel_rotor.get_node_or_null("PocketLabel_%02d" % number) as Label3D
			_check(is_instance_valid(pocket_label) and pocket_label.text == str(number), "Wheel rim visibly labels pocket %d" % number)
	var european_order: Array[int] = [0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10, 5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26]
	for pocket_index: int in range(european_order.size()):
		var number: int = european_order[pocket_index]
		var pocket: Node3D = pocket_nodes.get(number) as Node3D
		var angle: float = float(pocket_index) / float(european_order.size()) * TAU
		var expected_position: Vector3 = Vector3(sin(angle) * 0.66, 0.065, cos(angle) * 0.66)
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
		var bet_visual: MeshInstance3D = spot_anchor.get_node_or_null("Visual") as MeshInstance3D
		var is_panel_bet: bool = bet_type in [&"straight", &"dozen", &"column", &"red", &"black", &"odd", &"even", &"low", &"high"]
		_check(is_instance_valid(bet_visual), "Every betting position has a visual representation")
		if is_panel_bet and is_instance_valid(hit_shape) and hit_shape.shape is BoxShape3D and is_instance_valid(bet_visual):
			var panel_mesh: BoxMesh = bet_visual.mesh as BoxMesh
			var hit_box: BoxShape3D = hit_shape.shape as BoxShape3D
			_check(bet_visual.visible and is_instance_valid(panel_mesh), "Number and outside bets use visible panel geometry")
			_check(is_instance_valid(panel_mesh) and panel_mesh.size.is_equal_approx(Vector3(hit_box.size.x, 0.028, hit_box.size.z)), "Panel geometry matches its actual betting hit zone")
		elif is_instance_valid(bet_visual):
			_check(not bet_visual.visible, "Intersection bets use compact markers instead of overlapping rectangular panels")
		var spot_id: String = str(interactable.get_meta("roulette_spot_id", spot_anchor.name))
		_check(not actual_spot_ids.has(spot_id), "Every physical betting position has a unique spot ID")
		actual_spot_ids[spot_id] = true
		if is_instance_valid(hit_shape) and hit_shape.shape is BoxShape3D:
			var box: BoxShape3D = hit_shape.shape as BoxShape3D
			var center: Vector3 = spot_anchor.position + hit_shape.position
			spot_bounds.append({"id": spot_id, "left": center.x - box.size.x * 0.5, "right": center.x + box.size.x * 0.5, "top": center.z - box.size.z * 0.5, "bottom": center.z + box.size.z * 0.5})
		actual_keys[key] = true
		type_counts[bet_type] = int(type_counts.get(bet_type, 0)) + 1
	var expected: Array[String] = RULES.expected_bet_placement_keys()
	_check(actual_keys.size() == expected.size(), "All 157 betting positions are present")
	_check(actual_spot_ids.size() == 157, "All 157 physical betting spot IDs are unique")
	for first_index: int in range(spot_bounds.size()):
		for second_index: int in range(first_index + 1, spot_bounds.size()):
			var first: Dictionary = spot_bounds[first_index]
			var second: Dictionary = spot_bounds[second_index]
			var overlap_x: float = minf(float(first.get("right", 0.0)), float(second.get("right", 0.0))) - maxf(float(first.get("left", 0.0)), float(second.get("left", 0.0)))
			var overlap_z: float = minf(float(first.get("bottom", 0.0)), float(second.get("bottom", 0.0))) - maxf(float(first.get("top", 0.0)), float(second.get("top", 0.0)))
			_check(overlap_x <= 0.001 or overlap_z <= 0.001, "Betting hit zones do not overlap: %s / %s" % [str(first.get("id", "")), str(second.get("id", ""))])
	for expected_key: String in expected:
		_check(actual_keys.has(expected_key), "Authored betting layout includes " + expected_key)
	_check(int(type_counts.get(&"straight", 0)) == 37, "37 straight-up positions exist")
	_check(int(type_counts.get(&"split", 0)) == 60, "60 split positions exist")
	_check(int(type_counts.get(&"street", 0)) == 12, "12 street positions exist")
	_check(int(type_counts.get(&"trio", 0)) == 2, "2 zero-trio positions exist")
	_check(int(type_counts.get(&"corner", 0)) == 22, "22 corner positions exist")
	_check(int(type_counts.get(&"six_line", 0)) == 11, "11 six-line positions exist")
	_check(int(type_counts.get(&"dozen", 0)) == 3 and int(type_counts.get(&"column", 0)) == 3, "Dozen and column positions exist")
	_check(int(type_counts.get(&"red", 0)) == 1 and int(type_counts.get(&"black", 0)) == 1 and int(type_counts.get(&"odd", 0)) == 1 and int(type_counts.get(&"even", 0)) == 1 and int(type_counts.get(&"low", 0)) == 1 and int(type_counts.get(&"high", 0)) == 1, "All six outside bets exist")

	if is_instance_valid(visuals):
		_check(bool(instance.get("_visuals_ready")), "Visual builder binds the complete authored wheel and betting layout")
		_check(visuals.get("bet_spots").size() == 157, "Visual builder binds all 157 betting positions")
		var panel_frames: MultiMeshInstance3D = visuals.get("_bet_panel_frame_instance") as MultiMeshInstance3D
		_check(is_instance_valid(panel_frames) and panel_frames.multimesh.instance_count == 49, "Number and outside-bet panels receive the batched bronze frame")
		var chip_mesh: CylinderMesh = visuals.get("_chip_base_mesh") as CylinderMesh
		_check(is_instance_valid(chip_mesh) and chip_mesh.top_radius >= 0.017, "Player chips use the enlarged, more readable table scale")
		var intersection_markers: MultiMeshInstance3D = visuals.get("_bet_intersection_marker_instance") as MultiMeshInstance3D
		_check(is_instance_valid(intersection_markers) and intersection_markers.multimesh.instance_count == 108, "All 108 split, street, corner, trio, and line bets use clear intersection markers")
		_check(visuals.get("pocket_anchors").size() == 37, "Visual builder binds all 37 pocket anchors")
		var wheel_assembly: Node3D = instance.get_node("Visuals/WheelAssembly") as Node3D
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
	print("ROULETTE SCENE PASS: physical scene contract, 37 pockets, 157 unique betting positions, terminal, keypad, and spin control")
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
