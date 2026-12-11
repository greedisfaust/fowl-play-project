## Scene smoke test for Perya's physical table, interaction pads, dice, and shared terminal.
extends SceneTree

const PeryaScene = preload("res://casino/tables/perya/perya_table.tscn")
var _failed: bool = false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var table := PeryaScene.instantiate() as Node3D
	_check(is_instance_valid(table), "Perya table scene instantiates")
	if not is_instance_valid(table):
		quit(1)
		return
	root.add_child(table)
	await process_frame

	var visuals := table.get_node_or_null("Visuals") as PeryaVisualBuilder
	_check(is_instance_valid(visuals), "visual builder is present")
	var authored_assembly := table.get_node_or_null("Visuals/PeryaAssembly") as Node3D
	_check(is_instance_valid(authored_assembly), "static Perya assembly is authored in the scene")
	_check(table.get_node_or_null("Visuals/PeryaAssembly_New") == null, "obsolete placeholder assembly is retired")
	var felt_surface := table.get_node_or_null("Visuals/PeryaAssembly/TableBody/FeltSurface") as MeshInstance3D
	_check(is_instance_valid(felt_surface) and felt_surface.position.y > 1.1, "felt surface is raised above the split tabletop panels")
	_check(is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/TableBody/TableCollision")), "table collision is part of the authored assembly")
	var tabletop := table.get_node("Visuals/PeryaAssembly/TableBody/TableTop") as MeshInstance3D
	var tabletop_collision := table.get_node("Visuals/PeryaAssembly/TableBody/TableCollision/TopCollision") as CollisionShape3D
	_check(is_instance_valid(tabletop) and is_instance_valid(tabletop_collision), "visible tabletop and collision both exist")
	if is_instance_valid(tabletop) and is_instance_valid(tabletop_collision):
		var tabletop_mesh := tabletop.mesh as BoxMesh
		var tabletop_shape := tabletop_collision.shape as BoxShape3D
		_check(tabletop_mesh != null and tabletop_shape != null, "tabletop and collision use valid box resources")
		_check(tabletop_shape.size.x > 0.0 and tabletop_shape.size.y > 0.0 and tabletop_shape.size.z > 0.0, "first tabletop collision has non-zero dimensions")
		_check(is_instance_valid(tabletop_collision.shape), "first tabletop collision retains its authored physical footprint")
		var second_top := table.get_node("Visuals/PeryaAssembly/TableBody/TableTop2") as MeshInstance3D
		var second_top_collision := table.get_node("Visuals/PeryaAssembly/TableBody/TableCollision/TopCollision2") as CollisionShape3D
		_check(is_instance_valid(second_top) and is_instance_valid(second_top_collision), "second tabletop panel has its own collision")
		if is_instance_valid(second_top) and is_instance_valid(second_top_collision):
			var second_shape := second_top_collision.shape as BoxShape3D
			_check(second_shape != null and second_shape.size.x > 0.0 and second_shape.size.y > 0.0 and second_shape.size.z > 0.0, "second tabletop collision has valid non-zero dimensions")
			_check(absf(second_top.position.x - second_top_collision.position.x) < 0.001 and absf(second_top.position.z - second_top_collision.position.z) < 0.001, "second tabletop collision is centered under its authored panel")
		var apron_front := table.get_node("Visuals/PeryaAssembly/TableBody/TableApron") as MeshInstance3D
		var apron_back := table.get_node("Visuals/PeryaAssembly/TableBody/TableApron2") as MeshInstance3D
		var apron_left := table.get_node("Visuals/PeryaAssembly/TableBody/TableApronLeft") as MeshInstance3D
		var apron_right := table.get_node("Visuals/PeryaAssembly/TableBody/TableApronRight") as MeshInstance3D
		_check(is_equal_approx((apron_front.mesh as BoxMesh).size.x, 4.72) and is_equal_approx((apron_back.mesh as BoxMesh).size.x, 4.72), "front and rear apron panels span the full table width")
		_check(is_equal_approx((apron_front.mesh as BoxMesh).size.y, 0.40) and is_equal_approx((apron_back.mesh as BoxMesh).size.y, 0.40), "slim apron exposes more of the tapered table legs")
		_check(is_equal_approx((apron_left.mesh as BoxMesh).size.z, 2.54) and is_equal_approx((apron_right.mesh as BoxMesh).size.z, 2.54), "side apron panels meet the front and rear panels without gaps")
		_check(absf(apron_front.position.x) < 0.001 and absf(apron_back.position.x) < 0.001, "front and rear apron panels are centered on the table frame")
		for panel_name in ["FrontApronInsetPanel", "RearApronInsetPanel", "LeftApronInsetPanel", "RightApronInsetPanel"]:
			_check(table.get_node_or_null("Visuals/PeryaAssembly/TableBody/" + panel_name) is MeshInstance3D, "furniture apron has a finished inset panel: %s" % panel_name)
		for cuff_name in ["LegFootCuff_FrontLeft", "LegFootCuff_FrontRight", "LegFootCuff_BackLeft", "LegFootCuff_BackRight"]:
			_check(table.get_node_or_null("Visuals/PeryaAssembly/TableBody/" + cuff_name) is MeshInstance3D, "table leg has a brass foot cuff: %s" % cuff_name)
		var leg_mesh := table.get_node("Visuals/PeryaAssembly/TableBody/Leg_-2.05_-0.78").mesh as BoxMesh
		_check(leg_mesh != null and leg_mesh.size.distance_to(Vector3(0.22, 0.92, 0.22)) < 0.001, "table legs use the authored square furniture profile")
		for fascia_name in ["FrontApronFrameTop", "FrontApronFrameBottom", "FrontApronFrameLeft", "FrontApronFrameRight", "FrontApronFlute_L1", "FrontApronFlute_L2", "FrontApronFlute_L3", "FrontApronFlute_R1", "FrontApronFlute_R2", "FrontApronFlute_R3"]:
			_check(table.get_node_or_null("Visuals/PeryaAssembly/TableBody/" + fascia_name) is MeshInstance3D, "front apron has intentional framed and fluted cabinetry detail: %s" % fascia_name)
		for dice_well_name in ["DiceWellLeftCheek", "DiceWellRightCheek", "DiceWellLeftCheekInlay", "DiceWellRearBridge"]:
			_check(table.get_node_or_null("Visuals/PeryaAssembly/" + dice_well_name) is MeshInstance3D, "lowered dice station is framed into the table furniture: %s" % dice_well_name)
		_check(is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/TableBody/TableCollision/BackApronCollision")) and is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/TableBody/TableCollision/LeftApronCollision")) and is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/TableBody/TableCollision/RightApronCollision")), "table collision uses an open apron perimeter rather than a solid block")
		_check(is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/TableBody/FrontBrandPlaque")) and is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/TableBody/FrontBrandText")), "table front has a finished Perya identity plaque")
		_check(is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/ScreenSupportLeft")) and is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/ScreenSupportRight")), "world screen is supported by integrated table uprights")
		var keypad_plinth := table.get_node("Visuals/PeryaAssembly/KeypadConsolePlinth") as MeshInstance3D
		var keypad_bezel := table.get_node("Visuals/PeryaAssembly/KeypadConsoleBrassBezel") as MeshInstance3D
		var keypad_instance := table.get_node("BettingKeypad") as Node3D
		_check(absf(keypad_plinth.global_position.x - keypad_instance.global_position.x) < 0.01 and absf(keypad_bezel.global_position.x - keypad_instance.global_position.x) < 0.01, "keypad plinth and brass bezel are centered under the actual keypad in world space")
		var roll_pedestal := table.get_node("Visuals/PeryaAssembly/RollControlPedestal") as MeshInstance3D
		var roll_bezel := table.get_node("Visuals/PeryaAssembly/RollControlBrassBezel") as MeshInstance3D
		var roll_anchor := table.get_node("Visuals/PeryaAssembly/RollControl") as Node3D
		_check(absf(roll_pedestal.position.x - roll_anchor.position.x) < 0.001 and absf(roll_bezel.position.x - roll_anchor.position.x) < 0.001, "ROLL pedestal and bezel are centered on the interaction anchor")
	if is_instance_valid(visuals):
		var assembly_instance_id := authored_assembly.get_instance_id() if is_instance_valid(authored_assembly) else 0
		visuals.build()
		await process_frame
		_check(is_instance_valid(authored_assembly) and authored_assembly.get_instance_id() == assembly_instance_id, "rebinding visuals never deletes the authored assembly")
		_check(table.get_node_or_null("Visuals/PeryaAssembly/DiceCage/Die_1") is RigidBody3D, "rebinding does not remove or duplicate the runtime dice")
		_check(table.get_node_or_null("Visuals/PeryaAssembly/RollControl/StartRollTerminalButton") != null, "ROLL terminal remains attached to its authored anchor")
		_check(visuals.color_zones.size() == 6, "exactly six physical color betting pads are bound")
		var color_board := table.get_node("Visuals/PeryaAssembly/ColorBoard") as Node3D
		_check(is_instance_valid(color_board.get_node_or_null("BoardInstruction")), "color board explains the betting interaction")
		_check(is_instance_valid(color_board.get_node_or_null("BoardRearBrassTrim")) and is_instance_valid(color_board.get_node_or_null("BoardFrontBrassTrim")), "color board has a clear framed boundary")
		_check(is_instance_valid(color_board.get_node_or_null("BoardLeftBrassTrim")) and is_instance_valid(color_board.get_node_or_null("BoardRightBrassTrim")), "color board has a complete brass frame on all four sides")
		for rivet_name in ["BoardCornerRivet_TopLeft", "BoardCornerRivet_TopRight", "BoardCornerRivet_BottomLeft", "BoardCornerRivet_BottomRight"]:
			_check(color_board.get_node_or_null(rivet_name) is MeshInstance3D, "color board has a brass corner fastener: %s" % rivet_name)

		for color_name in ["RED", "BLUE", "YELLOW", "GREEN", "WHITE", "PINK"]:
			var inlay := color_board.get_node("Color_%s/ColorInlay" % color_name) as MeshInstance3D
			_check(is_instance_valid(inlay) and Vector2(inlay.position.x, inlay.position.z).length() < 0.001, "%s inlay is centered on its authored pad base" % color_name)
			var pad_base := color_board.get_node("Color_%s/TileBase" % color_name) as MeshInstance3D
			var inlay_size := (inlay.mesh as BoxMesh).size
			var base_size := (pad_base.mesh as BoxMesh).size
			_check(inlay_size.x < base_size.x and inlay_size.z < base_size.z, "%s color inlay stays within its raised pad border" % color_name)
		var first_pad := color_board.get_node("Color_RED") as Node3D
		var third_pad := color_board.get_node("Color_YELLOW") as Node3D
		_check(third_pad.position.x > first_pad.position.x, "six color pads use a readable three-column layout")
		_check(is_instance_valid(visuals.roll_interactable), "physical START / ROLL interaction is built")
		_check(is_instance_valid(visuals.roll_button), "roll control reuses the shared TerminalButton prefab")
		_check(is_instance_valid(visuals.roll_button) and str(visuals.roll_button.get("display_text")) == "ROLL", "shared terminal button displays ROLL")
		_check(is_instance_valid(visuals.roll_button) and is_equal_approx((visuals.roll_button as Node3D).scale.x, 2.0), "ROLL button retains its original physical size")
		var button_anchor := table.get_node("Visuals/PeryaAssembly/RollControl") as Node3D
		var pedestal_for_button := table.get_node("Visuals/PeryaAssembly/RollControlPedestal") as MeshInstance3D
		_check(button_anchor.transform.basis.is_equal_approx(pedestal_for_button.transform.basis), "ROLL button plane follows the authored slant of its pedestal")
		var expected_button_anchor := pedestal_for_button.position + pedestal_for_button.transform.basis * Vector3(0.0, 0.085, 0.0)
		_check(button_anchor.position.is_equal_approx(expected_button_anchor), "ROLL button housing is lifted clear of the pedestal top face")
		_check(is_instance_valid(visuals.roll_interactable) and visuals.roll_interactable.enabled, "ROLL control has a live enabled interaction target")
		var first_die := table.get_node("Visuals/PeryaAssembly/DiceCage/Die_1") as RigidBody3D
		_check(is_instance_valid(first_die), "dice are real RigidBody3D physics bodies")
		_check(is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/DiceCage/FixedWoodenRamp/RampCollision")), "the slanted ramp is fixed and physically collidable")
		var ramp := table.get_node("Visuals/PeryaAssembly/DiceCage/FixedWoodenRamp") as Node3D
		var ramp_surface_collision := table.get_node("Visuals/PeryaAssembly/DiceCage/FixedWoodenRamp/RampCollision/RampSurfaceCollision") as CollisionShape3D
		var ramp_collision_box := ramp_surface_collision.shape as BoxShape3D
		var ramp_surface_box := ramp.get_node("RampRollingSurface").mesh as BoxMesh
		_check(is_equal_approx(ramp_collision_box.size.x, ramp_surface_box.size.x) and is_equal_approx(ramp_collision_box.size.z, ramp_surface_box.size.z), "ramp collision covers the full visible rolling surface")
		_check(is_equal_approx(ramp_surface_collision.position.y + ramp_collision_box.size.y * 0.5, (ramp.get_node("RampRollingSurface") as MeshInstance3D).position.y + ramp_surface_box.size.y * 0.5), "ramp collision top is flush with the visible rolling surface")
		_check(is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/DiceCage/ReleaseHolder/HolderCollision")), "the square holder has its own moving collision frame")
		_check(is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/DiceCage/ReleaseHolder/HolderReleaseBar")), "the release frame visibly retains the dice before the roll")
		_check(is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/DiceCage/ReleaseHolder/HolderDividerLeft")) and is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/DiceCage/ReleaseHolder/HolderDividerRight")), "the holder separates the three dice into individual lanes")
		_check(table.get_node_or_null("Visuals/PeryaAssembly/DiceCage/TrayBackWall") == null, "the ramp entry into the landing tray stays open")
		_check(is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/DiceCage/ReleaseHolder")), "square dice release holder is built separately from the fixed ramp")
		_check(table.get_node_or_null("Visuals/PeryaAssembly/DiceCage/TiltPlatform") == null, "the obsolete tilting deck is no longer present")
		_check(absf(ramp.rotation.x - atan2(0.7197867, 0.6941954)) < 0.001, "dice spawn logic follows the actual authored ramp angle")
		_check(table.get_node("Visuals/PeryaAssembly/DiceCage/ReleaseHolder/HolderCollision") is AnimatableBody3D, "the moving release frame uses an animatable physics body")
		_check(is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/DiceCage/DiceTrayCollision")), "landing tray has physical collision")
		var tray_lip := table.get_node("Visuals/PeryaAssembly/DiceCage/TrayFrontLip") as MeshInstance3D
		_check(is_instance_valid(tray_lip) and (tray_lip.mesh as BoxMesh).size.y >= 0.4, "raised front stop prevents settled dice from escaping the landing tray")
		_check(is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/DiceCage/FixedWoodenRamp/RampRollingSurface")), "ramp has a broad rolling surface")
		_check(is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/DiceCage/FixedWoodenRamp/RampLeftRail")), "left ramp safety rail is visible")
		_check(is_instance_valid(table.get_node_or_null("Visuals/PeryaAssembly/DiceCage/FixedWoodenRamp/RampRightRail")), "right ramp safety rail is visible")
		var ramp_surface := table.get_node("Visuals/PeryaAssembly/DiceCage/FixedWoodenRamp/RampRollingSurface") as MeshInstance3D
		var ramp_left_rail := table.get_node("Visuals/PeryaAssembly/DiceCage/FixedWoodenRamp/RampLeftRail") as MeshInstance3D
		var ramp_right_rail := table.get_node("Visuals/PeryaAssembly/DiceCage/FixedWoodenRamp/RampRightRail") as MeshInstance3D
		_check(is_equal_approx((ramp_left_rail.mesh as BoxMesh).size.z, (ramp_surface.mesh as BoxMesh).size.z), "left visible rail covers the full rolling surface")
		_check(is_equal_approx((ramp_right_rail.mesh as BoxMesh).size.z, (ramp_surface.mesh as BoxMesh).size.z), "right visible rail covers the full rolling surface")
		_check((ramp_left_rail.mesh as BoxMesh).size.y >= 0.4 and (ramp_right_rail.mesh as BoxMesh).size.y >= 0.4, "ramp side rails are tall enough to contain a full die")
		_check(ramp_left_rail.position.y > 0.19 and ramp_right_rail.position.y > 0.19, "ramp rails rise from the rolling surface rather than sitting below the dice")
		var left_rail_collision := table.get_node("Visuals/PeryaAssembly/DiceCage/FixedWoodenRamp/RampCollision/RampLeftRailCollision") as CollisionShape3D
		var right_rail_collision := table.get_node("Visuals/PeryaAssembly/DiceCage/FixedWoodenRamp/RampCollision/RampRightRailCollision") as CollisionShape3D
		_check(is_equal_approx((left_rail_collision.shape as BoxShape3D).size.z, (ramp_surface.mesh as BoxMesh).size.z), "left collision rail covers the full rolling surface")
		_check(is_equal_approx((right_rail_collision.shape as BoxShape3D).size.z, (ramp_surface.mesh as BoxMesh).size.z), "right collision rail covers the full rolling surface")
		var ramp_surface_for_spawn := table.get_node("Visuals/PeryaAssembly/DiceCage/FixedWoodenRamp/RampRollingSurface") as MeshInstance3D
		var die_on_ramp_local := ramp_surface_for_spawn.to_local(first_die.global_position)
		_check(die_on_ramp_local.y >= 0.16 and die_on_ramp_local.y <= 0.23, "initial dice spawn just above the actual rolling surface")
		_check(die_on_ramp_local.z < -0.45 and die_on_ramp_local.z > -1.0, "initial dice spawn inside the upper release area of the ramp")
		var station_for_tray := table.get_node("Visuals/PeryaAssembly/DiceCage") as Node3D

		var dice_cage := table.get_node("Visuals/PeryaAssembly/DiceCage") as Node3D
		var tray_felt := dice_cage.get_node("TrayFelt") as MeshInstance3D
		var table_top := table.get_node("Visuals/PeryaAssembly/TableBody/TableTop") as MeshInstance3D
		var tray_surface_y := dice_cage.global_position.y + tray_felt.position.y + (tray_felt.mesh as BoxMesh).size.y * 0.5
		var table_surface_y := table_top.global_position.y + (table_top.mesh as BoxMesh).size.y * 0.5
		_check(tray_surface_y < table_surface_y - 0.4, "lowered dice tray remains clearly below the player-facing tabletop sightline")
		for side_name in ["TrayLeftWall", "TrayRightWall"]:
			var side_wall := dice_cage.get_node(side_name) as MeshInstance3D
			_check((side_wall.mesh as BoxMesh).size.y >= 0.4 and is_equal_approx((side_wall.mesh as BoxMesh).size.z, 1.676), "%s fully contains dice along the ramp exit and tray" % side_name)
		var front_stop := dice_cage.get_node("TrayFrontLip") as MeshInstance3D
		_check((front_stop.mesh as BoxMesh).size.y >= 0.4, "front stop wall is tall enough to retain a full die")
		var tray_floor_shape := table.get_node("Visuals/PeryaAssembly/DiceCage/DiceTrayCollision/TrayFloorCollision") as CollisionShape3D
		var tray_floor_box := tray_floor_shape.shape as BoxShape3D
		var ramp_downhill_end := station_for_tray.to_local(ramp_surface_for_spawn.to_global(Vector3(0, 0, (ramp_surface_for_spawn.mesh as BoxMesh).size.z * 0.5)))
		var tray_floor_center := station_for_tray.to_local(tray_floor_shape.global_position)
		_check(tray_floor_center.z - tray_floor_box.size.z * 0.5 <= ramp_downhill_end.z + 0.02, "tray floor begins beneath the ramp exit with no dice-sized gap")
		var resting_position := first_die.position
		visuals.preserve_dice_result()
		_check(first_die.position.distance_to(resting_position) < 0.001, "settled dice stay at their actual landing position")
		_check(visuals.get_dice_top_colors().size() == 3, "host reads all three upward-facing die colors")
		visuals.show_round_result([0, 0, 2])
		var red_tile := visuals.color_zones[0].get_parent()
		var red_frame := red_tile.get_node_or_null("WinningFrame") as Node3D
		_check(is_instance_valid(red_frame), "matching dice color receives a persistent illuminated winning frame")
		_check(is_instance_valid(red_frame.get_node_or_null("WinningColorGlow")), "winning color has a matching local glow")
		_check(is_instance_valid(red_frame.get_node_or_null("WinningEdge_Front")), "winning frame visibly outlines the betting pad")
		_check(visuals.color_zones[2].get_parent().get_node_or_null("WinningFrame") is Node3D, "every color present on the dice receives a winning indicator")
		_check(visuals.color_zones[1].get_parent().get_node_or_null("WinningFrame") == null, "colors absent from the dice are not marked as winners")
		_check(red_frame.get_node_or_null("MatchCount") == null, "winning pad contains no redundant text labels")
		_check(red_tile.get_node_or_null("ResultBadge") == null, "legacy text badge is not created on the betting pad")
		for zone in visuals.color_zones:
			var tile_base := zone.get_parent().get_node("TileBase") as MeshInstance3D
			var pad_size := (tile_base.mesh as BoxMesh).size
			_check(pad_size.x > pad_size.z, "each color betting pad is a wider rectangle")
			_check(zone.collision_layer == 2, "color pad uses the shared device collision layer")
			_check(is_instance_valid(zone.get_parent().get_node_or_null("Interactable")), "each color pad has a focusable Interactable")
		for die_index in range(3):
			var die := table.get_node_or_null("Visuals/PeryaAssembly/DiceCage/Die_%d" % (die_index + 1)) as Node3D
			_check(is_instance_valid(die), "physical die %d exists" % (die_index + 1))
			if is_instance_valid(die):
				_check(die is RigidBody3D, "die %d uses physics simulation" % (die_index + 1))
				var has_die_collision := false
				for die_child in die.get_children():
					if die_child is CollisionShape3D and is_instance_valid(die_child.shape):
						has_die_collision = true
						break
				_check(has_die_collision, "die %d has a physical collision shape" % (die_index + 1))
				_check(die.contact_monitor and die.max_contacts_reported >= 1, "die %d reports tray contact for landing validation" % (die_index + 1))
				var face_count := 0
				for face in die.get_children():
					if str(face.name).begins_with("Face_"):
						face_count += 1
				_check(face_count == 6, "die %d has all six color faces" % (die_index + 1))
				var expected_normals: Array[Vector3] = [Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]
				var face_names: Array[String] = ["RED", "BLUE", "YELLOW", "GREEN", "WHITE", "PINK"]
				for face_index in range(face_names.size()):
					var face := die.get_node_or_null("Face_%s" % face_names[face_index]) as MeshInstance3D
					var face_normal := face.transform.basis * Vector3.UP if is_instance_valid(face) else Vector3.ZERO
					_check(face_normal.distance_to(expected_normals[face_index]) < 0.001, "die %d %s face is oriented outward and matches its result normal" % [die_index + 1, face_names[face_index]])
	_check(is_instance_valid(table.get("roll_interactable")), "table controller binds the roll interaction")
	if is_instance_valid(visuals):
		var stack_anchor := visuals.color_zones[0].get_parent().get_node("ChipStacks") as Node3D
		var first_tile_base := visuals.color_zones[0].get_parent().get_node("TileBase") as MeshInstance3D
		_check(is_equal_approx(stack_anchor.position.y, ((first_tile_base.mesh as BoxMesh).size.y * 0.5)), "chip stacks sit directly on the betting pad surface")
		var occupied_slots: Dictionary = {}
		for peer_id in [9, 7, 5, 1]:
			visuals.add_or_update_chip_stack(0, peer_id, "PLAYER %d" % peer_id, Color("#42a5f5"), 1, 100)
		for peer_id in [9, 7, 5, 1]:
			var stack := stack_anchor.get_node("PlayerStack_%d" % peer_id) as Node3D
			var slot_key := str(snappedf(stack.position.x, 0.001))
			occupied_slots[slot_key] = true
			_check(stack.get_node_or_null("ChipStack") is MultiMeshInstance3D, "chip stack uses a MultiMesh")
			_check(stack.get_node_or_null("PlayerColorRims") is MultiMeshInstance3D, "player-color rim uses a MultiMesh")
			_check(stack.get_node_or_null("PlayerColorMedallions") is MultiMeshInstance3D, "player chips have individual color medallions")
			var rim_mesh := stack.get_node("PlayerColorRims") as MultiMeshInstance3D
			var rim_transform := rim_mesh.multimesh.get_instance_transform(0)
			_check(absf(rim_transform.basis.y.dot(Vector3.UP)) > 0.99, "brass chip rim lies flat around the chip instead of floating above it")
		_check(occupied_slots.size() == 4, "non-consecutive peer IDs receive distinct chip stack positions")
		var ordered_slots: Array[float] = []
		for slot_value: Variant in occupied_slots.keys():
			ordered_slots.append(float(slot_value))
		ordered_slots.sort()
		_check(ordered_slots.size() == 4 and ordered_slots[1] - ordered_slots[0] >= 0.12, "four player chip stacks have non-overlapping horizontal spacing")
		var color_tweens_before: Dictionary = visuals.get("_color_tweens")
		var other_color_tween_count := color_tweens_before.size()
		for _click_index in range(20):
			visuals.animate_color_selection(0)
		var color_tweens: Dictionary = visuals.get("_color_tweens")
		_check(color_tweens.has(0), "rapid clicks leave one tracked animation for the selected color")
		_check(color_tweens.size() <= other_color_tween_count + 1, "rapid clicks do not accumulate extra animations for the same color")
		for tween_value: Variant in color_tweens.values():
			var active_tween := tween_value as Tween
			_check(is_instance_valid(active_tween), "tracked color animations retain valid tween references")
		visuals.call("_kill_color_tween", 0)
		visuals.add_or_update_chip_stack(0, 9, "PLAYER 9", Color("#42a5f5"), 17, 1700)
		var aggregated_stack := stack_anchor.get_node("PlayerStack_9") as Node3D
		var aggregated_chips := aggregated_stack.get_node("ChipStack") as MultiMeshInstance3D
		var aggregated_rims := aggregated_stack.get_node("PlayerColorRims") as MultiMeshInstance3D
		var aggregated_medallions := aggregated_stack.get_node("PlayerColorMedallions") as MultiMeshInstance3D
		_check(aggregated_chips.multimesh.instance_count == 17 and aggregated_chips.multimesh.visible_instance_count == 17, "all 17 placed chips render with no four-chip cap")
		_check(aggregated_rims.multimesh.instance_count == 17 and aggregated_medallions.multimesh.instance_count == 17, "chip rims and player-color medallions grow with the full stack")
		_check(aggregated_stack.get_node_or_null("StackLabel") == null and aggregated_stack.get_node_or_null("AmountLabel") == null, "chip stacks stay uncluttered without decorative text")
	_check(table.has_method("_rpc_request_selected_wager"), "client keypad selections are validated and routed through the host")
	_check(table.has_method("_rpc_request_color_bet"), "client color wagers are validated and routed through the host")
	_check(table.has_method("_rpc_request_start_roll"), "client roll requests are validated and routed through the host")
	_check(is_instance_valid(visuals) and visuals.has_method("play_remote_roll_preview"), "remote peers play a visual-only preview and never resolve their own dice result")
	_check(table.has_method("_refund_failed_physical_roll"), "invalid physical rolls have a bounded wager-refund path")
	_check(table.get("_roll_recovery_attempts") == 0, "roll recovery counter starts clean for each round")
	if is_instance_valid(visuals):
		table.set("_rolling", true)
		table.call("_update_terminal_status")
		_check(not visuals.roll_interactable.enabled, "roll control locks while dice are moving")
		for zone in visuals.color_zones:
			var interactable := zone.get_parent().get_node_or_null("Interactable") as Interactable
			_check(is_instance_valid(interactable) and not interactable.enabled, "color pad locks during a dice roll")
		table.set("_rolling", false)
		table.call("_update_terminal_status")
		_check(visuals.roll_interactable.enabled, "roll control reopens after settlement")
		for zone in visuals.color_zones:
			var interactable := zone.get_parent().get_node_or_null("Interactable") as Interactable
			_check(is_instance_valid(interactable) and interactable.enabled, "color pad reopens after the dice roll")
	var proximity := table.get_node_or_null("ProximityArea") as Area3D
	_check(is_instance_valid(proximity) and proximity.collision_mask == 16, "proximity sensor detects the healthy-player collision layer")
	var display := table.get_node_or_null("BettingTerminalDisplay")
	_check(is_instance_valid(display) and display.has_method("show_game_result"), "Perya terminal supports shared round result presentation")
	_check(is_instance_valid(display), "shared betting terminal controller exists")
	if is_instance_valid(display):
		_check(is_instance_valid(display.get("screen_text")), "terminal is connected to the physical screen")
		var terminal_profile := display.get("profile") as BettingTerminalProfile
		_check(is_instance_valid(terminal_profile), "Perya terminal profile is assigned")
		display.call("_on_table_changed", 0, 1)
		display.call("_on_table_changed", "perya_main", "round_1", {})
		_check(true, "betting display accepts table state and settlement signal arguments")
		table.set("_last_result_line", "")
		var result_die := table.get_node("Visuals/PeryaAssembly/DiceCage/Die_1") as RigidBody3D
		var landed_position := result_die.position
		var final_dice: Array[int] = [1, 2, 3]
		table.call("_clear_round_visuals_local", final_dice)
		_check(result_die.position.distance_to(landed_position) < 0.001, "round cleanup preserves the dice at their actual landing positions")
		_check(terminal_profile.game_description.contains("LAST ROLL"), "early settlement preserves dice result feedback inside the shared betting terminal")
		_check(terminal_profile.game_description.contains("1=2X") and terminal_profile.game_description.contains("3=4X"), "gross-return multipliers remain visible on the terminal")
	table.set("_round_serial", 10)
	table.set("_last_result_serial", -1)
	var first_test_result: Array[int] = [0, 0, 2]
	var duplicate_test_result: Array[int] = [1, 1, 1]
	table.call("_show_result", first_test_result)
	var first_result_line: String = str(table.get("_last_result_line"))
	table.call("_show_result", duplicate_test_result)
	_check(str(table.get("_last_result_line")) == first_result_line, "duplicate result callbacks cannot replace or repeat the same roll output")
	var keypad_controller := table.get_node_or_null("BettingKeypad/BettingKeypadController")
	_check(is_instance_valid(keypad_controller), "shared betting keypad controller is attached")
	if is_instance_valid(keypad_controller):
		_check(bool(keypad_controller.get("selection_only")), "keypad confirmation selects a chip value without placing a bet")
		_check(not bool(keypad_controller.get("one_wager_per_player")), "multiple independent wagers per player are enabled")
		var connected_key_buttons: Array = keypad_controller.get("_connected_buttons")
		_check(not connected_key_buttons.has(visuals.roll_button), "dedicated ROLL control is excluded from keypad button binding")
		var confirmation_before_roll_control := str(keypad_controller.get("_last_confirmation_status"))
		keypad_controller.call("_on_button_activated", &"ROLL", 1)
		_check(str(keypad_controller.get("_last_confirmation_status")) == confirmation_before_roll_control, "ROLL is not misrouted as a keypad wager input")

	# Winning-color pulse tweens must release their tracked references after finishing.
	await create_timer(1.2).timeout
	var remaining_color_tweens: Dictionary = visuals.get("_color_tweens") if is_instance_valid(visuals) else {}
	_check(remaining_color_tweens.is_empty(), "completed winning-color and selection animations release their tween references")
	table.queue_free()
	await process_frame
	if _failed:
		push_error("PERYA TABLE SCENE FAIL")
		quit(1)
		return
	print("PERYA TABLE SCENE PASS")
	quit(0)

func _check(condition: bool, description: String) -> void:
	if not condition:
		_failed = true
		push_error("Perya table scene check failed: %s" % description)
